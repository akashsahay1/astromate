import { createContext, useContext } from "react";
import type { BookingData } from "@/lib/bookings";

interface Ctx {
  startBooking: (data: BookingData) => void;
}

export const BookingFlowContext = createContext<Ctx>({ startBooking: () => {} });

export const useBookingFlow = () => useContext(BookingFlowContext);
