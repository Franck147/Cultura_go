"use client";

import { useState, type ReactNode } from "react";
import { AlertTriangle, ImageOff, Inbox, Loader2 } from "lucide-react";
import { motion } from "motion/react";
import { ErrorApi, urlAsset } from "@/lib/api/cliente";
import { CURVA } from "./animacion";

export function Encabezado({ titulo, descripcion, acciones }: { titulo: string; descripcion?: string; acciones?: ReactNode }) {
  return (
    <div className="mb-6 flex flex-wrap items-end justify-between gap-4">
      <div>
        <h1 className="text-2xl font-semibold tracking-tight text-tinta">{titulo}</h1>
        {descripcion && <p className="mt-1 text-sm text-tenue">{descripcion}</p>}
      </div>
      {acciones && <div className="flex flex-wrap items-center gap-2">{acciones}</div>}
    </div>
  );
}

export function Tarjeta({ titulo, children, className = "", acciones }: { titulo?: string; children: ReactNode; className?: string; acciones?: ReactNode }) {
  return (
    <section className={`min-w-0 rounded-xl border border-borde bg-superficie shadow-sm ${className}`}>
      {titulo && (
        <header className="flex flex-wrap items-center justify-between gap-2 border-b border-borde px-5 py-3">
          <h2 className="text-sm font-semibold text-tinta">{titulo}</h2>
          {acciones}
        </header>
      )}
      <div className="p-5">{children}</div>
    </section>
  );
}

export function Kpi({ etiqueta, valor, detalle, icono }: { etiqueta: string; valor: ReactNode; detalle?: ReactNode; icono?: ReactNode }) {
  return (
    <motion.div
      whileHover={{ y: -1 }}
      transition={{ duration: 0.15, ease: CURVA }}
      className="rounded-xl border border-borde bg-superficie p-5 shadow-sm transition-colors"
    >
      <div className="flex items-center justify-between text-sm text-tenue">
        <span>{etiqueta}</span>
        {icono && <span className="text-marca">{icono}</span>}
      </div>
      <div className="mt-2 text-2xl font-semibold tabular-nums text-tinta">{valor}</div>
      {detalle && <div className="mt-1 text-xs text-tenue">{detalle}</div>}
    </motion.div>
  );
}

const TONOS = {
  verde: "bg-emerald-50 text-emerald-700 ring-emerald-600/20 dark:bg-emerald-950/60 dark:text-emerald-300 dark:ring-emerald-500/30",
  ambar: "bg-amber-50 text-amber-800 ring-amber-600/20 dark:bg-amber-950/60 dark:text-amber-300 dark:ring-amber-500/30",
  rojo: "bg-red-50 text-red-700 ring-red-600/20 dark:bg-red-950/60 dark:text-red-300 dark:ring-red-500/30",
  azul: "bg-sky-50 text-sky-700 ring-sky-600/20 dark:bg-sky-950/60 dark:text-sky-300 dark:ring-sky-500/30",
  gris: "bg-zinc-100 text-zinc-700 ring-zinc-500/20 dark:bg-zinc-800 dark:text-zinc-300 dark:ring-zinc-600/40",
} as const;

export type Tono = keyof typeof TONOS;

export function Insignia({ tono = "gris", children }: { tono?: Tono; children: ReactNode }) {
  return (
    <span className={`inline-flex items-center rounded-md px-2 py-0.5 text-xs font-medium ring-1 ring-inset ${TONOS[tono]}`}>
      {children}
    </span>
  );
}

export function Boton({
  children,
  variante = "primario",
  ...props
}: React.ButtonHTMLAttributes<HTMLButtonElement> & { variante?: "primario" | "secundario" | "fantasma" | "peligro" }) {
  const estilos = {
    primario: "bg-marca text-white hover:bg-marca-oscuro disabled:opacity-60",
    secundario: "border border-borde bg-superficie text-tinta hover:bg-superficie-alt disabled:opacity-60",
    fantasma: "text-tenue hover:bg-superficie-alt hover:text-tinta disabled:opacity-60",
    peligro: "bg-red-600 text-white hover:bg-red-700 disabled:opacity-60",
  }[variante];
  return (
    <button
      {...props}
      className={`inline-flex cursor-pointer items-center justify-center gap-2 rounded-lg px-3.5 py-2 text-sm font-medium transition-colors active:scale-[0.99] focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-marca ${estilos} ${props.className ?? ""}`}
    >
      {children}
    </button>
  );
}

export function Cargando({ texto = "Cargando…" }: { texto?: string }) {
  return (
    <div className="flex items-center gap-2 py-8 text-sm text-tenue" role="status">
      <Loader2 className="size-4 animate-spin" aria-hidden /> {texto}
    </div>
  );
}

export function MensajeError({ error }: { error: unknown }) {
  const e = error instanceof ErrorApi ? error : null;
  return (
    <div role="alert" className="flex gap-3 rounded-lg border border-red-200 bg-red-50 p-4 text-sm text-red-800 dark:border-red-900/60 dark:bg-red-950/40 dark:text-red-200">
      <AlertTriangle className="mt-0.5 size-4 shrink-0" aria-hidden />
      <div>
        <p className="font-medium">{e?.message ?? (error instanceof Error ? error.message : "Ocurrió un error inesperado")}</p>
        {e && e.codigo && <p className="mt-0.5 text-xs opacity-80">Código {e.codigo}{e.status ? ` · HTTP ${e.status}` : ""}</p>}
      </div>
    </div>
  );
}

export function Vacio({ texto }: { texto: string }) {
  return (
    <div className="flex flex-col items-center gap-2 py-10 text-sm text-tenue">
      <Inbox className="size-6" aria-hidden />
      {texto}
    </div>
  );
}

function ImagenCargada({ src, alt, className }: { src: string; alt: string; className: string }) {
  const [rota, setRota] = useState(false);
  if (rota) {
    return (
      <div className={`grid shrink-0 place-items-center rounded-md border border-borde bg-superficie-alt ${className}`}>
        <ImageOff className="size-4 text-tenue" aria-hidden />
      </div>
    );
  }
  // Las imágenes provienen de /uploads o URLs externas dinámicas.
  // eslint-disable-next-line @next/next/no-img-element
  return <img src={src} alt={alt} onError={() => setRota(true)} className={`shrink-0 rounded-md border border-borde object-cover ${className}`} />;
}

export function ImagenSegura({ url, alt = "", className = "size-10" }: { url?: string | null; alt?: string; className?: string }) {
  const src = urlAsset(url);
  if (!src) {
    return (
      <div className={`grid shrink-0 place-items-center rounded-md border border-borde bg-superficie-alt ${className}`}>
        <ImageOff className="size-4 text-tenue" aria-hidden />
      </div>
    );
  }
  return <ImagenCargada key={src} src={src} alt={alt} className={className} />;
}

export function Interruptor({
  activo,
  onCambiar,
  etiqueta,
  descripcion,
  deshabilitado = false,
}: {
  activo: boolean;
  onCambiar: (valor: boolean) => void;
  etiqueta: string;
  descripcion?: string;
  deshabilitado?: boolean;
}) {
  return (
    <label className={`flex items-center justify-between gap-4 py-1 ${deshabilitado ? "opacity-60" : "cursor-pointer"}`}>
      <span className="min-w-0">
        <span className="block text-sm font-medium text-tinta">{etiqueta}</span>
        {descripcion && <span className="block text-xs text-tenue">{descripcion}</span>}
      </span>
      <button
        type="button"
        role="switch"
        aria-checked={activo}
        disabled={deshabilitado}
        onClick={() => onCambiar(!activo)}
        className={`relative inline-flex h-6 w-11 shrink-0 items-center rounded-full transition-colors focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-marca ${
          activo ? "bg-marca" : "bg-borde"
        }`}
      >
        <span
          className={`inline-block size-4 rounded-full bg-white shadow transition-transform ${
            activo ? "translate-x-6" : "translate-x-1"
          }`}
        />
      </button>
    </label>
  );
}

export function PaginacionCargarMas({
  visible,
  cargando = false,
  onClick,
}: {
  visible?: boolean;
  cargando?: boolean;
  onClick: () => void;
}) {
  if (!visible) return null;
  return (
    <div className="flex justify-center p-4">
      <Boton variante="secundario" onClick={onClick} disabled={cargando}>
        {cargando ? "Cargando…" : "Cargar más"}
      </Boton>
    </div>
  );
}

export const estiloTabla = {
  contenedor: "relative -mx-5 -mb-5 overflow-x-auto",
  tabla: "w-full text-left text-sm",
  th: "whitespace-nowrap border-b border-borde bg-superficie-alt px-3.5 py-2.5 text-xs font-medium uppercase tracking-wide text-tenue",
  td: "border-b border-borde px-3.5 py-3 align-middle",
  fila: "transition-colors hover:bg-superficie-alt/70",
};

export const estiloCampo =
  "min-w-0 whitespace-nowrap rounded-lg border border-borde bg-superficie px-3 py-2 text-sm text-tinta placeholder:text-tenue focus:border-marca focus:outline-none focus:ring-2 focus:ring-marca/20";
