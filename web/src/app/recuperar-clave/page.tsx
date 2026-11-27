"use client";

import { Suspense, useState } from "react";
import Link from "next/link";
import { useSearchParams } from "next/navigation";
import { ArrowLeft, CheckCircle2, Dumbbell, Loader2, Moon, Sun } from "lucide-react";
import { motion } from "motion/react";
import { api, ok } from "@/lib/api/cliente";
import { useAlternarTema } from "@/lib/hooks";
import { Cargando, MensajeError, estiloCampo } from "@/components/ui";
import { CURVA } from "@/components/animacion";

function RecuperarContenido() {
  const sp = useSearchParams();
  const { oscuro, alternar } = useAlternarTema();
  const tokenInicial = sp.get("token") ?? "";

  const [paso, setPaso] = useState<"solicitar" | "restablecer" | "listo">(tokenInicial ? "restablecer" : "solicitar");
  const [email, setEmail] = useState("");
  const [token, setToken] = useState(tokenInicial);
  const [passwordNueva, setPasswordNueva] = useState("");
  const [enviando, setEnviando] = useState(false);
  const [error, setError] = useState<unknown>(null);
  const [aviso, setAviso] = useState("");

  async function solicitar(e: React.FormEvent) {
    e.preventDefault();
    setEnviando(true);
    setError(null);
    try {
      const r = await ok(api.POST("/auth/recuperar-clave", { body: { email } }));
      setAviso(r.mensaje);
      if (r.token_dev) setToken(r.token_dev);
      setPaso("restablecer");
    } catch (err) {
      setError(err);
    } finally {
      setEnviando(false);
    }
  }

  async function restablecer(e: React.FormEvent) {
    e.preventDefault();
    setEnviando(true);
    setError(null);
    try {
      await ok(api.POST("/auth/restablecer-clave", { body: { token, password_nueva: passwordNueva } }));
      setPaso("listo");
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

      <motion.div
        initial={{ opacity: 0, y: 12 }}
        animate={{ opacity: 1, y: 0 }}
        transition={{ duration: 0.22, ease: CURVA }}
        className="w-full max-w-md rounded-2xl border border-borde bg-superficie p-6 shadow-sm"
      >
        <div className="mb-5 flex items-center gap-2 text-marca">
          <Dumbbell className="size-5" aria-hidden />
          <span className="font-semibold">Cultura Fit</span>
        </div>

        {paso === "solicitar" && (
          <form onSubmit={solicitar} className="space-y-4">
            <div>
              <h1 className="text-xl font-semibold text-tinta">Recuperar contraseña</h1>
              <p className="mt-1 text-sm text-tenue">Ingresa tu correo y te enviaremos un enlace válido por 1 hora.</p>
            </div>
            {error !== null && <MensajeError error={error} />}
            <label className="block space-y-1.5">
              <span className="text-sm font-medium text-tinta">Correo</span>
              <input type="email" required value={email} onChange={(e) => setEmail(e.target.value)} className={`${estiloCampo} w-full`} placeholder="tu@correo.com" />
            </label>
            <button type="submit" disabled={enviando} className="flex w-full cursor-pointer items-center justify-center gap-2 rounded-lg bg-marca px-4 py-2.5 text-sm font-medium text-white hover:bg-marca-oscuro disabled:opacity-60">
              {enviando && <Loader2 className="size-4 animate-spin" />} Enviar instrucciones
            </button>
            <button type="button" onClick={() => setPaso("restablecer")} className="w-full text-center text-xs text-tenue hover:text-tinta">
              Ya tengo un código de recuperación
            </button>
          </form>
        )}

        {paso === "restablecer" && (
          <form onSubmit={restablecer} className="space-y-4">
            <div>
              <h1 className="text-xl font-semibold text-tinta">Nueva contraseña</h1>
              {aviso && <p className="mt-1 text-xs text-marca">{aviso}</p>}
            </div>
            {error !== null && <MensajeError error={error} />}
            <label className="block space-y-1.5">
              <span className="text-sm font-medium text-tinta">Token / código</span>
              <input required minLength={16} value={token} onChange={(e) => setToken(e.target.value)} className={`${estiloCampo} w-full font-mono text-xs`} />
            </label>
            <label className="block space-y-1.5">
              <span className="text-sm font-medium text-tinta">Nueva contraseña</span>
              <input type="password" required minLength={8} maxLength={128} value={passwordNueva} onChange={(e) => setPasswordNueva(e.target.value)} className={`${estiloCampo} w-full`} />
            </label>
            <button type="submit" disabled={enviando} className="flex w-full cursor-pointer items-center justify-center gap-2 rounded-lg bg-marca px-4 py-2.5 text-sm font-medium text-white hover:bg-marca-oscuro disabled:opacity-60">
              {enviando && <Loader2 className="size-4 animate-spin" />} Guardar nueva contraseña
            </button>
          </form>
        )}

        {paso === "listo" && (
          <div className="space-y-4 text-center">
            <CheckCircle2 className="mx-auto size-10 text-marca" />
            <h1 className="text-xl font-semibold text-tinta">Contraseña actualizada</h1>
            <p className="text-sm text-tenue">Ya puedes iniciar sesión con tu nueva contraseña.</p>
            <Link href="/login" className="inline-flex w-full items-center justify-center rounded-lg bg-marca px-4 py-2.5 text-sm font-medium text-white hover:bg-marca-oscuro">
              Ir a iniciar sesión
            </Link>
          </div>
        )}

        <div className="mt-5 border-t border-borde pt-4">
          <Link href="/login" className="inline-flex items-center gap-1.5 text-xs text-tenue hover:text-tinta">
            <ArrowLeft className="size-3.5" /> Volver al inicio de sesión
          </Link>
        </div>
      </motion.div>
    </main>
  );
}

export default function PaginaRecuperarClave() {
  return (
    <Suspense fallback={<div className="grid min-h-screen place-items-center bg-fondo"><Cargando /></div>}>
      <RecuperarContenido />
    </Suspense>
  );
}
