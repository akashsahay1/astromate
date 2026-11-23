import { listAssignedBookings } from '@/lib/expert-bookings';

// GET ?status=assigned,confirmed&page&limit → bookings assigned to the calling astrologer.
export const GET = listAssignedBookings('astrologer');
