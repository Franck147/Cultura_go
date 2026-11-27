"use client";

import { useEffect, useState } from "react";
import { useRouter } from "next/navigation";
import { Dumbbell, Loader2 } from "lucide-react";
import { api, ok, ErrorApi } from "@/lib/api/cliente";
import { iniciarSesion, useSesion } from "@/lib/sesion";
import { MensajeError, estiloCampo } from "@/components/ui";

export default function Login() {
  const router = useRouter();
  const sesion = useSesion();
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
      const r = await ok(api.POST("/auth/login", { body: { email, password } }));
      iniciarSesion(r.tokens, r.perfil);
      router.replace("/inicio");
    } catch (err) {
      setError(err instanceof ErrorApi && err.status === 400 ? new ErrorApi(400, err.codigo, "Revise el correo y la contraseña (mínimo 8 caracteres)") : err);
    } finally {
      setEnviando(false);
    }
  }

  return (
    <main className="grid min-h-screen lg:grid-cols-2">
      <section className="hidden flex-col justify-between bg-barra p-10 text-white lg:flex">
        <div className="flex items-center gap-2 text-lg font-semibold">
          <Dumbbell className="size-6 text-emerald-400" aria-hidden /> Cultura Fit
        </div>
        <div>
          <p className="text-3xl font-semibold leading-tight">Ventas, caja e inventario de tus sucursales en un solo lugar.</p>
          <p className="mt-3 text-sm text-white/60">Suplementos deportivos · Ayacucho</p>
        </div>
        <p className="text-xs text-white/40">Panel administrativo</p>
      </section>

      <section className="flex items-center justify-center p-6">
        <form onSubmit={entrar} className="w-full max-w-sm space-y-5">
          <div>
            <h1 className="text-2xl font-semibold tracking-tight">Iniciar sesión</h1>
            <p className="mt-1 text-sm text-tenue">Ingresa con tu cuenta de empleado.</p>
          </div>
          {error !== null && <MensajeError error={error} />}
          <label className="block space-y-1.5">
            <span className="text-sm font-medium">Correo</span>
            <input type="email" required autoComplete="username" value={email} onChange={(e) => setEmail(e.target.value)}
              className={`${estiloCampo} w-full`} placeholder="tu@correo.com" />
          </label>
          <label className="block space-y-1.5">
            <span className="text-sm font-medium">Contraseña</span>
            <input type="password" required autoComplete="current-password" value={password} onChange={(e) => setPassword(e.target.value)}
              className={`${estiloCampo} w-full`} />
          </label>
          <button type="submit" disabled={enviando}
            className="flex w-full items-center justify-center gap-2 rounded-lg bg-marca px-4 py-2.5 text-sm font-medium text-white hover:bg-marca-oscuro disabled:opacity-60">
            {enviando && <Loader2 className="size-4 animate-spin" aria-hidden />} Entrar
          </button>
          <p className="rounded-lg bg-zinc-100 p-3 text-xs text-tenue">
            Demo local: <span className="font-mono">admin@culturafit.test</span> · <span className="font-mono">CulturaFit#2026</span>
          </p>
        </form>
      </section>
    </main>
  );
}
