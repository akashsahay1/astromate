import Swal from "sweetalert2";
import type { ReactNode } from "react";

// Every website message is a centred SweetAlert2 pop-up (same as the admin panel).
// Same API as before: const { toast } = useToast(); toast({ title, description, variant: "destructive" }).
type Toast = { title?: ReactNode; description?: ReactNode; variant?: "default" | "destructive" | null };
const str = (v?: ReactNode) => (typeof v === "string" || typeof v === "number" ? String(v) : undefined);

function toast({ title, description, variant }: Toast) {
  const err = variant === "destructive";
  void Swal.fire({
    icon: err ? "error" : "success",
    title: str(title),
    text: str(description),
    confirmButtonText: "OK",
    confirmButtonColor: "#DB0007", // brand red
    // success closes itself; errors wait for OK
    ...(err ? {} : { timer: 2500, timerProgressBar: true }),
  });
  return { dismiss: () => Swal.close() };
}

function useToast() {
  return { toast, dismiss: () => Swal.close() };
}

export { useToast, toast };
