import { Suspense } from "react";
import type { Metadata } from "next";

// El enlace del ticket es privado del cliente: que no lo indexen los buscadores
export const metadata: Metadata = {
  title: "Tu ticket de compra",
  robots: { index: false, follow: false },
};

// El token llega en la URL al abrir el enlace: la página se arma en el navegador
export default function LayoutTicket({ children }: { children: React.ReactNode }) {
  return <Suspense fallback={<main className="min-h-dvh bg-fondo" />}>{children}</Suspense>;
}
