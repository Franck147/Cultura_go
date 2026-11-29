"use client";

import Link from "next/link";
import { MENU_SECCIONES, esRutaActiva, type ItemMenu, type Puede } from "@/lib/navegacion";

type Props = {
  ruta: string;
  puede: Puede;
  onNavegar?: () => void;
};

/** Secciones del menú siempre visibles; el módulo activo va resaltado con el color de marca. */
export function MenuLateral({ ruta, puede, onNavegar }: Props) {
  const secciones = MENU_SECCIONES.map((s) => ({ ...s, items: s.items.filter((i) => i.visible(puede)) })).filter((s) => s.items.length > 0);

  const enlace = (m: ItemMenu) => {
    const activo = esRutaActiva(ruta, m.href);
    return (
      <li key={m.href}>
        <Link
          href={m.href}
          onClick={onNavegar}
          aria-current={activo ? "page" : undefined}
          className={`flex items-center gap-3 rounded-lg px-3 py-2 text-sm transition-colors ${
            activo
              ? "bg-marca font-semibold text-white shadow-sm shadow-marca/30"
              : "text-tinta/75 hover:bg-superficie-alt hover:text-tinta"
          }`}
        >
          <m.icono className={`size-4 shrink-0 ${activo ? "" : "text-tenue"}`} aria-hidden />
          <span className="truncate">{m.etiqueta}</span>
        </Link>
      </li>
    );
  };

  return (
    <div className="space-y-4">
      {secciones.map((s) => (
        <section key={s.id} aria-labelledby={`menu-${s.id}`}>
          <p id={`menu-${s.id}`} className="mb-1 px-3 text-[11px] font-semibold uppercase tracking-wider text-tenue/80">
            {s.etiqueta}
          </p>
          <ul className="space-y-0.5">{s.items.map(enlace)}</ul>
        </section>
      ))}
    </div>
  );
}
