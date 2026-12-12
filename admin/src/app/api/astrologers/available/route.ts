import { NextRequest, NextResponse } from 'next/server';
import DatabaseService from '../../../../lib/database';
import { Media } from '@/models';

// Helper function to get base URL for images
function getBaseUrl(request: NextRequest): string {
  // For production, use the configured image server URL
  if (process.env.NODE_ENV === 'production') {
    return process.env.IMAGE_BASE_URL || 'https://api.astromate.online';
  }

  // For development, use the request host
  const host = request.headers.get('host');
  return `http://${host}`;
}

// Old records can hold "Hindi, English" text instead of a list; apps and the website expect a list
const toList = (v: unknown): string[] =>
  Array.isArray(v) ? v.map(String) : typeof v === 'string' ? v.split(',').map(s => s.trim()).filter(Boolean) : [];

export async function GET(request: NextRequest) {
  try {
    const _ip = request.headers.get('x-forwarded-for') || request.headers.get('x-real-ip') || 'unknown';

    const { searchParams } = new URL(request.url);
    
    // Sanitize and validate query parameters
    const limit = Math.min(parseInt(searchParams.get('limit') || '10'), 50); // Max 50
    const offset = Math.max(parseInt(searchParams.get('offset') || '0'), 0);
    const onlineOnly = searchParams.get('online_only') === 'true';
    const featuredOnly = searchParams.get('featured') !== 'false'; // Default to true for backward compatibility
    // const specialization = searchParams.get('specialization');
    // const minRating = parseFloat(searchParams.get('min_rating') || '0');
    // const maxRate = parseFloat(searchParams.get('max_rate') || '1000');
    // const sortBy = searchParams.get('sort_by') || 'rating'; // rating, experience, rate

    const usersCollection = await DatabaseService.getCollection('users');

    // Build query for available astrologers - only verified ones with complete profiles
    const query: Record<string, unknown> = {
      user_type: 'astrologer', // Only use standardized user_type field
      account_status: 'active',
      verification_status: 'verified'
    };

    // Only filter by featured if requested (default is true for backward compatibility)
    if (featuredOnly) {
      query.is_featured = true;
    }

    if (onlineOnly) {
      query.is_online = true;
      query.$or = [{ fcm_token: { $nin: [null, ''] } }, { voip_token: { $nin: [null, ''] } }]; // phone can ring
    }

    // Get astrologers with their profile data
    const astrologers = await usersCollection.find(query)
      .sort({ is_featured: -1, is_online: -1, created_at: -1 }) // the one featured expert first, then online, then newest
      .skip(offset)
      .limit(limit)
      .toArray();

    // Optimized bulk session count calculation
    const sessionsCollection = await DatabaseService.getCollection('sessions');
    // sessions store the expert's user_id (not Mongo _id); count completed, paid consultations only
    const astrologerIds = astrologers.map(a => a.user_id);

    const sessionCounts = await sessionsCollection.aggregate([
      {
        $match: {
          astrologer_id: { $in: astrologerIds },
          status: 'completed',
          total_amount: { $gt: 0 }
        }
      },
      {
        $group: {
          _id: '$astrologer_id',
          count: { $sum: 1 }
        }
      }
    ]).toArray();

    const astrologerSessionCounts = new Map();
    sessionCounts.forEach(item => {
      astrologerSessionCounts.set(item._id.toString(), item.count);
    });

    // Get base URL for image resolution
    const baseUrl = getBaseUrl(request);

    // Format the response with resolved profile images
    const formattedAstrologers = await Promise.all(
      astrologers.map(async (astrologer) => {
        const realSessionCount = astrologerSessionCounts.get(astrologer.user_id) || 0;
        
        // Resolve profile image from media library or fallback
        const resolvedProfileImage = await Media.resolveProfileImage(astrologer, baseUrl);
        
        return {
          id: astrologer.user_id, // Use custom user_id instead of MongoDB _id
          full_name: astrologer.full_name,
          username: astrologer.username || '',
          display_id: astrologer.display_id || '',
          profile_image_id: astrologer.profile_image_id, // Include the media reference ID
          social_auth_profile_image: astrologer.social_auth_profile_image, // Include social image URL
          profile_image: resolvedProfileImage, // Include resolved image URL
          bio: astrologer.bio || '',
          qualifications: toList(astrologer.qualifications),
          certificates: (astrologer.certificates || []).map((c: { name: string; url: string }) => ({ name: c.name, url: c.url })),
          skills: toList(astrologer.skills),
          languages: toList(astrologer.languages),
          experience_years: astrologer.experience_years ?? 0,
          // "Online" = switch on AND a phone that can ring; accounts never signed in on a phone stay offline
          is_online: canRing(astrologer),
          // live 'online' | 'busy' | 'offline' kept by server.mjs (the apps then follow socket updates)
          status: (globalThis as { __astromateStatus?: Map<string, string> }).__astromateStatus?.get(astrologer.user_id) ?? (canRing(astrologer) ? 'online' : 'offline'),
          is_featured: astrologer.is_featured === true,
          account_status: astrologer.account_status,
          verification_status: astrologer.verification_status || 'pending', // Include verification status
          rating: astrologer.rating ?? 0, // real rating only; new astrologers have none
          total_reviews: astrologer.total_reviews || 0,
          total_consultations: realSessionCount, // Use real count from sessions collection
          chat_rate: astrologer.chat_rate || 30, // same default chat creation and billing use (chat/route.ts, server.mjs)
          call_rate: astrologer.call_rate || 25,
          video_rate: astrologer.video_rate || 35,
          is_available: canRing(astrologer),
          created_at: astrologer.created_at,
          updated_at: astrologer.updated_at
        };
      })
    );

    // Database connection is managed by DatabaseService

    return NextResponse.json({
      success: true,
      data: {
        astrologers: formattedAstrologers,
        total_count: formattedAstrologers.length,
        offset,
        limit,
        has_more: formattedAstrologers.length === limit
      }
    });

  } catch(error) {
    console.error(error);
    return NextResponse.json({
      success: false,
      error: 'Internal server error',
      message: 'An error occurred while retrieving astrologers'
    }, { status: 500 });
  }
}

function canRing(u: Record<string, unknown>) {
  return u.is_online === true && !!(u.fcm_token || u.voip_token);
}
