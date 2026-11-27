"use client";

import { useState } from "react";
import { motion } from "motion/react";
import { soles } from "@/lib/formato";
import { CURVA } from "./animacion";

export function Columnas({ datos, titulo }: { datos: { etiqueta: string; detalle: string; valor: number }[]; titulo: string }) {
  const [activo, setActivo] = useState<number | null>(null);
  const max = Math.max(...datos.map((d) => d.valor), 1);
  const alto = 140;
  return (
    <figure>
      <div className="relative flex items-end justify-between gap-0.5 border-b border-borde" style={{ height: alto + 24 }} role="img" aria-label={titulo}>
        {datos.map((d, i) => {
          const h = d.valor > 0 ? Math.max(4, (d.valor / max) * alto) : 0;
          const ultimo = i === datos.length - 1;
          return (
            <div key={d.etiqueta} className="relative flex h-full flex-1 flex-col items-center justify-end"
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
        {datos.map((d) => <span key={d.etiqueta} className="flex-1 truncate text-center">{d.etiqueta}</span>)}
      </div>
      <table className="sr-only">
        <caption>{titulo}</caption>
        <tbody>{datos.map((d) => <tr key={d.etiqueta}><th>{d.detalle}</th><td>{soles(d.valor)}</td></tr>)}</tbody>
      </table>
    </figure>
  );
}

export function Barras({ datos }: { datos: { etiqueta: string; valor: number; nota?: string }[] }) {
  const max = Math.max(...datos.map((d) => d.valor), 1);
  return (
    <ul className="space-y-3">
      {datos.map((d, i) => (
        <li key={d.etiqueta} className="text-sm">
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
