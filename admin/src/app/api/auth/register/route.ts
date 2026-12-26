import { NextRequest, NextResponse } from 'next/server';
import { recordLogin } from '@/lib/login-history';
import { ensureUserIdentity, isUsernameTaken, validateUsername } from '@/lib/user-identity';
import { ObjectId } from 'mongodb';
import { writeFile, mkdir } from 'fs/promises';
import { existsSync } from 'fs';
import path from 'path';
import DatabaseService from '../../../../lib/database';
import {
  PasswordSecurity,
  JWTSecurity,
  ValidationSchemas,
  InputSanitizer
} from '../../../../lib/security';
import { generateUserId } from '../../../../lib/custom-id';
import { emailService } from '../../../../lib/email-service';
import { validateAllRates, getDefaultRates } from '../../../../lib/rate-validation';

/**
 * Generate a unique media ID that persists across database exports/imports
 * Format: media_{timestamp}_{random}
 * @param timestamp - Optional timestamp to use (for consistency with filename)
 */
function generateMediaId(timestamp?: number): string {
  const ts = timestamp || Date.now();
  const random = Math.random().toString(36).substring(2, 10);
  return `media_${ts}_${random}`;
}

/**
 * Handle file upload and return media info
 */
async function handleFileUpload(file: File, fileType: string, uploadedBy: string): Promise<{ mediaId: string; filePath: string } | null> {
  try {
    // Validate file type
    const allowedTypes = ['image/jpeg', 'image/jpg', 'image/png', 'image/webp', 'image/heic', 'image/heif'];
    const fileExtension = file.name.toLowerCase().split('.').pop();
    const allowedExtensions = ['jpg', 'jpeg', 'png', 'webp', 'heic', 'heif'];
    
    const isValidMimeType = allowedTypes.includes(file.type.toLowerCase());
    const isValidExtension = fileExtension && allowedExtensions.includes(fileExtension);
    
    if (!isValidMimeType && !isValidExtension) {
      console.error(`Invalid file type: ${file.type}`);
      return null;
    }

    // Validate file size (10MB max)
    const maxSize = 10 * 1024 * 1024;
    if (file.size > maxSize) {
      console.error('File size too large');
      return null;
    }

    // Create directory path
    const now = new Date();
    const year = now.getFullYear().toString();
    const month = (now.getMonth() + 1).toString().padStart(2, '0');
    const uploadDir = path.join(process.cwd(), 'public', 'uploads', year, month);
    
    if (!existsSync(uploadDir)) {
      await mkdir(uploadDir, { recursive: true });
    }

    // Generate filename with consistent timestamp
    const timestamp = Date.now();
    const extension = path.extname(file.name);
    const fileName = `ta-${timestamp}${extension}`;
    const filePath = path.join(uploadDir, fileName);

    // Save file
    const bytes = await file.arrayBuffer();
    const buffer = Buffer.from(bytes);
    await writeFile(filePath, buffer);

    const publicUrl = `/uploads/${year}/${month}/${fileName}`;
    // Use the same timestamp for media_id to ensure consistency
    const mediaId = generateMediaId(timestamp);

    // Save to media collection
    const mediaCollection = await DatabaseService.getCollection('media');
    await mediaCollection.insertOne({
      media_id: mediaId,
      filename: fileName,
      original_name: file.name,
      file_path: publicUrl,
      file_size: file.size,
      mime_type: file.type,
      file_type: fileType,
      uploaded_by: uploadedBy,
      associated_record: uploadedBy,
      is_external: false,
      uploaded_at: now,
      created_at: now,
      updated_at: now
    });

    return { mediaId, filePath: publicUrl };
  } catch (error) {
    console.error('File upload error:', error);
    return null;
  }
}

/**
 * Save external image URL (e.g., Google profile picture) to media library
 */
async function saveExternalImageToMedia(
  imageUrl: string,
  fileType: string,
  uploadedBy: string
): Promise<{ mediaId: string; filePath: string } | null> {
  try {
    console.log('📥 [REGISTER] Saving external image URL to media:', imageUrl);

    const now = new Date();
    const mediaId = generateMediaId();

    // Save to media collection with external URL as file_path
    const mediaCollection = await DatabaseService.getCollection('media');
    await mediaCollection.insertOne({
      media_id: mediaId,
      filename: 'external_image',
      original_name: 'google_profile.jpg',
      file_path: imageUrl,
      file_size: 0,
      mime_type: 'image/jpeg',
      file_type: fileType,
      uploaded_by: uploadedBy,
      associated_record: uploadedBy,
      is_external: true,
      uploaded_at: now,
      created_at: now,
      updated_at: now
    });

    console.log('✅ [REGISTER] External image URL saved to media library:');
    console.log('   media_id:', mediaId);
    console.log('   file_path:', imageUrl);

    return { mediaId, filePath: imageUrl };
  } catch (error) {
    console.error('External image save error:', error);
    return null;
  }
}

/**
 * Validate Google ID Token for registration
 */
async function validateGoogleRegistration(googleToken: string): Promise<{ email: string; name: string; picture?: string } | null> {
  try {
    const response = await fetch(`https://oauth2.googleapis.com/tokeninfo?id_token=${googleToken}`, {
      method: 'GET',
      headers: { 'Accept': 'application/json' }
    });
    
    if (!response.ok) return null;
    
    const tokenInfo = await response.json();
    
    if (!tokenInfo.email || !tokenInfo.email_verified) return null;

    // Only tokens issued to our own apps (iOS client + web client used by Android)
    const allowed = (process.env.GOOGLE_CLIENT_IDS || '').split(',').map(s => s.trim()).filter(Boolean);
    if (allowed.length && !allowed.includes(tokenInfo.aud)) return null;
    
    // Verify token is not expired
    const now = Math.floor(Date.now() / 1000);
    if (tokenInfo.exp && tokenInfo.exp < now) return null;
    
    return {
      email: tokenInfo.email.toLowerCase(),
      name: tokenInfo.name || tokenInfo.email.split('@')[0],
      picture: tokenInfo.picture
    };
  } catch (error) {
    console.error('Google token validation error:', error);
    return null;
  }
}

// Configure body size limit for file uploads (Next.js App Router)
export const dynamic = 'force-dynamic';
export const runtime = 'nodejs';
export const maxDuration = 60; // 60 seconds timeout for file uploads


// send-otp stores { country_code: '+91', phone_number: '<10 digits>' }; the app sends '+91XXXXXXXXXX'. Match every form.
function phoneMatch(phone: string) {
  const digits = phone.replace(/\D/g, '');
  const local10 = digits.slice(-10);
  const cc = digits.length > 10 ? `+${digits.slice(0, -10)}` : '+91';
  return { $or: [{ country_code: cc, phone_number: local10 }, { phone_number: { $in: [phone, `+${digits}`, digits, local10] } }] };
}

export async function POST(request: NextRequest) {
  try {
    console.log('📝 [REGISTER] Request received');
    console.log('   Method:', request.method);
    console.log('   URL:', request.url);
    console.log('   Origin:', request.headers.get('origin'));

    const ip = request.headers.get('x-forwarded-for') || request.headers.get('x-real-ip') || 'unknown';
    console.log('   IP:', ip);

    // Check if request is multipart/form-data or JSON
    const contentType = request.headers.get('content-type') || '';
    console.log('   Content-Type:', contentType);
    let body: Record<string, unknown> = {};
    let profileImageFile: File | null = null;
    let panCardImageFile: File | null = null;

    if (contentType.includes('multipart/form-data')) {
      // Handle FormData with file uploads
      const formData = await request.formData();
      
      // Extract files
      profileImageFile = formData.get('profile_image') as File || null;
      panCardImageFile = formData.get('pan_card_image') as File || null;

      console.log('📸 [REGISTER] Profile image file received:', profileImageFile ? `${profileImageFile.name} (${profileImageFile.size} bytes)` : 'None');
      console.log('📄 [REGISTER] PAN card file received:', panCardImageFile ? `${panCardImageFile.name} (${panCardImageFile.size} bytes)` : 'None');
      
      // Extract other fields
      for (const [key, value] of formData.entries()) {
        if (key !== 'profile_image' && key !== 'pan_card_image') {
          // Parse JSON strings for nested objects
          if (typeof value === 'string' && (key === 'bank_details' || key === 'commission_percentage')) {
            try {
              body[key] = JSON.parse(value);
            } catch {
              body[key] = value;
            }
          } else if (typeof value === 'string' && (key === 'languages' || key === 'skills' || key === 'qualifications')) {
            // Parse array fields
            try {
              body[key] = JSON.parse(value);
            } catch {
              body[key] = value;
            }
          } else {
            body[key] = value;
          }
        }
      }
    } else {
      // Handle JSON request
      body = await request.json();
    }

    const sanitizedBody = InputSanitizer.sanitizeMongoQuery(body);
    
    const { 
      full_name, 
      email_address, 
      password, 
      phone_number, 
      user_type,
      auth_type = 'email',
      google_id_token,
      date_of_birth,
      gender,
      // Astrologer-specific fields
      experience_years,
      bio,
      languages,
      qualifications,
      skills,
      address,
      city,
      state,
      country = 'India',
      zip,
      call_rate,
      chat_rate,
      video_rate,
      // Bank details for astrologers
      bank_details,
      commission_percentage,
      // Customer-specific fields
      birth_time,
      birth_place,
      // Merch seller fields
      business_name,
      gst_number,
      // Optional chosen username (astrologer/pandit); otherwise one is generated from the name
      username
    } = sanitizedBody;

    // Validate required fields based on auth type
    if (!full_name || !user_type) {
      return NextResponse.json({
        success: false,
        error: 'MISSING_REQUIRED_FIELDS',
        message: 'Full name and user type are required'
      }, { status: 400 });
    }

    // Either email or phone is required depending on auth type
    if (auth_type === 'phone' && !phone_number) {
      return NextResponse.json({
        success: false,
        error: 'MISSING_PHONE',
        message: 'Phone number is required for phone registration'
      }, { status: 400 });
    }

    if ((auth_type === 'email' || auth_type === 'google') && !email_address) {
      return NextResponse.json({
        success: false,
        error: 'MISSING_EMAIL',
        message: 'Email address is required for email/Google registration'
      }, { status: 400 });
    }

    // Validate user type
    if (!['customer', 'astrologer', 'pandit', 'merch'].includes(user_type as string)) {
      return NextResponse.json({
        success: false,
        error: 'INVALID_USER_TYPE',
        message: 'User type must be customer, astrologer, pandit or merch'
      }, { status: 400 });
    }
    // merch sellers also wait for approval, but have a shop instead of a practice
    const isMerch = user_type === 'merch';
    // pandits register exactly like astrologers (pending approval, practice fields, KYC)
    const isExpert = user_type === 'astrologer' || user_type === 'pandit';

    // Sanitize email if provided
    const cleanEmail = email_address ? InputSanitizer.sanitizeEmail(email_address as string) : '';

    // Only validate if we have an email
    if (cleanEmail) {
      const emailValidation = ValidationSchemas.userRegistration.validate({
        name: full_name,
        email: cleanEmail,
        phone: phone_number || '+1234567890', // Dummy for validation
        password: password || 'dummy123',
        user_type: user_type
      });

      if (emailValidation.error) {
        const errorMessage = emailValidation.error.details
          .map(detail => detail.message)
          .join(', ');

        return NextResponse.json({
          success: false,
          error: 'VALIDATION_ERROR',
          message: errorMessage
        }, { status: 400 });
      }
    }

    // Validate auth type - now includes 'phone'
    if (!['email', 'google', 'phone'].includes(auth_type as string)) {
      return NextResponse.json({
        success: false,
        error: 'INVALID_AUTH_TYPE',
        message: 'Authentication type must be email, google, or phone'
      }, { status: 400 });
    }

    // For email registration, password is required
    if (auth_type === 'email' && !password) {
      return NextResponse.json({
        success: false,
        error: 'MISSING_PASSWORD',
        message: 'Password is required for email registration'
      }, { status: 400 });
    }

    // For Google registration, token is required
    if (auth_type === 'google' && !google_id_token) {
      return NextResponse.json({
        success: false,
        error: 'MISSING_GOOGLE_TOKEN',
        message: 'Google ID token is required for Google registration'
      }, { status: 400 });
    }

    // For phone registration, verify that OTP was already verified
    if (auth_type === 'phone' && phone_number) {
      const usersCollection = await DatabaseService.getCollection('users');
      const cleanPhone = InputSanitizer.sanitizePhoneNumber(phone_number as string);

      const otpRecord = await usersCollection.findOne({
        ...phoneMatch(cleanPhone),
        phone_verified: true
      });

      if (!otpRecord) {
        return NextResponse.json({
          success: false,
          error: 'PHONE_NOT_VERIFIED',
          message: 'Phone number must be verified before registration. Please verify OTP first.'
        }, { status: 400 });
      }
    }

    // Validate password strength for email registration
    if (auth_type === 'email' && password) {
      const passwordValidation = PasswordSecurity.validatePasswordStrength(password as string);
      if (!passwordValidation.isValid) {
        return NextResponse.json({
          success: false,
          error: 'WEAK_PASSWORD',
          message: 'Password does not meet security requirements',
          details: passwordValidation.issues
        }, { status: 400 });
      }
    }

    // Validate Google token if provided
    let googleUserInfo = null;
    if (auth_type === 'google' && google_id_token) {
      googleUserInfo = await validateGoogleRegistration(google_id_token as string);
      
      if (!googleUserInfo) {
        return NextResponse.json({
          success: false,
          error: 'INVALID_GOOGLE_TOKEN',
          message: 'Invalid or expired Google token'
        }, { status: 400 });
      }
      

      // Verify email matches Google token
      if (googleUserInfo.email !== cleanEmail) {
        return NextResponse.json({
          success: false,
          error: 'EMAIL_MISMATCH',
          message: 'Email does not match Google token'
        }, { status: 400 });
      }
    }

    // Validate phone number format if provided
    if (phone_number) {
      const cleanPhone = InputSanitizer.sanitizePhoneNumber(phone_number as string);
      if (cleanPhone.length < 10 || cleanPhone.length > 15) {
        return NextResponse.json({
          success: false,
          error: 'INVALID_PHONE',
          message: 'Please provide a valid phone number'
        }, { status: 400 });
      }
    }

    // Validate astrologer-specific fields (relaxed for minimal signup)
    if (isExpert) {
      // Experience, bio, and languages are now optional at signup
      // They will be required before admin approval (profile completion)

      // Only validate experience if provided (must be 0-50)
      if (experience_years !== undefined && experience_years !== null && experience_years !== '' && experience_years !== 0) {
        if (Number(experience_years) < 0 || Number(experience_years) > 50) {
          return NextResponse.json({
            success: false,
            error: 'INVALID_EXPERIENCE',
            message: 'Experience must be between 0 and 50 years'
          }, { status: 400 });
        }
      }

      // Validate consultation rates using centralized validation
      const rateValidation = validateAllRates({
        chat_rate,
        call_rate,
        video_rate,
      });

      if (!rateValidation.isValid) {
        return NextResponse.json({
          success: false,
          error: 'INVALID_RATES',
          message: rateValidation.errors.join(', ')
        }, { status: 400 });
      }
    }

    // Connect to database
    const usersCollection = await DatabaseService.getCollection('users');

    // Check if user already exists - check both email and phone
    // For phone registration, we're updating an existing OTP record
    // For email/google, we need to ensure no conflicts
    if (cleanEmail) {
      const existingUser = await usersCollection.findOne({
        email_address: cleanEmail,
        full_name: { $exists: true, $ne: '' } // Only check fully registered users
      });

      if (existingUser) {
        return NextResponse.json({
          success: false,
          error: 'USER_EXISTS',
          message: 'An account with this email already exists'
        }, { status: 409 });
      }
    }

    // Check if phone number is already registered (if provided)
    if (phone_number) {
      const cleanPhone = InputSanitizer.sanitizePhoneNumber(phone_number as string);
      const existingPhone = await usersCollection.findOne({
        ...phoneMatch(cleanPhone),
        full_name: { $exists: true, $nin: ['', null] } // Only check fully registered users
      });

      if (existingPhone) {
        return NextResponse.json({
          success: false,
          error: 'PHONE_EXISTS',
          message: 'An account with this phone number already exists'
        }, { status: 409 });
      }
    }

    // Chosen username (experts only): same rules as the profile edit; a clash is a 409 the app can show next to the field
    const chosenUsername = isExpert && typeof username === 'string' && username.trim() ? username.trim() : null;
    if (chosenUsername) {
      const err = validateUsername(chosenUsername);
      if (err) return NextResponse.json({ success: false, error: 'INVALID_USERNAME', message: err }, { status: 400 });
    }

    // Hash password if email registration
    let hashedPassword = null;
    if (auth_type === 'email' && password) {
      hashedPassword = await PasswordSecurity.hashPassword(password as string);
    }

    // Prepare user document
    const now = new Date();

    // For phone registration, we update existing OTP record
    // For email/google registration, we create new record
    let isUpdatingExisting = false;
    let existingUserId: ObjectId | null = null;
    let existingCustomId: string | null = null;
    let existingCreatedAt = now;

    if (auth_type === 'phone' && phone_number) {
      const cleanPhone = InputSanitizer.sanitizePhoneNumber(phone_number as string);
      const existingRecord = await usersCollection.findOne({
        ...phoneMatch(cleanPhone),
        phone_verified: true
      });

      if (existingRecord) {
        isUpdatingExisting = true;
        existingUserId = existingRecord._id;
        existingCustomId = existingRecord.user_id || null;
        existingCreatedAt = existingRecord.created_at || now;
      }
    }

    if (chosenUsername && await isUsernameTaken(usersCollection, chosenUsername, existingUserId ?? undefined)) {
      return NextResponse.json({ success: false, error: 'USERNAME_TAKEN', message: 'That username is already taken. Please choose another.' }, { status: 409 });
    }

    const userData: Record<string, unknown> = {
      _id: isUpdatingExisting && existingUserId ? existingUserId : new ObjectId(),
      user_id: isUpdatingExisting && existingUserId ? (existingCustomId || existingUserId.toString()) : generateUserId(),
      full_name: (full_name as string).trim(),
      email_address: cleanEmail || '',
      phone_number: phone_number ? InputSanitizer.sanitizePhoneNumber(phone_number as string) : '',
      user_type,
      auth_type,
      account_status: isExpert || isMerch ? 'pending_verification' : 'active',
      verification_status: 'unverified',
      is_online: false,
      wallet_balance: 0,
      ...(chosenUsername && { username: chosenUsername, username_lc: chosenUsername.toLowerCase() }),
      created_at: existingCreatedAt,
      updated_at: now,
      registration_ip: ip,
      email_verified: auth_type === 'google' ? true : false,
      phone_verified: auth_type === 'phone' ? true : false,
      failed_login_attempts: 0,
      login_count: 0
    };

    // Add password for email registration
    if (hashedPassword) {
      userData.password = hashedPassword;
    }

    // Add Google-specific data
    if (auth_type === 'google' && googleUserInfo) {
      userData.google_id = googleUserInfo.email;
      userData.email_verified = true;

      // Save Google profile picture URL to media library (only if no profile image uploaded)
      if (googleUserInfo.picture && !profileImageFile) {
        const googleImageResult = await saveExternalImageToMedia(
          googleUserInfo.picture,
          'profile_image',
          userData.user_id as string
        );
        if (googleImageResult) {
          userData.profile_image_id = googleImageResult.mediaId;
        }
      }
    }

    // Add personal information
    if (date_of_birth) userData.date_of_birth = date_of_birth;
    if (gender) userData.gender = gender;
    if (address) userData.address = (address as string).trim();
    if (city) userData.city = (city as string).trim();
    if (state) userData.state = (state as string).trim();
    if (country) userData.country = (country as string).trim();
    if (zip) userData.zip = (zip as string).trim();

    // Add customer-specific fields
    if (user_type === 'customer') {
      if (birth_time) userData.birth_time = birth_time;
      if (birth_place) userData.birth_place = (birth_place as string).trim();
    }

    // Add astrologer-specific fields (with defaults for minimal signup)
    if (isExpert) {
      userData.experience_years = experience_years ? parseInt(experience_years as string) : 0;
      userData.bio = bio ? (bio as string).trim() : '';

      // Process arrays properly (with empty array defaults)
      userData.languages = Array.isArray(languages) ? languages :
                          typeof languages === 'string' && languages ? languages.split(',').map((l: string) => l.trim()).filter(Boolean) : [];
      userData.skills = Array.isArray(skills) ? skills :
                       typeof skills === 'string' && skills ? skills.split(',').map((s: string) => s.trim()).filter(Boolean) : [];
      userData.qualifications = Array.isArray(qualifications) ? qualifications :
                               typeof qualifications === 'string' && qualifications ? qualifications.split(',').map((q: string) => q.trim()).filter(Boolean) : [];
      
      // Use centralized default rates if not provided
      const defaultRates = getDefaultRates();
      userData.call_rate = call_rate ? parseFloat(call_rate as string) : defaultRates.call_rate;
      userData.chat_rate = chat_rate ? parseFloat(chat_rate as string) : defaultRates.chat_rate;
      userData.video_rate = video_rate ? parseFloat(video_rate as string) : defaultRates.video_rate;
      
      // Add bank details if provided
      if (bank_details && typeof bank_details === 'object') {
        const bankDetails = bank_details as Record<string, string>;
        userData.bank_details = {
          account_holder_name: bankDetails.account_holder_name || '',
          account_number: bankDetails.account_number || '',
          bank_name: bankDetails.bank_name || '',
          ifsc_code: bankDetails.ifsc_code || ''
        };
      }
      
      // Commission is set by admins only; a value sent at sign-up is ignored (it could set 0%)
      userData.commission_percentage = {
        call: 25,
        chat: 25,
        video: 25
      };
      
      // Note: Removed availability system - astrologers are available when online
      userData.rating = 0;
      userData.total_reviews = 0;
      userData.total_consultations = 0;
      userData.total_earnings = 0;
      userData.verification_documents = [];
      userData.approval_status = 'pending';
    }

    if (isMerch) {
      userData.business_name = typeof business_name === 'string' ? business_name.trim() : '';
      userData.gst_number = typeof gst_number === 'string' ? gst_number.trim().toUpperCase() : '';
      if (bank_details && typeof bank_details === 'object') {
        const b = bank_details as Record<string, string>;
        userData.bank_details = { account_holder_name: b.account_holder_name || '', account_number: b.account_number || '', bank_name: b.bank_name || '', ifsc_code: b.ifsc_code || '' };
      }
    }

    // Handle profile image upload if provided
    if (profileImageFile) {
      console.log('📸 [REGISTER] Starting profile image upload...');
      const uploadResult = await handleFileUpload(
        profileImageFile,
        'profile_image',
        userData.user_id as string
      );

      if (uploadResult) {
        userData.profile_image_id = uploadResult.mediaId;
        console.log('✅ [REGISTER] Profile image uploaded successfully:');
        console.log('   media_id:', uploadResult.mediaId);
        console.log('   file_path:', uploadResult.filePath);
      } else {
        console.log('❌ [REGISTER] Profile image upload failed');
      }
    } else {
      console.log('📸 [REGISTER] No profile image provided');
    }

    // Handle PAN card image upload for astrologers
    if ((isExpert || isMerch) && panCardImageFile) {
      const uploadResult = await handleFileUpload(
        panCardImageFile, 
        'pan_card', 
        userData.user_id as string
      );
      
      if (uploadResult) {
        userData.pan_card_id = uploadResult.mediaId;
      }
    }

    // Insert or update user in database
    let result;
    if (isUpdatingExisting && existingUserId) {
      // Update existing OTP record with full user data
      result = await usersCollection.updateOne(
        { _id: existingUserId },
        { $set: userData }
      );

      if (!result.modifiedCount && !result.matchedCount) {
        return NextResponse.json({
          success: false,
          error: 'REGISTRATION_FAILED',
          message: 'Failed to complete registration. Please try again.'
        }, { status: 500 });
      }
    } else {
      // Create new user
      try {
        result = await usersCollection.insertOne(userData);
      } catch (e) {
        // two sign-ups raced for the same username: the unique username_lc index rejects the second
        if ((e as { code?: number }).code === 11000 && /username_lc/.test(String((e as Error).message))) {
          return NextResponse.json({ success: false, error: 'USERNAME_TAKEN', message: 'That username is already taken. Please choose another.' }, { status: 409 });
        }
        throw e;
      }

      if (!result.insertedId) {
        return NextResponse.json({
          success: false,
          error: 'REGISTRATION_FAILED',
          message: 'Failed to create account. Please try again.'
        }, { status: 500 });
      }
    }
    const identity = await ensureUserIdentity(userData._id as ObjectId);
    if (identity) Object.assign(userData, identity);


    // Generate JWT tokens for immediate login
    const tokenPayload = {
      userId: userData.user_id,
      email: cleanEmail,
      full_name: userData.full_name,
      user_type: userData.user_type,
      account_status: userData.account_status,
      session_id: crypto.randomUUID()
    };

    const accessToken = JWTSecurity.generateAccessToken(tokenPayload);
    await recordLogin(request, userData.user_id, 'signup');
    const refreshToken = JWTSecurity.generateRefreshToken({
      userId: userData.user_id,
      session_id: tokenPayload.session_id
    });

    // Fire-and-forget: a mail failure must not fail the signup
    if (cleanEmail) {
      const mailUser = { name: String(userData.full_name), email: cleanEmail, phone: userData.phone_number as string | undefined, user_type: String(user_type), createdAt: new Date() };
      emailService.sendWelcomeEmail(mailUser).catch(e => console.error('welcome email failed:', e));
      if (isExpert || isMerch) emailService.sendAdminSignupNotification(mailUser).catch(e => console.error('admin signup email failed:', e));
    }

    // Prepare response
    const responseUser = {
      id: userData.user_id as string, // Use custom user_id instead of MongoDB ObjectId
      full_name: userData.full_name,
      username: userData.username || '', display_id: userData.display_id || '',
      email_address: userData.email_address,
      phone_number: userData.phone_number,
      user_type: userData.user_type,
      account_status: userData.account_status,
      verification_status: userData.verification_status,
      auth_type: userData.auth_type,
      profile_image_id: userData.profile_image_id || null,
      wallet_balance: userData.wallet_balance,
      is_online: false,
      email_verified: userData.email_verified,
      phone_verified: userData.phone_verified,
      created_at: userData.created_at
    };

    // Add type-specific data to response
    if (isMerch) Object.assign(responseUser, { business_name: userData.business_name, gst_number: userData.gst_number, bank_details: userData.bank_details });
    if (isExpert) {
      Object.assign(responseUser, {
        experience_years: userData.experience_years,
        bio: userData.bio,
        languages: userData.languages,
        skills: userData.skills,
        qualifications: userData.qualifications,
        call_rate: userData.call_rate,
        chat_rate: userData.chat_rate,
        video_rate: userData.video_rate,
        bank_details: userData.bank_details,
        commission_percentage: userData.commission_percentage,
        is_available: userData.is_available,
        rating: userData.rating,
        approval_status: userData.approval_status
      });
    }

    return NextResponse.json({
      success: true,
      message: `${user_type === 'pandit' ? 'Pandit' : user_type === 'astrologer' ? 'Astrologer' : isMerch ? 'Seller' : 'Customer'} account created successfully`,
      data: {
        user: responseUser,
        access_token: accessToken,
        refresh_token: refreshToken,
        expires_in: 7776000, // 90 days in seconds
        next_steps: isMerch
          ? ['Add your shop name, address, bank details and PAN', 'Wait for admin approval', 'Add products (each is reviewed before it goes live)']
          : isExpert
          ? ['Complete profile verification', 'Upload required documents', 'Wait for admin approval']
          : ['Verify your email address', 'Complete your profile', 'Start exploring astrologers']
      }
    }, { status: 201 });

  } catch (error) {
    console.error('Registration API error:', error);
    
    return NextResponse.json({
      success: false,
      error: 'INTERNAL_SERVER_ERROR',
      message: 'Registration failed due to server error. Please try again.'
    }, { status: 500 });
  }
}

// Handle CORS preflight requests
export async function OPTIONS() {
  return new NextResponse(null, {
    status: 200,
    headers: {
      'Access-Control-Allow-Origin': '*',
      'Access-Control-Allow-Methods': 'GET, POST, PUT, PATCH, DELETE, OPTIONS',
      'Access-Control-Allow-Headers': 'Content-Type, Authorization, X-Requested-With',
      'Access-Control-Max-Age': '86400',
    },
  });
}