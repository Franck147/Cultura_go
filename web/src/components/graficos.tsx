"use client";

import { useState } from "react";
import { motion } from "motion/react";
import { soles } from "@/lib/formato";
import { CURVA } from "./animacion";

export function Columnas({ datos, titulo }: { datos: { etiqueta: string; detalle: string; valor: number }[]; titulo: string }) {
  const [activo, setActivo] = useState<number | null>(null);
  const max = Math.max(...datos.map((d) => d.valor), 1);
  const alto = 140;
  const necesitaScroll = datos.length > 10;
  return (
    <figure className="overflow-x-auto">
      <div style={necesitaScroll ? { minWidth: `${datos.length * 40}px` } : undefined}>
        <div className="relative flex items-end justify-between gap-0.5 border-b border-borde" style={{ height: alto + 24 }} role="img" aria-label={titulo}>
          {datos.map((d, i) => {
            const h = d.valor > 0 ? Math.max(4, (d.valor / max) * alto) : 0;
            const ultimo = i === datos.length - 1;
            return (
              <div key={`${d.etiqueta}-${i}`} className="relative flex h-full flex-1 flex-col items-center justify-end"
                onMouseEnter={() => setActivo(i)} onMouseLeave={() => setActivo(null)}>
                {(ultimo || activo === i) && (
                  <span className={`absolute z-10 whitespace-nowrap rounded px-1.5 py-0.5 text-[11px] tabular-nums ${
                    activo === i && !ultimo ? "bg-barra text-white shadow dark:bg-tinta dark:text-barra" : "text-tinta"
                  }`}
                    style={{ bottom: h + 4 }}>
                    {activo === i ? `${d.detalle}: ${soles(d.valor)}` : soles(d.valor)}
                  </span>
                )}
                <motion.div
                  initial={{ height: 0 }}
                  animate={{ height: h }}
                  transition={{ duration: 0.35, ease: CURVA, delay: Math.min(i * 0.025, 0.25) }}
                  className={`w-full max-w-6 rounded-t transition-opacity ${activo !== null && activo !== i ? "opacity-50" : ""}`}
                  style={{ background: "var(--marca)" }}
                />
              </div>
            );
          })}
        </div>
        <div className="mt-1.5 flex justify-between gap-0.5 text-[11px] text-tenue">
          {datos.map((d, i) => <span key={`${d.etiqueta}-${i}`} className="flex-1 truncate text-center">{d.etiqueta}</span>)}
        </div>
      </div>
      <table className="sr-only">
        <caption>{titulo}</caption>
        <tbody>{datos.map((d, i) => <tr key={`${d.etiqueta}-${i}`}><th>{d.detalle}</th><td>{soles(d.valor)}</td></tr>)}</tbody>
      </table>
    </figure>
  );
}

/** Línea pequeña de tendencia para tarjetas KPI. El último punto se resalta. */
export function Minigrafico({ valores, etiqueta, ancho = 72, alto = 28 }: { valores: number[]; etiqueta: string; ancho?: number; alto?: number }) {
  const max = Math.max(...valores);
  const min = Math.min(...valores);
  const rango = max - min || 1;
  const margen = 3;
  const puntos = valores.map((v, i) => {
    const x = margen + (i / (valores.length - 1)) * (ancho - margen * 2);
    const y = alto - margen - ((v - min) / rango) * (alto - margen * 2);
    return [x, y] as const;
  });
  const d = puntos.map(([x, y], i) => `${i === 0 ? "M" : "L"}${x.toFixed(1)},${y.toFixed(1)}`).join(" ");
  const [ux, uy] = puntos[puntos.length - 1];
  return (
    <svg width={ancho} height={alto} viewBox={`0 0 ${ancho} ${alto}`} role="img" aria-label={etiqueta} className="shrink-0 overflow-visible">
      <motion.path
        d={d}
        fill="none"
        stroke="var(--marca)"
        strokeWidth={2}
        strokeLinecap="round"
        strokeLinejoin="round"
        initial={{ pathLength: 0 }}
        animate={{ pathLength: 1 }}
        transition={{ duration: 0.6, ease: CURVA }}
      />
      <motion.circle
        cx={ux}
        cy={uy}
        r={3}
        fill="var(--marca)"
        stroke="var(--superficie)"
        strokeWidth={1.5}
        initial={{ scale: 0 }}
        animate={{ scale: 1 }}
        transition={{ delay: 0.5, duration: 0.2, ease: CURVA }}
      />
    </svg>
  );
}

export function Barras({ datos }: { datos: { etiqueta: string; valor: number; nota?: string }[] }) {
  const max = Math.max(...datos.map((d) => d.valor), 1);
  return (
    <ul className="space-y-3">
      {datos.map((d, i) => (
        <li key={`${d.etiqueta}-${i}`} className="text-sm">
          <div className="mb-1 flex justify-between gap-2">
            <span className="truncate">{d.etiqueta}{d.nota && <span className="text-xs text-tenue"> · {d.nota}</span>}</span>
            <span className="shrink-0 tabular-nums font-medium">{soles(d.valor)}</span>
          </div>
          <div className="h-2 w-full overflow-hidden rounded-full bg-superficie-alt">
            <motion.div
              initial={{ width: 0 }}
              animate={{ width: `${(d.valor / max) * 100}%` }}
              transition={{ duration: 0.35, ease: CURVA, delay: Math.min(i * 0.03, 0.25) }}
              className="h-2 rounded-full"
              style={{ background: "var(--marca)" }}
            />
          </div>
        </li>
      ))}
    </ul>
  );
}
