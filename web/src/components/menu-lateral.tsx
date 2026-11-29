"use client";

import { useEffect, useId } from "react";
import Link from "next/link";
import { ChevronDown } from "lucide-react";
import { AnimatePresence, motion } from "motion/react";
import { CURVA } from "@/components/animacion";
import {
  MENU_FIJO,
  MENU_GRUPOS,
  abrirGrupo,
  esRutaActiva,
  fijarGrupo,
  grupoAbierto,
  grupoDeRuta,
  useGruposAbiertos,
  type ItemMenu,
  type Puede,
} from "@/lib/navegacion";

type Props = {
  ruta: string;
  puede: Puede;
  /** En el drawer móvil solo se mantiene un grupo abierto a la vez. */
  unico?: boolean;
  onNavegar?: () => void;
};

export function MenuLateral({ ruta, puede, unico = false, onNavegar }: Props) {
  const prefijo = useId();
  const abiertos = useGruposAbiertos();
  const grupoActivo = grupoDeRuta(ruta);

  useEffect(() => {
    if (grupoActivo) abrirGrupo(grupoActivo);
  }, [grupoActivo]);

  const grupos = MENU_GRUPOS.map((g) => ({ ...g, items: g.items.filter((i) => i.visible(puede)) })).filter(
    (g) => g.items.length > 0,
  );
  // Un grupo con un solo módulo visible no necesita acordeón: se muestra como acceso directo.
  const fijos = [...MENU_FIJO.filter((i) => i.visible(puede)), ...grupos.filter((g) => g.items.length === 1).flatMap((g) => g.items)];
  const acordeon = grupos.filter((g) => g.items.length > 1);

  const enlace = (m: ItemMenu) => {
    const activo = esRutaActiva(ruta, m.href);
    return (
      <li key={m.href}>
        <Link
          href={m.href}
          onClick={onNavegar}
          aria-current={activo ? "page" : undefined}
          className={`flex items-center gap-3 rounded-lg px-3 py-2 text-sm transition-colors ${
            activo ? "bg-white/12 font-medium text-white" : "text-white/70 hover:bg-white/6 hover:text-white"
          }`}
        >
          <m.icono className="size-4 shrink-0" aria-hidden />
          <span className="truncate">{m.etiqueta}</span>
        </Link>
      </li>
    );
  };

  return (
    <div className="space-y-1">
      {fijos.length > 0 && <ul className="space-y-1">{fijos.map(enlace)}</ul>}

      {acordeon.map((g, i) => {
        const abierto = grupoAbierto(abiertos, g);
        const idLista = `${prefijo}-grupo-${g.id}`;
        const contieneActivo = g.id === grupoActivo;
        return (
          <section key={g.id} className={i === 0 && fijos.length > 0 ? "mt-4 border-t border-white/10 pt-3" : "pt-1"}>
            <button
              type="button"
              onClick={() => fijarGrupo(g.id, !abierto, unico)}
              aria-expanded={abierto}
              aria-controls={idLista}
              className="flex w-full cursor-pointer items-center gap-2 rounded-lg px-3 py-1.5 text-[11px] font-semibold uppercase tracking-wider text-white/60 transition-colors hover:bg-white/6 hover:text-white/80 focus-visible:outline-2 focus-visible:outline-offset-[-2px] focus-visible:outline-emerald-400"
            >
              <span className="min-w-0 flex-1 truncate text-left">{g.etiqueta}</span>
              {!abierto && contieneActivo && (
                <span className="size-1.5 shrink-0 rounded-full bg-emerald-400" title="Contiene la página actual" />
              )}
              <ChevronDown
                className={`size-3.5 shrink-0 transition-transform duration-200 ${abierto ? "" : "-rotate-90"}`}
                aria-hidden
              />
            </button>
            <AnimatePresence initial={false}>
              {abierto && (
                <motion.ul
                  id={idLista}
                  key="lista"
                  initial={{ height: 0, opacity: 0 }}
                  animate={{ height: "auto", opacity: 1 }}
                  exit={{ height: 0, opacity: 0 }}
                  transition={{ duration: 0.2, ease: CURVA }}
                  className="space-y-1 overflow-hidden pt-0.5"
                >
                  {g.items.map(enlace)}
                </motion.ul>
              )}
            </AnimatePresence>
          </section>
        );
      })}
    </div>
  );
}
