import { updateAssignedBooking } from '@/lib/expert-bookings';

// PATCH { action: 'accept' | 'complete' | 'decline', reason? } on a booking assigned to the calling astrologer.
export const PATCH = updateAssignedBooking('astrologer');
