import type { ReactNode } from "react";
import { AlertTriangle, Inbox, Loader2 } from "lucide-react";
import { ErrorApi } from "@/lib/api/cliente";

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
        <header className="flex items-center justify-between border-b border-borde px-5 py-3">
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
    <div className="rounded-xl border border-borde bg-superficie p-5 shadow-sm">
      <div className="flex items-center justify-between text-sm text-tenue">
        <span>{etiqueta}</span>
        {icono && <span className="text-marca">{icono}</span>}
      </div>
      <div className="mt-2 text-2xl font-semibold tabular-nums text-tinta">{valor}</div>
      {detalle && <div className="mt-1 text-xs text-tenue">{detalle}</div>}
    </div>
  );
}

const TONOS = {
  verde: "bg-emerald-50 text-emerald-700 ring-emerald-600/20",
  ambar: "bg-amber-50 text-amber-800 ring-amber-600/20",
  rojo: "bg-red-50 text-red-700 ring-red-600/20",
  azul: "bg-sky-50 text-sky-700 ring-sky-600/20",
  gris: "bg-zinc-100 text-zinc-700 ring-zinc-500/20",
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
}: React.ButtonHTMLAttributes<HTMLButtonElement> & { variante?: "primario" | "secundario" | "fantasma" }) {
  const estilos = {
    primario: "bg-marca text-white hover:bg-marca-oscuro disabled:opacity-60",
    secundario: "border border-borde bg-superficie text-tinta hover:bg-fondo disabled:opacity-60",
    fantasma: "text-tenue hover:bg-fondo hover:text-tinta",
  }[variante];
  return (
    <button
      {...props}
      className={`inline-flex items-center justify-center gap-2 rounded-lg px-3.5 py-2 text-sm font-medium transition-colors focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-marca ${estilos} ${props.className ?? ""}`}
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
    <div role="alert" className="flex gap-3 rounded-lg border border-red-200 bg-red-50 p-4 text-sm text-red-800">
      <AlertTriangle className="mt-0.5 size-4 shrink-0" aria-hidden />
      <div>
        <p className="font-medium">{e?.message ?? "Ocurrió un error inesperado"}</p>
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

export const estiloTabla = {
  contenedor: "relative -mx-5 -mb-5 overflow-x-auto",
  tabla: "w-full min-w-[640px] text-left text-sm",
  th: "border-b border-borde bg-fondo px-5 py-2.5 text-xs font-medium uppercase tracking-wide text-tenue",
  td: "whitespace-nowrap border-b border-borde px-5 py-3 align-middle",
  fila: "hover:bg-fondo/70",
};

export const estiloCampo =
  "rounded-lg border border-borde bg-superficie px-3 py-2 text-sm text-tinta placeholder:text-tenue focus:border-marca focus:outline-none focus:ring-2 focus:ring-marca/20";
