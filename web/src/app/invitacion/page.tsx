"use client";

import { Suspense, useState } from "react";
import Link from "next/link";
import { useRouter, useSearchParams } from "next/navigation";
import { ArrowLeft, Dumbbell, Loader2, Moon, Sun } from "lucide-react";
import { motion } from "motion/react";
import { aceptarInvitacionBff } from "@/lib/api/cliente";
import { establecerSesion } from "@/lib/sesion";
import { useAlternarTema } from "@/lib/hooks";
import { Cargando, MensajeError, estiloCampo } from "@/components/ui";
import { CURVA } from "@/components/animacion";

function InvitacionContenido() {
  const sp = useSearchParams();
  const router = useRouter();
  const { oscuro, alternar } = useAlternarTema();

  const [token, setToken] = useState(sp.get("token") ?? "");
  const [password, setPassword] = useState("");
  const [telefono, setTelefono] = useState("");
  const [enviando, setEnviando] = useState(false);
  const [error, setError] = useState<unknown>(null);

  async function aceptar(e: React.FormEvent) {
    e.preventDefault();
    setEnviando(true);
    setError(null);
    try {
      const r = await aceptarInvitacionBff({ token: token.trim(), password, telefono: telefono.trim() || undefined });
      establecerSesion(r.perfil, r.empresas);
      router.replace("/inicio");
    } catch (err) {
      setError(err);
    } finally {
      setEnviando(false);
    }
  }

  return (
    <main className="relative flex min-h-screen items-center justify-center bg-fondo p-6">
      <button
        type="button"
        onClick={() => alternar()}
        aria-label={oscuro ? "Cambiar a modo claro" : "Cambiar a modo oscuro"}
        className="absolute right-4 top-4 rounded-lg border border-borde bg-superficie p-2 text-tenue shadow-sm hover:bg-superficie-alt hover:text-tinta"
      >
        {oscuro ? <Sun className="size-4" /> : <Moon className="size-4" />}
      </button>

      <motion.form
        initial={{ opacity: 0, y: 12 }}
        animate={{ opacity: 1, y: 0 }}
        transition={{ duration: 0.22, ease: CURVA }}
        onSubmit={aceptar}
        className="w-full max-w-md space-y-4 rounded-2xl border border-borde bg-superficie p-6 shadow-sm"
      >
        <div className="flex items-center gap-2 text-marca">
          <Dumbbell className="size-5" aria-hidden />
          <span className="font-semibold">Cultura Fit</span>
        </div>
        <div>
          <h1 className="text-xl font-semibold text-tinta">Aceptar invitación</h1>
          <p className="mt-1 text-sm text-tenue">Define tu contraseña para activar tu acceso al equipo.</p>
        </div>
        {error !== null && <MensajeError error={error} />}
        <label className="block space-y-1.5">
          <span className="text-sm font-medium text-tinta">Código de invitación</span>
          <input required minLength={16} value={token} onChange={(e) => setToken(e.target.value)} className={`${estiloCampo} w-full font-mono text-xs`} />
        </label>
        <label className="block space-y-1.5">
          <span className="text-sm font-medium text-tinta">Contraseña (mínimo 8 caracteres)</span>
          <input type="password" required minLength={8} maxLength={128} value={password} onChange={(e) => setPassword(e.target.value)} className={`${estiloCampo} w-full`} />
        </label>
        <label className="block space-y-1.5">
          <span className="text-sm font-medium text-tinta">Teléfono (opcional)</span>
          <input maxLength={20} value={telefono} onChange={(e) => setTelefono(e.target.value)} className={`${estiloCampo} w-full`} />
        </label>
        <button type="submit" disabled={enviando} className="flex w-full cursor-pointer items-center justify-center gap-2 rounded-lg bg-marca px-4 py-2.5 text-sm font-medium text-white hover:bg-marca-oscuro disabled:opacity-60">
          {enviando && <Loader2 className="size-4 animate-spin" />} Activar cuenta y entrar
        </button>
        <div className="border-t border-borde pt-4">
          <Link href="/login" className="inline-flex items-center gap-1.5 text-xs text-tenue hover:text-tinta">
            <ArrowLeft className="size-3.5" /> Ir al inicio de sesión
          </Link>
        </div>
      </motion.form>
    </main>
  );
}

export default function PaginaInvitacion() {
  return (
    <Suspense fallback={<div className="grid min-h-screen place-items-center bg-fondo"><Cargando /></div>}>
      <InvitacionContenido />
    </Suspense>
  );
}
