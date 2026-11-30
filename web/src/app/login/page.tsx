"use client";

import { useEffect, useState } from "react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { ArrowRight, Eye, EyeOff, Loader2, Lock, Mail, Moon, Sun } from "lucide-react";
import { motion } from "motion/react";
import { loginBff, ErrorApi } from "@/lib/api/cliente";
import { establecerSesion, useSesion } from "@/lib/sesion";
import { useAlternarTema } from "@/lib/hooks";
import { MensajeError } from "@/components/ui";
import { CURVA } from "@/components/animacion";

const campoConIcono =
  "w-full rounded-xl border border-borde bg-superficie-alt/60 py-2.5 pl-10 pr-3 text-sm text-tinta placeholder:text-tenue/70 transition-colors focus:border-marca focus:bg-superficie focus:outline-none focus:ring-2 focus:ring-marca/20";

export default function Login() {
  const router = useRouter();
  const sesion = useSesion();
  const { oscuro, alternar } = useAlternarTema();
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [verClave, setVerClave] = useState(false);
  const [enviando, setEnviando] = useState(false);
  const [error, setError] = useState<unknown>(null);

  useEffect(() => {
    if (sesion) router.replace(destinoTrasLogin());
  }, [sesion, router]);

  async function entrar(e: React.FormEvent) {
    e.preventDefault();
    setEnviando(true);
    setError(null);
    try {
      const r = await loginBff(email, password);
      establecerSesion(r.perfil, r.empresas);
      router.replace(destinoTrasLogin());
    } catch (err) {
      setError(err instanceof ErrorApi && err.status === 400 ? new ErrorApi(400, err.codigo, "Revise el correo y la contraseña (mínimo 8 caracteres)") : err);
    } finally {
      setEnviando(false);
    }
  }

  return (
    <main className="relative grid min-h-screen bg-superficie lg:grid-cols-[minmax(0,1.1fr)_minmax(0,1fr)]">
      <button
        type="button"
        onClick={() => alternar()}
        aria-label={oscuro ? "Cambiar a modo claro" : "Cambiar a modo oscuro"}
        className="absolute right-4 top-4 z-10 rounded-lg border border-borde bg-superficie p-2 text-tenue shadow-sm hover:bg-superficie-alt hover:text-tinta"
      >
        {oscuro ? <Sun className="size-4" /> : <Moon className="size-4" />}
      </button>

      {/* Foto del local: banda superior en móvil, mitad izquierda en escritorio */}
      <section className="relative h-44 overflow-hidden sm:h-56 lg:h-auto">
        {/* eslint-disable-next-line @next/next/no-img-element */}
        <img src="/marca/login-local.webp" alt="Equipo de Cultura Fit en la tienda" className="absolute inset-0 size-full object-cover" />
        <div className="absolute inset-0 bg-gradient-to-t from-black/70 via-black/10 to-transparent" />
        <div className="absolute inset-x-0 bottom-0 hidden p-10 text-white lg:block">
          <p className="max-w-md text-2xl font-semibold leading-snug">Ventas, caja, inventario y recetas de tus sucursales en un solo lugar.</p>
          <p className="mt-2 text-sm text-white/75">Nutrición deportiva & suplementos</p>
        </div>
      </section>

      <section className="flex items-center justify-center px-6 py-10">
        <motion.div
          initial={{ opacity: 0, y: 12 }}
          animate={{ opacity: 1, y: 0 }}
          transition={{ duration: 0.25, ease: CURVA }}
          className="w-full max-w-sm"
        >
          {/* eslint-disable-next-line @next/next/no-img-element */}
          <img src="/marca/logo-cultura-fit.webp" alt="Cultura Fit" className="mx-auto h-16 w-auto rounded-2xl shadow-md" />
          <div className="mt-6 text-center">
            <h1 className="text-2xl font-semibold tracking-tight text-tinta">Bienvenido de nuevo</h1>
            <p className="mt-1 text-sm text-tenue">Ingresa tus credenciales para administrar la tienda</p>
          </div>

          <form onSubmit={entrar} className="mt-7 space-y-4">
            {error !== null && <MensajeError error={error} />}
            <label className="block space-y-1.5">
              <span className="text-sm font-medium text-tinta">Correo electrónico</span>
              <span className="relative block">
                <Mail className="pointer-events-none absolute left-3.5 top-1/2 size-4 -translate-y-1/2 text-tenue" aria-hidden />
                <input type="email" required autoComplete="username" value={email} onChange={(e) => setEmail(e.target.value)}
                  className={campoConIcono} placeholder="tu@correo.com" />
              </span>
            </label>
            <label className="block space-y-1.5">
              <span className="text-sm font-medium text-tinta">Contraseña</span>
              <span className="relative block">
                <Lock className="pointer-events-none absolute left-3.5 top-1/2 size-4 -translate-y-1/2 text-tenue" aria-hidden />
                <input type={verClave ? "text" : "password"} required autoComplete="current-password" value={password}
                  onChange={(e) => setPassword(e.target.value)} className={`${campoConIcono} pr-10`} placeholder="••••••••" />
                <button type="button" onClick={() => setVerClave((v) => !v)} aria-label={verClave ? "Ocultar contraseña" : "Mostrar contraseña"}
                  className="absolute right-2.5 top-1/2 -translate-y-1/2 rounded p-1 text-tenue hover:text-tinta">
                  {verClave ? <EyeOff className="size-4" /> : <Eye className="size-4" />}
                </button>
              </span>
            </label>
            <div className="flex justify-end">
              <Link href="/recuperar-clave" className="text-xs font-medium text-marca hover:underline">¿Olvidaste tu contraseña?</Link>
            </div>
            <button type="submit" disabled={enviando}
              className="flex w-full cursor-pointer items-center justify-center gap-2 rounded-xl bg-marca px-4 py-3 text-sm font-semibold text-white shadow-md shadow-marca/25 transition-colors hover:bg-marca-oscuro disabled:opacity-60">
              {enviando ? <Loader2 className="size-4 animate-spin" aria-hidden /> : null}
              Ingresar al sistema
              {!enviando && <ArrowRight className="size-4" aria-hidden />}
            </button>
            <p className="text-center text-xs text-tenue">
              ¿Te invitaron al equipo? <Link href="/invitacion" className="font-medium text-marca hover:underline">Activa tu cuenta</Link>
            </p>
            {process.env.NODE_ENV !== "production" && (
              <p className="rounded-lg border border-dashed border-borde p-3 text-center text-xs text-tenue">
                Demo local: <span className="font-mono text-tinta">admin@culturafit.test</span> · <span className="font-mono text-tinta">CulturaFit#2026</span>
              </p>
            )}
          </form>
          <p className="mt-10 text-center text-xs text-tenue">© 2026 Cultura Fit · Todos los derechos reservados</p>
        </motion.div>
      </section>
    </main>
  );
}

/** Ruta interna a la que volver tras iniciar sesión (?siguiente=…); nunca otro sitio. */
function destinoTrasLogin() {
  if (typeof window === "undefined") return "/inicio";
  const s = new URLSearchParams(window.location.search).get("siguiente") ?? "";
  return s.startsWith("/") && !s.startsWith("//") && !s.startsWith("/\\") && !s.startsWith("/login") ? s : "/inicio";
}
