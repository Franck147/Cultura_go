"use client";

import { useEffect, useRef, type ReactNode } from "react";
import { CheckCircle2, Loader2, X, XCircle } from "lucide-react";
import { AnimatePresence, motion } from "motion/react";
import { descartar, useAvisos } from "@/lib/avisos";
import { ErrorApi } from "@/lib/api/cliente";
import { CURVA } from "./animacion";
import { MensajeError, estiloCampo } from "./ui";

// Ventanas abiertas, de abajo hacia arriba: Escape solo cierra la última.
const pilaModales: number[] = [];
let siguienteModal = 0;

export function Modal({ titulo, descripcion, onCerrar, children, ancho = "max-w-lg" }: {
  titulo: string; descripcion?: string; onCerrar: () => void; children: ReactNode; ancho?: string;
}) {
  const ref = useRef<HTMLDivElement>(null);
  const cerrar = useRef(onCerrar);
  useEffect(() => {
    cerrar.current = onCerrar;
  });
  useEffect(() => {
    const id = ++siguienteModal;
    pilaModales.push(id);
    const tecla = (e: KeyboardEvent) => e.key === "Escape" && pilaModales[pilaModales.length - 1] === id && cerrar.current();
    document.addEventListener("keydown", tecla);
    ref.current?.querySelector<HTMLElement>("form input, form select, form textarea")?.focus();
    return () => {
      document.removeEventListener("keydown", tecla);
      pilaModales.splice(pilaModales.indexOf(id), 1);
    };
  }, []);
  return (
    <div className="fixed inset-0 z-50 flex items-end justify-center p-0 sm:items-center sm:p-4 print:hidden" role="dialog" aria-modal="true" aria-label={titulo}>
      <motion.div
        initial={{ opacity: 0 }}
        animate={{ opacity: 1 }}
        transition={{ duration: 0.16 }}
        className="absolute inset-0 bg-black/50 backdrop-blur-[1px]"
        onClick={onCerrar}
      />
      <motion.div
        ref={ref}
        initial={{ opacity: 0, y: 16, scale: 0.98 }}
        animate={{ opacity: 1, y: 0, scale: 1 }}
        transition={{ duration: 0.2, ease: CURVA }}
        className={`relative flex max-h-[90vh] w-full ${ancho} flex-col overflow-hidden rounded-t-2xl border border-borde bg-superficie shadow-xl sm:rounded-2xl`}
      >
        <header className="flex shrink-0 items-start justify-between gap-4 border-b border-borde bg-superficie px-6 py-4">
          <div>
            <h2 className="text-base font-semibold text-tinta">{titulo}</h2>
            {descripcion && <p className="mt-0.5 text-sm text-tenue">{descripcion}</p>}
          </div>
          <button type="button" onClick={onCerrar} className="rounded-md p-1 text-tenue hover:bg-superficie-alt hover:text-tinta" aria-label="Cerrar"><X className="size-5" /></button>
        </header>
        <div className="min-h-0 flex-1 overflow-y-auto px-6 py-5 pb-6">{children}</div>
      </motion.div>
    </div>
  );
}

export function FormularioAccion({ onEnviar, onCancelar, enviando, deshabilitado = false, error, textoEnviar, children, peligro = false }: {
  onEnviar: () => void; onCancelar: () => void; enviando: boolean; deshabilitado?: boolean; error: unknown; textoEnviar: string; children: ReactNode; peligro?: boolean;
}) {
  return (
    <form className="space-y-4" onSubmit={(e) => { e.preventDefault(); onEnviar(); }}>
      {children}
      {error ? <ErrorFormulario error={error} /> : null}
      <div className="flex justify-end gap-2 pt-2">
        <button type="button" onClick={onCancelar} className="rounded-lg border border-borde px-3.5 py-2 text-sm font-medium text-tinta hover:bg-superficie-alt">Cancelar</button>
        <button type="submit" disabled={enviando || deshabilitado}
          className={`inline-flex items-center gap-2 rounded-lg px-3.5 py-2 text-sm font-medium text-white disabled:opacity-60 ${peligro ? "bg-red-600 hover:bg-red-700" : "bg-marca hover:bg-marca-oscuro"}`}>
          {enviando && <Loader2 className="size-4 animate-spin" aria-hidden />} {textoEnviar}
        </button>
      </div>
    </form>
  );
}

function ErrorFormulario({ error }: { error: unknown }) {
  const campos = error instanceof ErrorApi ? error.campos : [];
  return (
    <div className="space-y-2">
      <MensajeError error={error} />
      {campos.length > 0 && (
        <ul className="list-inside list-disc text-xs text-red-700 dark:text-red-300">
          {campos.map((c, i) => <li key={i}><span className="font-mono">{c.campo}</span>: {c.mensaje}</li>)}
        </ul>
      )}
    </div>
  );
}

export function Campo({ etiqueta, ayuda, children, className = "" }: { etiqueta: string; ayuda?: ReactNode; children: ReactNode; className?: string }) {
  return (
    <label className={`block space-y-1.5 ${className}`}>
      <span className="text-sm font-medium text-tinta">{etiqueta}</span>
      {children}
      {ayuda && <span className="block text-xs text-tenue">{ayuda}</span>}
    </label>
  );
}

export const campo = `${estiloCampo} w-full`;

export function aDinero(valor: string) {
  const n = Number(valor.replace(",", "."));
  return Number.isFinite(n) ? n.toFixed(2) : valor;
}

export function aCantidad(valor: string) {
  const n = Number(valor.replace(",", "."));
  return Number.isFinite(n) ? String(Math.round(n * 1000) / 1000) : valor;
}

export function Avisos() {
  const avisos = useAvisos();
  return (
    <div className="pointer-events-none fixed bottom-20 right-4 z-[60] flex w-80 max-w-[calc(100vw-2rem)] flex-col gap-2 sm:bottom-4 print:hidden" aria-live="polite">
      <AnimatePresence>
        {avisos.map((a) => (
          <motion.div
            key={a.id}
            initial={{ opacity: 0, y: 12, scale: 0.96 }}
            animate={{ opacity: 1, y: 0, scale: 1 }}
            exit={{ opacity: 0, y: 8, scale: 0.96 }}
            transition={{ duration: 0.18, ease: CURVA }}
            className={`pointer-events-auto flex items-start gap-2 rounded-lg border px-4 py-3 text-sm shadow-lg ${
              a.tono === "exito"
                ? "border-emerald-200 bg-emerald-50 text-emerald-900 dark:border-emerald-800 dark:bg-emerald-950/90 dark:text-emerald-100"
                : "border-red-200 bg-red-50 text-red-900 dark:border-red-800 dark:bg-red-950/90 dark:text-red-100"
            }`}
          >
            {a.tono === "exito" ? <CheckCircle2 className="mt-0.5 size-4 shrink-0" /> : <XCircle className="mt-0.5 size-4 shrink-0" />}
            <span className="flex-1">{a.texto}</span>
            <button onClick={() => descartar(a.id)} aria-label="Descartar"><X className="size-3.5" /></button>
          </motion.div>
        ))}
      </AnimatePresence>
    </div>
  );
}
