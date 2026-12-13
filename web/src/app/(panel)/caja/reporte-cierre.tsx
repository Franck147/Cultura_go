"use client";

import { useRef, useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { FileDown, Printer } from "lucide-react";
import { descargarCierre } from "@/lib/pdf-cierre-caja";
import { avisar } from "@/lib/avisos";
import { api, ok } from "@/lib/api/cliente";
import type { components } from "@/lib/api/esquema";
import { useSucursal } from "@/lib/hooks";
import { fechaHora, soles } from "@/lib/formato";
import { Modal } from "@/components/formulario";
import { Boton, Cargando, MensajeError } from "@/components/ui";

type Turno = components["schemas"]["Turno"];

type Movimiento = components["schemas"]["MovimientoCaja"];

function escaparHtml(s: string) {
  return s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;").replace(/'/g, "&#39;");
}

/**
 * Reporte de cierre de un turno: por método de pago el fondo inicial, cobros,
 * ingresos, egresos, esperado, contado y diferencia; y el detalle de salidas
 * (gastos y descuentos a clientes enlazados a su ticket). Imprimible.
 */
export function ReporteCierre({ turno, onCerrar }: { turno: Turno; onCerrar: () => void }) {
  const { id: sucursalId, cabecera, sesion } = useSucursal();
  const hoja = useRef<HTMLDivElement>(null);
  const [bajando, setBajando] = useState(false);
  async function bajarPdf() {
    setBajando(true);
    try {
      await descargarCierre(turno.id, cabecera, sesion?.perfil.empresa.nombre_comercial ?? "Cultura Fit",
        sesion?.perfil.sucursales.find((s) => s.id === sucursalId)?.nombre ?? "");
    } catch {
      avisar("No se pudo generar el PDF del cierre", "error");
    } finally {
      setBajando(false);
    }
  }
  const detalle = useQuery({
    queryKey: ["turnos", turno.id, "detalle", sucursalId],
    queryFn: () => ok(api.GET("/turnos/{id}", { params: { path: { id: turno.id }, header: cabecera } })),
  });
  const resumen = useQuery({
    queryKey: ["turnos", turno.id, "resumen", sucursalId],
    queryFn: () => ok(api.GET("/turnos/{id}/resumen", { params: { path: { id: turno.id }, header: cabecera } })),
  });
  const movimientos = useQuery({
    queryKey: ["movimientos", "turno", turno.id, sucursalId],
    queryFn: async ({ signal }) => {
      const todos: Movimiento[] = [];
      let cursor: string | undefined;
      for (let i = 0; i < 25; i++) {
        if (signal.aborted) break;
        const pag = await ok(api.GET("/movimientos-caja", {
          params: { header: cabecera, query: { turno_id: turno.id, limit: 200, cursor } },
          signal,
        }));
        todos.push(...pag.data);
        cursor = pag.next_cursor ?? undefined;
        if (!cursor) break;
      }
      return todos;
    },
  });

  const t = detalle.data ?? turno;
  const arqueo = new Map((t.arqueos ?? []).map((a) => [a.metodo_pago_id, a]));
  const resumenMetodos = resumen.data?.metodos ?? [];
  const idsResumen = new Set(resumenMetodos.map((m) => m.metodo_pago_id));
  const filasArqueo = [
    ...resumenMetodos,
    ...(t.arqueos ?? [])
      .filter((a) => !idsResumen.has(a.metodo_pago_id))
      .map((a) => ({
        metodo_pago_id: a.metodo_pago_id,
        metodo: a.metodo,
        tipo: "OTRO",
        monto_inicial: "0.00",
        cobros: "0.00",
        ingresos: "0.00",
        egresos: "0.00",
        esperado: a.monto_esperado,
      })),
  ];
  const vigentes = (movimientos.data ?? []).filter((m) => m.estado === "REGISTRADO");
  const egresos = vigentes.filter((m) => m.tipo === "EGRESO");
  const ingresos = vigentes.filter((m) => m.tipo === "INGRESO");
  const descuentos = egresos.filter((m) => m.venta_id).reduce((s, m) => s + Number(m.monto), 0);
  const suma = (k: "monto_inicial" | "cobros" | "ingresos" | "egresos" | "esperado") =>
    filasArqueo.reduce((s, m) => s + Number(m[k]), 0);
  const totalEsperado = filasArqueo.reduce((s, m) => s + Number(arqueo.get(m.metodo_pago_id)?.monto_esperado ?? m.esperado), 0);
  const totalContado = filasArqueo.reduce((s, m) => s + Number(arqueo.get(m.metodo_pago_id)?.monto_declarado ?? 0), 0);
  const totalDiferencia = Math.round((totalContado - totalEsperado) * 100) / 100;
  const cargando = detalle.isPending || resumen.isPending || movimientos.isPending;
  const error = detalle.error ?? resumen.error ?? movimientos.error;

  function imprimir() {
    const w = window.open("", "_blank", "width=820,height=900");
    if (!w || !hoja.current) return;
    w.document.write(`<!doctype html><html lang="es"><head><meta charset="utf-8"><title>Cierre ${escaparHtml(t.caja.nombre)}</title>
      <style>
        body{font:12px/1.45 system-ui,-apple-system,"Segoe UI",sans-serif;color:#111;margin:24px}
        h1{font-size:16px;margin:0 0 2px} h2{font-size:12px;margin:18px 0 6px;text-transform:uppercase;letter-spacing:.06em;color:#555}
        table{width:100%;border-collapse:collapse} th,td{padding:5px 6px;border-bottom:1px solid #ddd;text-align:left}
        th{font-size:11px;color:#555} .num{text-align:right;font-variant-numeric:tabular-nums}
        tfoot td{font-weight:600;border-top:2px solid #111} .meta{display:grid;grid-template-columns:repeat(2,1fr);gap:4px 24px;margin-top:8px}
        .neg{color:#b91c1c} .pos{color:#b45309} .firma{margin-top:48px;display:flex;gap:48px} .firma div{flex:1;border-top:1px solid #111;padding-top:4px;text-align:center}
      </style></head><body>${hoja.current.innerHTML}
      <div class="firma"><div>Cajero</div><div>Supervisor</div></div></body></html>`);
    w.document.close();
    w.focus();
    w.print();
  }

  const dif = (v?: string) => {
    if (v == null) return <span>—</span>;
    const n = Number(v);
    return <span className={n < 0 ? "neg text-red-700 dark:text-red-400" : n > 0 ? "pos text-amber-700 dark:text-amber-400" : ""}>{n > 0 ? "+" : ""}{soles(v)}</span>;
  };

  return (
    <Modal titulo={`Reporte de cierre · ${turno.caja.nombre}`} onCerrar={onCerrar} ancho="max-w-3xl">
      {cargando ? (
        <Cargando />
      ) : error ? (
        <MensajeError error={error} />
      ) : (
        <div className="space-y-4">
          <div ref={hoja} className="space-y-4 text-sm">
            <div>
              <h1 className="text-base font-semibold text-tinta">
                Cierre de turno · {t.caja.nombre} · {sesion?.perfil.empresa.nombre_comercial ?? ""}
              </h1>
              <div className="meta mt-2 grid grid-cols-2 gap-x-6 gap-y-1 text-xs text-tenue">
                <span>Cajero: <b className="text-tinta">{t.abierto_por.nombre}</b></span>
                <span>Estado: <b className="text-tinta">{t.estado === "CERRADO" ? `Cerrado${t.tipo_cierre === "CIEGO" ? " (ciego)" : ""}` : "Abierto"}</b></span>
                <span>Apertura: <b className="text-tinta">{fechaHora(t.abierto_en)}</b></span>
                <span>Cierre: <b className="text-tinta">{t.cerrado_en ? fechaHora(t.cerrado_en) : "—"}{t.cerrado_por ? ` · ${t.cerrado_por.nombre}` : ""}</b></span>
              </div>
            </div>

            <div>
              <h2 className="mb-1.5 text-xs font-semibold uppercase tracking-wider text-tenue">Arqueo por método de pago</h2>
              <div className="overflow-x-auto rounded-lg border border-borde">
                <table className="w-full text-left text-sm">
                  <thead className="bg-superficie-alt/60 text-xs text-tenue">
                    <tr>
                      <th className="px-3 py-2">Método</th>
                      <th className="num px-3 py-2 text-right">Inicial</th>
                      <th className="num px-3 py-2 text-right">Cobros</th>
                      <th className="num px-3 py-2 text-right">Ingresos</th>
                      <th className="num px-3 py-2 text-right">Egresos</th>
                      <th className="num px-3 py-2 text-right">Esperado</th>
                      <th className="num px-3 py-2 text-right">Contado</th>
                      <th className="num px-3 py-2 text-right">Diferencia</th>
                    </tr>
                  </thead>
                  <tbody className="tabular-nums">
                    {filasArqueo.map((m) => {
                      const a = arqueo.get(m.metodo_pago_id);
                      return (
                        <tr key={m.metodo_pago_id} className="border-t border-borde">
                          <td className="px-3 py-2">{m.metodo}</td>
                          <td className="num px-3 py-2 text-right">{soles(m.monto_inicial)}</td>
                          <td className="num px-3 py-2 text-right">{soles(m.cobros)}</td>
                          <td className="num px-3 py-2 text-right">{soles(m.ingresos)}</td>
                          <td className="num px-3 py-2 text-right">{soles(m.egresos)}</td>
                          <td className="num px-3 py-2 text-right font-medium">{soles(a?.monto_esperado ?? m.esperado)}</td>
                          <td className="num px-3 py-2 text-right">{a ? soles(a.monto_declarado) : "—"}</td>
                          <td className="num px-3 py-2 text-right">{dif(a?.diferencia)}</td>
                        </tr>
                      );
                    })}
                  </tbody>
                  <tfoot className="border-t-2 border-tinta/60 font-semibold tabular-nums">
                    <tr>
                      <td className="px-3 py-2">Total</td>
                      <td className="num px-3 py-2 text-right">{soles(suma("monto_inicial"))}</td>
                      <td className="num px-3 py-2 text-right">{soles(suma("cobros"))}</td>
                      <td className="num px-3 py-2 text-right">{soles(suma("ingresos"))}</td>
                      <td className="num px-3 py-2 text-right">{soles(suma("egresos"))}</td>
                      <td className="num px-3 py-2 text-right">{soles(totalEsperado)}</td>
                      <td className="num px-3 py-2 text-right">{t.estado === "CERRADO" ? soles(totalContado) : "—"}</td>
                      <td className="num px-3 py-2 text-right">{t.estado === "CERRADO" ? dif(totalDiferencia.toFixed(2)) : "—"}</td>
                    </tr>
                  </tfoot>
                </table>
              </div>
              <p className="mt-1.5 text-xs text-tenue">
                Cobros registrados en el turno: <b className="text-tinta">{soles(suma("cobros"))}</b> · Descuentos a clientes: <b className="text-tinta">{soles(descuentos)}</b>
                {t.estado === "CERRADO" && t.diferencia != null && (
                  <> · Diferencia en efectivo: <b className="text-tinta">{dif(t.diferencia)}</b></>
                )}
              </p>
            </div>

            {(egresos.length > 0 || ingresos.length > 0) && (
              <div>
                <h2 className="mb-1.5 text-xs font-semibold uppercase tracking-wider text-tenue">Movimientos manuales</h2>
                <div className="overflow-x-auto rounded-lg border border-borde">
                  <table className="w-full text-left text-sm">
                    <thead className="bg-superficie-alt/60 text-xs text-tenue">
                      <tr>
                        <th className="px-3 py-2">Hora</th>
                        <th className="px-3 py-2">Concepto</th>
                        <th className="px-3 py-2">Detalle</th>
                        <th className="px-3 py-2">Método</th>
                        <th className="num px-3 py-2 text-right">Monto</th>
                      </tr>
                    </thead>
                    <tbody>
                      {[...ingresos, ...egresos].map((m) => (
                        <tr key={m.id} className="border-t border-borde">
                          <td className="px-3 py-2">{fechaHora(m.fecha)}</td>
                          <td className="px-3 py-2">{m.concepto.nombre}</td>
                          <td className="px-3 py-2">{m.descripcion ?? "—"}{m.venta_numero && ` · Ticket ${m.venta_numero}`}</td>
                          <td className="px-3 py-2">{m.metodo_pago.nombre}</td>
                          <td className={`num px-3 py-2 text-right tabular-nums ${m.tipo === "EGRESO" ? "text-red-700 dark:text-red-400" : "text-emerald-700 dark:text-emerald-400"}`}>
                            {m.tipo === "EGRESO" ? "− " : "+ "}{soles(m.monto)}
                          </td>
                        </tr>
                      ))}
                    </tbody>
                  </table>
                </div>
              </div>
            )}
          </div>
          <div className="flex justify-end gap-2">
            <Boton variante="secundario" onClick={onCerrar}>Cerrar</Boton>
            <Boton variante="secundario" onClick={() => void bajarPdf()} disabled={bajando || !turno.cerrado_en}><FileDown className="size-4" /> {bajando ? "Generando…" : "Descargar PDF"}</Boton>
            <Boton onClick={imprimir}><Printer className="size-4" /> Imprimir reporte</Boton>
          </div>
        </div>
      )}
    </Modal>
  );
}
