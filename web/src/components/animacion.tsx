"use client";

import type { ReactNode } from "react";
import { AnimatePresence, motion } from "motion/react";

export const CURVA = [0.22, 1, 0.36, 1] as const;

export function PaginaAnimada({ children, className = "" }: { children: ReactNode; className?: string }) {
  return (
    <motion.div
      initial={{ opacity: 0, y: 8 }}
      animate={{ opacity: 1, y: 0 }}
      transition={{ duration: 0.18, ease: CURVA }}
      className={className}
    >
      {children}
    </motion.div>
  );
}

export function ContenedorLista({ children, className = "" }: { children: ReactNode; className?: string }) {
  return (
    <motion.div
      initial="oculto"
      animate="visible"
      variants={{
        oculto: {},
        visible: { transition: { staggerChildren: 0.03 } },
      }}
      className={className}
    >
      {children}
    </motion.div>
  );
}

export function ItemLista({ children, className = "" }: { children: ReactNode; className?: string }) {
  return (
    <motion.div
      variants={{
        oculto: { opacity: 0, y: 8 },
        visible: { opacity: 1, y: 0, transition: { duration: 0.18, ease: CURVA } },
      }}
      className={className}
    >
      {children}
    </motion.div>
  );
}

export function PestanasAnimadas<T extends string>({
  pestanas,
  activa,
  onCambiar,
  idGrupo,
}: {
  pestanas: readonly { id: T; etiqueta: string }[];
  activa: T;
  onCambiar: (id: T) => void;
  idGrupo: string;
}) {
  return (
    <div className="mb-4 flex gap-1 overflow-x-auto overflow-y-hidden border-b border-borde" role="tablist">
      {pestanas.map((p) => {
        const seleccionada = activa === p.id;
        return (
          <button
            key={p.id}
            type="button"
            role="tab"
            aria-selected={seleccionada}
            onClick={() => onCambiar(p.id)}
            className={`relative whitespace-nowrap px-4 py-2.5 text-sm font-medium transition-colors ${
              seleccionada ? "text-marca" : "text-tenue hover:text-tinta"
            }`}
          >
            {p.etiqueta}
            {seleccionada && (
              <motion.span
                layoutId={`pestana-${idGrupo}`}
                transition={{ duration: 0.2, ease: CURVA }}
                className="absolute inset-x-0 bottom-0 h-0.5 bg-marca"
              />
            )}
          </button>
        );
      })}
    </div>
  );
}

export function PanelLateral({
  abierto,
  onCerrar,
  titulo,
  children,
}: {
  abierto: boolean;
  onCerrar: () => void;
  titulo: string;
  children: ReactNode;
}) {
  return (
    <AnimatePresence>
      {abierto && (
        <div className="fixed inset-0 z-50 flex justify-end print:hidden" role="dialog" aria-modal="true" aria-label={titulo}>
          <motion.div
            initial={{ opacity: 0 }}
            animate={{ opacity: 1 }}
            exit={{ opacity: 0 }}
            transition={{ duration: 0.18 }}
            className="absolute inset-0 bg-black/45 backdrop-blur-[1px]"
            onClick={onCerrar}
          />
          <motion.aside
            initial={{ x: "100%" }}
            animate={{ x: 0 }}
            exit={{ x: "100%" }}
            transition={{ duration: 0.22, ease: CURVA }}
            className="relative h-full w-full max-w-xl overflow-y-auto bg-superficie shadow-2xl"
          >
            {children}
          </motion.aside>
        </div>
      )}
    </AnimatePresence>
  );
}
