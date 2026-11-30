"use client";

import { useEffect, useState, type ReactNode } from "react";
import { AlertTriangle, ArrowDownRight, ArrowUpRight, ImageOff, Inbox, Loader2, RefreshCw } from "lucide-react";
import { motion } from "motion/react";
import { ErrorApi, urlAsset } from "@/lib/api/cliente";
import { CURVA } from "./animacion";
import { Minigrafico } from "./graficos";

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

export type Variacion = { texto: string; tono: "sube" | "baja" | "neutro" };

const TONOS_VARIACION: Record<Variacion["tono"], string> = {
  sube: "bg-emerald-50 text-emerald-700 dark:bg-emerald-950/60 dark:text-emerald-300",
  baja: "bg-red-50 text-red-700 dark:bg-red-950/60 dark:text-red-300",
  neutro: "bg-superficie-alt text-tenue",
};

export function Kpi({
  etiqueta,
  valor,
  detalle,
  icono,
  variacion,
  serie,
}: {
  etiqueta: string;
  valor: ReactNode;
  detalle?: ReactNode;
  icono?: ReactNode;
  /** Comparación con un período anterior, p. ej. «12% sobre ayer». */
  variacion?: Variacion;
  /** Valores recientes (del más antiguo al más nuevo) para el minigráfico. */
  serie?: number[];
}) {
  const Flecha = variacion?.tono === "sube" ? ArrowUpRight : variacion?.tono === "baja" ? ArrowDownRight : null;
  return (
    <motion.div
      whileHover={{ y: -1 }}
      transition={{ duration: 0.15, ease: CURVA }}
      className="h-full rounded-xl border border-borde bg-superficie p-5 shadow-sm transition-colors"
    >
      <div className="flex items-center justify-between text-sm text-tenue">
        <span>{etiqueta}</span>
        {icono && <span className="text-marca">{icono}</span>}
      </div>
      <div className="mt-2 flex items-end justify-between gap-3">
        <div className="text-2xl font-semibold tabular-nums text-tinta">{valor}</div>
        {serie && serie.length > 1 && <Minigrafico valores={serie} etiqueta={`Evolución de ${etiqueta.toLowerCase()}`} />}
      </div>
      {variacion && (
        <span className={`mt-2 inline-flex items-center gap-1 rounded-md px-1.5 py-0.5 text-xs font-medium ${TONOS_VARIACION[variacion.tono]}`}>
          {Flecha && <Flecha className="size-3.5" aria-hidden />}
          {variacion.texto}
        </span>
      )}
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

export function Vacio({
  texto,
  titulo,
  accion,
  icono: Icono = Inbox,
}: {
  texto: string;
  /** Con título, el estado vacío invita a actuar: título + descripción + acción. */
  titulo?: string;
  accion?: ReactNode;
  icono?: React.ComponentType<{ className?: string }>;
}) {
  if (!titulo) {
    return (
      <div className="flex flex-col items-center gap-2 py-10 text-center text-sm text-tenue">
        <Icono className="size-6" aria-hidden />
        {texto}
        {accion && <div className="mt-2 flex flex-wrap justify-center gap-2">{accion}</div>}
      </div>
    );
  }
  return (
    <div className="flex flex-col items-center px-4 py-12 text-center">
      <span className="grid size-12 place-items-center rounded-full bg-marca-suave text-marca">
        <Icono className="size-5" aria-hidden />
      </span>
      <p className="mt-3 text-sm font-semibold text-tinta">{titulo}</p>
      <p className="mt-1 max-w-sm text-sm text-tenue">{texto}</p>
      {accion && <div className="mt-4 flex flex-wrap justify-center gap-2">{accion}</div>}
    </div>
  );
}

function haceCuanto(ms: number) {
  const s = Math.max(0, Math.round(ms / 1000));
  if (s < 30) return "hace un momento";
  const m = Math.floor(s / 60);
  if (m < 1) return "hace menos de 1 min";
  if (m < 60) return `hace ${m} min`;
  return `hace ${Math.round(m / 60)} h`;
}

/** «Actualizado hace 2 min» + botón para refrescar a mano. */
export function IndicadorActualizado({
  actualizadoEn,
  actualizando,
  onActualizar,
}: {
  actualizadoEn: number;
  actualizando: boolean;
  onActualizar: () => void;
}) {
  // Parte de `actualizadoEn` (no de Date.now()) para no leer la hora durante el render;
  // el intervalo la avanza después.
  const [ahora, setAhora] = useState(actualizadoEn);
  useEffect(() => {
    const t = setInterval(() => setAhora(Date.now()), 15_000);
    return () => clearInterval(t);
  }, []);
  const texto = actualizadoEn ? `Actualizado ${haceCuanto(Math.max(ahora, actualizadoEn) - actualizadoEn)}` : "Actualizando…";
  return (
    <button
      type="button"
      onClick={onActualizar}
      disabled={actualizando}
      title="Actualizar ahora"
      className="inline-flex cursor-pointer items-center gap-1.5 rounded-lg px-2 py-1.5 text-xs text-tenue transition-colors hover:bg-superficie-alt hover:text-tinta disabled:cursor-default"
    >
      <RefreshCw className={`size-3.5 ${actualizando ? "motion-safe:animate-spin" : ""}`} aria-hidden />
      <span aria-live="polite">{actualizando ? "Actualizando…" : texto}</span>
    </button>
  );
}

/** Bloque gris que pulsa mientras carga el contenido (respeta «reducir movimiento»). */
export function Esqueleto({ className = "", style }: { className?: string; style?: React.CSSProperties }) {
  return <div aria-hidden style={style} className={`rounded-md bg-superficie-alt motion-safe:animate-pulse ${className}`} />;
}

const ANCHOS = ["w-3/4", "w-1/2", "w-2/3", "w-1/3", "w-5/6"];

export function EsqueletoTabla({ filas = 6, columnas = 4 }: { filas?: number; columnas?: number }) {
  return (
    <div role="status" aria-label="Cargando" className="overflow-hidden rounded-lg border border-borde">
      <div className="flex gap-4 border-b border-borde bg-superficie-alt/60 px-4 py-3">
        {Array.from({ length: columnas }, (_, c) => (
          <Esqueleto key={c} className="h-3 flex-1 bg-borde" />
        ))}
      </div>
      {Array.from({ length: filas }, (_, f) => (
        <div key={f} className="flex items-center gap-4 border-b border-borde px-4 py-3.5 last:border-b-0">
          {Array.from({ length: columnas }, (_, c) => (
            <div key={c} className="flex-1">
              <Esqueleto className={`h-3.5 ${ANCHOS[(f + c) % ANCHOS.length]}`} />
            </div>
          ))}
        </div>
      ))}
      <span className="sr-only">Cargando…</span>
    </div>
  );
}

export function EsqueletoDashboard() {
  return (
    <div role="status" aria-label="Cargando resumen" className="space-y-6">
      <div className="grid gap-4 lg:grid-cols-12">
        <Esqueleto className="h-20 rounded-xl lg:col-span-5" />
        <Esqueleto className="h-20 rounded-xl lg:col-span-7" />
      </div>
      <div className="grid gap-4 sm:grid-cols-2 xl:grid-cols-4">
        {Array.from({ length: 4 }, (_, i) => (
          <div key={i} className="rounded-xl border border-borde bg-superficie p-5 shadow-sm">
            <Esqueleto className="h-3.5 w-1/2" />
            <Esqueleto className="mt-3 h-7 w-2/3" />
            <Esqueleto className="mt-3 h-3 w-1/3" />
          </div>
        ))}
      </div>
      <div className="grid gap-6 xl:grid-cols-3">
        <div className="rounded-xl border border-borde bg-superficie p-5 shadow-sm xl:col-span-2">
          <Esqueleto className="h-3.5 w-1/3" />
          <div className="mt-6 flex h-40 items-end gap-3">
            {[45, 70, 55, 85, 60, 95, 40].map((h, i) => (
              <Esqueleto key={i} className="flex-1 rounded-b-none" style={{ height: `${h}%` }} />
            ))}
          </div>
        </div>
        <div className="space-y-4 rounded-xl border border-borde bg-superficie p-5 shadow-sm">
          <Esqueleto className="h-3.5 w-1/2" />
          {Array.from({ length: 4 }, (_, i) => (
            <Esqueleto key={i} className="h-2.5" />
          ))}
        </div>
      </div>
      <span className="sr-only">Cargando…</span>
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
  const objectClass = /\bobject-(contain|cover|fill|none|scale-down)\b/.test(className) ? "" : "object-cover";
  // Las imágenes provienen de /uploads o URLs externas dinámicas.
  // eslint-disable-next-line @next/next/no-img-element
  return <img src={src} alt={alt} onError={() => setRota(true)} className={`shrink-0 rounded-md border border-borde ${objectClass} ${className}`} />;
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
  "min-w-0 rounded-lg border border-borde bg-superficie px-3 py-2 text-sm text-tinta placeholder:text-tenue focus:border-marca focus:outline-none focus:ring-2 focus:ring-marca/20";
