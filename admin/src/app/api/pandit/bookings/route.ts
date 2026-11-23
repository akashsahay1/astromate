import { listAssignedBookings } from '@/lib/expert-bookings';

// GET ?status=assigned,confirmed&page&limit → bookings assigned to the calling pandit.
export const GET = listAssignedBookings('pandit');
