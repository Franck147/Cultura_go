"use client";

import { useEffect } from "react";
import { useRouter } from "next/navigation";
import { Cargando } from "@/components/ui";
import { useSesion } from "@/lib/sesion";

// Entrada: con sesión va al panel, sin sesión al login.
export default function Inicio() {
  const sesion = useSesion();
  const router = useRouter();
  useEffect(() => {
    if (sesion === undefined) return;
    router.replace(sesion ? "/inicio" : "/login");
  }, [sesion, router]);
  return (
    <div className="grid min-h-screen place-items-center">
      <Cargando />
    </div>
  );
}
