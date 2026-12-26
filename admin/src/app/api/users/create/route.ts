import { NextResponse } from 'next/server';
import { ensureUserIdentity, usernameUpdate } from '@/lib/user-identity';
import DatabaseService from '@/lib/database';

import { omit } from '@/utils/omit';
import { emailService } from '@/lib/email-service';
import { withSecurity, SecurityPresets, AuthenticatedNextRequest, getRequestBody } from '@/lib/api-security';
import { generateUserId } from '@/lib/custom-id';
import { PasswordSecurity } from '@/lib/security';
import { denyAccountAccess } from '@/lib/staff-access';
import { cleanAccess } from '@/lib/manager-access';
import { payoutFields } from '@/lib/earnings';

interface CreateUserRequest {
  full_name: string;
  email_address: string;
  password?: string;
  user_type: string;
  phone_number?: string;
  gender?: string;
  profile_image_id?: string;
  profile_image?: string;
  auth_type?: string;
  date_of_birth?: string;
  birth_time?: string;
  birth_place?: string;
  address?: string;
  city?: string;
  state?: string;
  country?: string;
  zip?: string;
  account_status?: string;
  is_online?: boolean;
  verification_status?: string;
  verification_status_message?: string;
  is_featured?: boolean;
  bio?: string;
  experience_years?: number;
  languages?: string[];
  qualifications?: string[];
  skills?: string[];
  pan_card_id?: string;
  business_name?: string;
  department?: string; // managers
  manager_access?: string[]; // managers: lib/manager-access.ts module ids
  gst_number?: string;
  bank_details?: {
    account_holder_name: string;
    account_number: string;
    bank_name: string;
    ifsc_code: string;
  };
  call_rate?: number;
  chat_rate?: number;
  video_rate?: number;
  commission_percentage?: {
    call: number;
    chat: number;
    video: number;
  };
}

export const POST = withSecurity(async (request: AuthenticatedNextRequest) => {
  try {
    const body = await getRequestBody<CreateUserRequest>(request);

    if (!body) {
      return NextResponse.json(
        { error: 'Invalid request body' },
        { status: 400 }
      );
    }
    
    // Validate required fields
    const {
      full_name,
      email_address,
      password,
      user_type,
      phone_number,
      gender
    } = body;

    // Basic validation for all user types
    if (!full_name || !email_address || !user_type) {
      return NextResponse.json(
        { error: 'Missing required fields (full_name, email_address, user_type)' },
        { status: 400 }
      );
    }

    // Password is required ONLY for admin and manager
    if ((user_type === 'administrator' || user_type === 'manager') && !password) {
      return NextResponse.json(
        { error: 'Password is required for administrator and manager accounts' },
        { status: 400 }
      );
    }

    // Phone number and gender are required for customers and astrologers
    if (['customer', 'astrologer', 'pandit', 'merch'].includes(user_type) && (!phone_number || !gender)) {
      return NextResponse.json(
        { error: 'Phone number and gender are required for customer, astrologer, pandit and seller accounts' },
        { status: 400 }
      );
    }

    // Validate user type
    const validUserTypes = ['customer', 'astrologer', 'pandit', 'merch', 'administrator', 'manager'];
    if (!validUserTypes.includes(user_type)) {
      return NextResponse.json(
        { error: 'Invalid user type' },
        { status: 400 }
      );
    }

    const denied = await denyAccountAccess(request, [user_type]);
    if (denied) return denied;

    const manager_access = cleanAccess(body.manager_access);
    if (user_type === 'manager') {
      if (password!.length < 8) return NextResponse.json({ error: 'Password must be at least 8 characters' }, { status: 400 });
      if (!manager_access.length) return NextResponse.json({ error: 'Choose at least one page this manager can open' }, { status: 400 });
    }

    // Additional validation for astrologers and pandits (pandit rates are optional)
    if (user_type === 'astrologer' || user_type === 'pandit') {
      const {
        address,
        city,
        state,
        country,
        zip,
        call_rate,
        chat_rate,
        video_rate,
        pan_card_id,
        bank_details
      } = body;

      if (!address || !city || !state || !country || !zip) {
        return NextResponse.json(
          { error: `Address details are required for ${user_type} account` },
          { status: 400 }
        );
      }

      if (user_type === 'astrologer' && (!call_rate || call_rate <= 0 || !chat_rate || chat_rate <= 0 || !video_rate || video_rate <= 0)) {
        return NextResponse.json(
          { error: 'Valid rates (call, chat, video) are required for astrologer account' },
          { status: 400 }
        );
      }

      // PAN is optional on the website/app; it only blocks creating an already-verified astrologer
      if (!pan_card_id && body.verification_status === 'verified') {
        return NextResponse.json(
          { error: `PAN card is required for ${user_type} account` },
          { status: 400 }
        );
      }

      if (!bank_details || !bank_details.account_holder_name || !bank_details.account_number ||
          !bank_details.bank_name || !bank_details.ifsc_code) {
        return NextResponse.json(
          { error: `Bank details are required for ${user_type} account` },
          { status: 400 }
        );
      }
    }

    // Merch sellers: a shop name and address; bank + PAN are required only to create one already verified
    if (user_type === 'merch') {
      if (!body.business_name?.trim()) return NextResponse.json({ error: 'Business / shop name is required for seller accounts' }, { status: 400 });
      if (!body.address || !body.city || !body.state || !body.zip) return NextResponse.json({ error: 'Address details are required for seller accounts' }, { status: 400 });
      const b = body.bank_details;
      if (body.verification_status === 'verified' && (!body.pan_card_id || !b?.account_holder_name || !b.account_number || !b.bank_name || !b.ifsc_code)) {
        return NextResponse.json({ error: 'PAN card and bank details are required to create a verified seller' }, { status: 400 });
      }
    }

    const usersCollection = await DatabaseService.getCollection('users');

    // Check if user already exists
    const existingUser = await usersCollection.findOne({
      $or: [
        { email_address: email_address }
      ]
    });

    if (existingUser) {
      return NextResponse.json(
        { error: 'User with this email already exists' },
        { status: 409 }
      );
    }

    // Hash the password only if provided (required for admin/manager, optional for others)
    const hashedPassword = password ? await PasswordSecurity.hashPassword(password) : null;

    // Prepare user data
    const uname = await usernameUpdate((body as { username?: string }).username || undefined, { user_type });
    if (uname.error) return NextResponse.json({ error: uname.error }, { status: 400 });

    const userData = {
      ...uname.set,
      user_id: generateUserId(),
      profile_image: body.profile_image_id || body.profile_image || '',
      profile_image_id: body.profile_image_id || '', // what Media.resolveProfileImage reads
      full_name,
      email_address,
      password: hashedPassword,
      user_type,
      auth_type: body.auth_type || 'email',
      phone_number,
      gender,
      date_of_birth: body.date_of_birth || '',
      birth_time: body.birth_time || '',
      birth_place: body.birth_place || '',
      address: body.address || '',
      city: body.city || '',
      state: body.state || '',
      country: body.country || 'India',
      zip: body.zip || '',
      account_status: body.account_status || 'active',
      is_online: body.is_online || false,
      verification_status: body.verification_status || 'pending',
      verification_status_message: body.verification_status_message || '',
      verified_at: body.verification_status === 'verified' ? new Date() : null,
      verified_by: body.verification_status === 'verified' ? 'admin' : null,
      is_featured: body.is_featured || false,
      bio: body.bio || '',
      experience_years: body.experience_years || 0,
      languages: body.languages || [],
      qualifications: body.qualifications || [],
      skills: body.skills || [],
      pan_card_id: body.pan_card_id || '',
      ...(user_type === 'merch' && { business_name: body.business_name!.trim(), gst_number: (body.gst_number || '').trim().toUpperCase() }),
      ...(user_type === 'manager' && { manager_access, department: String(body.department ?? '').trim(), created_by_name: String(request.user?.full_name || 'Administrator') }),
      bank_details: body.bank_details || {
        account_holder_name: '',
        account_number: '',
        bank_name: '',
        ifsc_code: ''
      },
      // Service rates charged to customers
      call_rate: body.call_rate || 0,
      chat_rate: body.chat_rate || 0,
      video_rate: body.video_rate || 0,
      wallet_balance: 0,
      // Commission percentage (platform takes this %)
      commission_percentage: body.commission_percentage || {
        call: 25,
        chat: 25,
        video: 25
      },
      total_sessions: 0,
      total_earnings: 0,
      rating: 0,
      reviews_count: 0,
      created_at: new Date(),
      updated_at: new Date(),
      last_login: null
    };

    // Insert the user
    if (userData.is_featured === true) {
      // only one featured expert at a time
      await usersCollection.updateMany({ is_featured: true }, { $set: { is_featured: false, updated_at: new Date() } });
    }
    const payout = payoutFields(body as unknown as Record<string, unknown>, user_type);
    if ('error' in payout) return NextResponse.json({ error: payout.error }, { status: 400 });
    Object.assign(userData, payout.set);
    const result = await usersCollection.insertOne(userData);

    if (result.insertedId) {
      Object.assign(userData, await ensureUserIdentity(result.insertedId));
      // Prepare user object for email templates
      const newUser = {
        ...userData,
        _id: result.insertedId,
        name: full_name,
        email: email_address,
        phone: phone_number,
        role: user_type,
        createdAt: userData.created_at
      };

      // Send emails asynchronously (don't block the response)
      Promise.all([
        // Send welcome email to the user
        emailService.sendWelcomeEmail(newUser),
        // Send admin notification email
        emailService.sendAdminSignupNotification(newUser)
      ]).then(([_welcomeSent, _adminNotificationSent]) => {
      }).catch(error => {
        console.error('Error sending emails:', error);
      });

      // Return success response without sensitive data
      const userResponse = omit(userData, ['password']);
      
      return NextResponse.json({
        message: 'User created successfully',
        user: {
          ...userResponse,
          _id: result.insertedId
        }
      }, { status: 201 });
    } else {
      return NextResponse.json(
        { error: 'Failed to create user' },
        { status: 500 }
      );
    }

  } catch (error) {
    console.error(error);
    return NextResponse.json(
      { error: 'Internal server error' },
      { status: 500 }
    );
  } finally {
  }
}, SecurityPresets.admin);