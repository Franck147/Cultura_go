"use client";

import { useEffect, useRef, type ReactNode } from "react";
import { CheckCircle2, Loader2, X, XCircle } from "lucide-react";
import { descartar, useAvisos } from "@/lib/avisos";
import { ErrorApi } from "@/lib/api/cliente";
import { MensajeError, estiloCampo } from "./ui";

/** Ventana modal accesible (Escape y clic fuera cierran; foco al abrir). */
export function Modal({ titulo, descripcion, onCerrar, children, ancho = "max-w-lg" }: {
  titulo: string; descripcion?: string; onCerrar: () => void; children: ReactNode; ancho?: string;
}) {
  const ref = useRef<HTMLDivElement>(null);
  const cerrar = useRef(onCerrar);
  useEffect(() => {
    cerrar.current = onCerrar;
  });
  useEffect(() => {
    const tecla = (e: KeyboardEvent) => e.key === "Escape" && cerrar.current();
    document.addEventListener("keydown", tecla);
    ref.current?.querySelector<HTMLElement>("form input, form select, form textarea")?.focus();
    return () => document.removeEventListener("keydown", tecla);
  }, []);
  return (
    <div className="fixed inset-0 z-50 flex items-end justify-center p-0 sm:items-center sm:p-4" role="dialog" aria-modal="true" aria-label={titulo}>
      <div className="absolute inset-0 bg-black/40" onClick={onCerrar} />
      <div ref={ref} className={`relative max-h-[92vh] w-full ${ancho} overflow-y-auto rounded-t-2xl bg-superficie shadow-xl sm:rounded-2xl`}>
        <header className="sticky top-0 z-10 flex items-start justify-between gap-4 border-b border-borde bg-superficie px-6 py-4">
          <div>
            <h2 className="text-base font-semibold">{titulo}</h2>
            {descripcion && <p className="mt-0.5 text-sm text-tenue">{descripcion}</p>}
          </div>
          <button type="button" onClick={onCerrar} className="rounded-md p-1 hover:bg-fondo" aria-label="Cerrar"><X className="size-5" /></button>
        </header>
        <div className="px-6 py-5">{children}</div>
      </div>
    </div>
  );
}

/** Formulario de una acción: muestra el error de la API y los botones. */
export function FormularioAccion({ onEnviar, onCancelar, enviando, error, textoEnviar, children, peligro = false }: {
  onEnviar: () => void; onCancelar: () => void; enviando: boolean; error: unknown; textoEnviar: string; children: ReactNode; peligro?: boolean;
}) {
  return (
    <form className="space-y-4" onSubmit={(e) => { e.preventDefault(); onEnviar(); }}>
      {children}
      {error ? <ErrorFormulario error={error} /> : null}
      <div className="flex justify-end gap-2 pt-2">
        <button type="button" onClick={onCancelar} className="rounded-lg border border-borde px-3.5 py-2 text-sm font-medium hover:bg-fondo">Cancelar</button>
        <button type="submit" disabled={enviando}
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
        <ul className="list-inside list-disc text-xs text-red-800">
          {campos.map((c, i) => <li key={i}><span className="font-mono">{c.campo}</span>: {c.mensaje}</li>)}
        </ul>
      )}
    </div>
  );
}

export function Campo({ etiqueta, ayuda, children, className = "" }: { etiqueta: string; ayuda?: ReactNode; children: ReactNode; className?: string }) {
  return (
    <label className={`block space-y-1.5 ${className}`}>
      <span className="text-sm font-medium">{etiqueta}</span>
      {children}
      {ayuda && <span className="block text-xs text-tenue">{ayuda}</span>}
    </label>
  );
}

export const campo = `${estiloCampo} w-full`;

/** Monto en soles: texto con 2 decimales que espera el contrato ("12.50"). */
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
    <div className="pointer-events-none fixed bottom-4 right-4 z-[60] flex w-80 flex-col gap-2" aria-live="polite">
      {avisos.map((a) => (
        <div key={a.id} className={`pointer-events-auto flex items-start gap-2 rounded-lg border px-4 py-3 text-sm shadow-lg ${a.tono === "exito" ? "border-emerald-200 bg-emerald-50 text-emerald-900" : "border-red-200 bg-red-50 text-red-900"}`}>
          {a.tono === "exito" ? <CheckCircle2 className="mt-0.5 size-4 shrink-0" /> : <XCircle className="mt-0.5 size-4 shrink-0" />}
          <span className="flex-1">{a.texto}</span>
          <button onClick={() => descartar(a.id)} aria-label="Descartar"><X className="size-3.5" /></button>
        </div>
      ))}
    </div>
  );
}
