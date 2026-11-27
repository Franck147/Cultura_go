"use client";

import { useEffect, useState } from "react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { Dumbbell, Loader2, Moon, Sun } from "lucide-react";
import { motion } from "motion/react";
import { loginBff, ErrorApi } from "@/lib/api/cliente";
import { establecerSesion, useSesion } from "@/lib/sesion";
import { useAlternarTema } from "@/lib/hooks";
import { MensajeError, estiloCampo } from "@/components/ui";
import { CURVA } from "@/components/animacion";

export default function Login() {
  const router = useRouter();
  const sesion = useSesion();
  const { oscuro, alternar } = useAlternarTema();
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [enviando, setEnviando] = useState(false);
  const [error, setError] = useState<unknown>(null);

  useEffect(() => {
    if (sesion) router.replace("/inicio");
  }, [sesion, router]);

  async function entrar(e: React.FormEvent) {
    e.preventDefault();
    setEnviando(true);
    setError(null);
    try {
      const r = await loginBff(email, password);
      establecerSesion(r.perfil, r.empresas);
      router.replace("/inicio");
    } catch (err) {
      setError(err instanceof ErrorApi && err.status === 400 ? new ErrorApi(400, err.codigo, "Revise el correo y la contraseña (mínimo 8 caracteres)") : err);
    } finally {
      setEnviando(false);
    }
  }

  return (
    <main className="relative grid min-h-screen lg:grid-cols-2">
      <button
        type="button"
        onClick={() => alternar()}
        aria-label={oscuro ? "Cambiar a modo claro" : "Cambiar a modo oscuro"}
        className="absolute right-4 top-4 rounded-lg border border-borde bg-superficie p-2 text-tenue shadow-sm hover:bg-superficie-alt hover:text-tinta"
      >
        {oscuro ? <Sun className="size-4" /> : <Moon className="size-4" />}
      </button>

      <section className="hidden flex-col justify-between bg-barra p-10 text-white lg:flex">
        <div className="flex items-center gap-2.5 text-lg font-semibold">
          <Dumbbell className="size-6 text-emerald-400" aria-hidden /> Cultura Fit
        </div>
        <div>
          <p className="text-3xl font-semibold leading-tight">Ventas, caja, inventario y reportes de tus sucursales en un solo lugar.</p>
          <p className="mt-3 text-sm text-white/60">Suplementos deportivos · Ayacucho · PEN (S/)</p>
        </div>
        <p className="text-xs text-white/40">ERP & POS Multi-Sucursal</p>
      </section>

      <section className="flex items-center justify-center p-6">
        <motion.form
          initial={{ opacity: 0, y: 12 }}
          animate={{ opacity: 1, y: 0 }}
          transition={{ duration: 0.22, ease: CURVA }}
          onSubmit={entrar}
          className="w-full max-w-sm space-y-5"
        >
          <div>
            <div className="mb-3 flex items-center gap-2 text-marca lg:hidden">
              <Dumbbell className="size-5" aria-hidden />
              <span className="font-semibold">Cultura Fit</span>
            </div>
            <h1 className="text-2xl font-semibold tracking-tight text-tinta">Iniciar sesión</h1>
            <p className="mt-1 text-sm text-tenue">Ingresa con tu cuenta de empleado.</p>
          </div>
          {error !== null && <MensajeError error={error} />}
          <label className="block space-y-1.5">
            <span className="text-sm font-medium text-tinta">Correo</span>
            <input type="email" required autoComplete="username" value={email} onChange={(e) => setEmail(e.target.value)}
              className={`${estiloCampo} w-full`} placeholder="tu@correo.com" />
          </label>
          <label className="block space-y-1.5">
            <span className="text-sm font-medium text-tinta">Contraseña</span>
            <input type="password" required autoComplete="current-password" value={password} onChange={(e) => setPassword(e.target.value)}
              className={`${estiloCampo} w-full`} />
          </label>
          <button type="submit" disabled={enviando}
            className="flex w-full cursor-pointer items-center justify-center gap-2 rounded-lg bg-marca px-4 py-2.5 text-sm font-medium text-white hover:bg-marca-oscuro disabled:opacity-60">
            {enviando && <Loader2 className="size-4 animate-spin" aria-hidden />} Entrar
          </button>
          <div className="flex items-center justify-between text-xs">
            <Link href="/recuperar-clave" className="font-medium text-marca hover:underline">¿Olvidaste tu contraseña?</Link>
            <Link href="/invitacion" className="text-tenue hover:text-tinta hover:underline">Tengo invitación</Link>
          </div>
          <p className="rounded-lg border border-borde bg-superficie-alt p-3 text-xs text-tenue">
            Demo local: <span className="font-mono text-tinta">admin@culturafit.test</span> · <span className="font-mono text-tinta">CulturaFit#2026</span>
          </p>
        </motion.form>
      </section>
    </main>
  );
}
