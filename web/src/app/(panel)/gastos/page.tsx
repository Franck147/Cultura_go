"use client";

import { useState } from "react";
import Link from "next/link";
import { useQuery } from "@tanstack/react-query";
import { BadgePercent, Plus, Receipt, Wallet } from "lucide-react";
import { api, ok } from "@/lib/api/cliente";
import type { components } from "@/lib/api/esquema";
import { usePaginado, useSucursal } from "@/lib/hooks";
import { tienePermiso } from "@/lib/sesion";
import { fechaHora, soles } from "@/lib/formato";
import { PaginaAnimada } from "@/components/animacion";
import { Boton, Encabezado, EsqueletoTabla, Insignia, Kpi, MensajeError, Tarjeta, Vacio, estiloCampo, estiloTabla } from "@/components/ui";
import { AnularMovimiento, NuevoMovimiento } from "../caja/acciones";

type Movimiento = components["schemas"]["MovimientoCaja"];

function hoyISO() {
  const d = new Date();
  return new Date(d.getTime() - d.getTimezoneOffset() * 60_000).toISOString().slice(0, 10);
}

function inicioDeMes() {
  return `${hoyISO().slice(0, 8)}01`;
}

/**
 * Gastos y salidas de caja de la sucursal: egresos manuales, pagos y los
 * descuentos a cliente (enlazados a su ticket). Se registran sobre el turno abierto.
 */
export default function PaginaGastos() {
  const { id, cabecera, sesion } = useSucursal();
  const puede = (p: string) => tienePermiso(sesion, p);
  const [desde, setDesde] = useState(inicioDeMes);
  const [hasta, setHasta] = useState(hoyISO);
  const [nuevo, setNuevo] = useState(false);
  const [anular, setAnular] = useState<Movimiento | null>(null);

  const cajas = useQuery({ queryKey: ["cajas", id], enabled: !!id, queryFn: () => ok(api.GET("/cajas", { params: { header: cabecera } })) });
  const turno = cajas.data?.data.find((c) => c.turno_abierto)?.turno_abierto ?? null;
  const lista = usePaginado(["movimientos", id, "EGRESO", desde, hasta], (cursor) =>
    ok(api.GET("/movimientos-caja", {
      params: { header: cabecera, query: { tipo: "EGRESO", desde: desde || undefined, hasta: hasta || undefined, limit: 50, cursor } },
    })),
  );

  if (!puede("turnos.ver")) {
    return (
      <PaginaAnimada>
        <Encabezado titulo="Gastos y salidas" />
        <Vacio texto="Tu rol no tiene acceso a los movimientos de caja" />
      </PaginaAnimada>
    );
  }

  const vigentes = lista.filas.filter((m) => m.estado === "REGISTRADO");
  const total = vigentes.reduce((s, m) => s + Number(m.monto), 0);
  const descuentos = vigentes.filter((m) => m.venta_id).reduce((s, m) => s + Number(m.monto), 0);
  const puedeAnular = puede("caja.anular_movimiento");

  return (
    <PaginaAnimada>
      <Encabezado
        titulo="Gastos y salidas"
        descripcion="Pagos operativos, retiros y descuentos a clientes enlazados a su ticket"
        acciones={
          puede("caja.egreso") && (
            <Boton onClick={() => setNuevo(true)} disabled={!turno} title={turno ? undefined : "Abre un turno de caja para registrar gastos"}>
              <Plus className="size-4" /> Registrar gasto
            </Boton>
          )
        }
      />

      {!turno && cajas.data && puede("caja.egreso") && (
        <div className="mb-4 flex flex-wrap items-center justify-between gap-3 rounded-xl border border-amber-300 bg-amber-50 px-4 py-3 text-sm text-amber-900 dark:border-amber-800 dark:bg-amber-950/50 dark:text-amber-200">
          <span>Los gastos salen de un turno de caja abierto.</span>
          <Link href="/caja" className="font-semibold underline">Abrir turno en Caja</Link>
        </div>
      )}

      <div className="mb-6 grid gap-4 sm:grid-cols-3">
        <Kpi etiqueta="Total de salidas" icono={<Wallet className="size-4" />} valor={soles(total)} detalle={`${vigentes.length} registros en el período`} />
        <Kpi etiqueta="Descuentos a clientes" icono={<BadgePercent className="size-4" />} valor={soles(descuentos)} detalle="Enlazados a su ticket" />
        <Kpi etiqueta="Otros gastos" icono={<Receipt className="size-4" />} valor={soles(total - descuentos)} detalle="Operativos, retiros y pagos" />
      </div>

      <Tarjeta
        titulo="Registro de salidas"
        acciones={
          <div className="flex flex-wrap items-center gap-2 text-sm">
            <label className="flex items-center gap-1.5 text-tenue">Desde
              <input type="date" value={desde} max={hasta || undefined} onChange={(e) => setDesde(e.target.value)} className={estiloCampo} />
            </label>
            <label className="flex items-center gap-1.5 text-tenue">Hasta
              <input type="date" value={hasta} min={desde || undefined} onChange={(e) => setHasta(e.target.value)} className={estiloCampo} />
            </label>
          </div>
        }
      >
        {lista.isPending ? (
          <EsqueletoTabla />
        ) : lista.error ? (
          <MensajeError error={lista.error} />
        ) : lista.filas.length === 0 ? (
          <Vacio icono={Wallet} texto="Sin salidas en el período" />
        ) : (
          <div className={estiloTabla.contenedor}>
            <table className={estiloTabla.tabla}>
              <thead>
                <tr>
                  <th className={estiloTabla.th}>Fecha</th>
                  <th className={estiloTabla.th}>Concepto</th>
                  <th className={estiloTabla.th}>Detalle</th>
                  <th className={estiloTabla.th}>Método</th>
                  <th className={estiloTabla.th}>Registrado por</th>
                  <th className={`${estiloTabla.th} text-right`}>Monto</th>
                  <th className={estiloTabla.th}>Estado</th>
                  {puedeAnular && <th className={estiloTabla.th}><span className="sr-only">Acciones</span></th>}
                </tr>
              </thead>
              <tbody>
                {lista.filas.map((m) => (
                  <tr key={m.id} className={`${estiloTabla.fila} ${m.estado === "ANULADO" ? "opacity-60" : ""}`}>
                    <td className={estiloTabla.td}>{fechaHora(m.fecha)}</td>
                    <td className={estiloTabla.td}>
                      {m.venta_id ? <Insignia tono="ambar">{m.concepto.nombre}</Insignia> : m.concepto.nombre}
                    </td>
                    <td className={estiloTabla.td}>
                      {m.descripcion ?? "—"}
                      {m.documento_ref && <span className="text-xs text-tenue"> · {m.documento_ref}</span>}
                      {m.venta_numero && <span className="ml-1 font-mono text-xs text-marca">· Ticket {m.venta_numero}</span>}
                    </td>
                    <td className={estiloTabla.td}>{m.metodo_pago.nombre}</td>
                    <td className={estiloTabla.td}>{m.usuario.nombre}</td>
                    <td className={`${estiloTabla.td} text-right font-medium tabular-nums text-red-700 dark:text-red-400`}>− {soles(m.monto)}</td>
                    <td className={estiloTabla.td} title={m.motivo_anulacion ?? undefined}>
                      {m.estado === "ANULADO" ? <Insignia tono="rojo">Anulado</Insignia> : <Insignia tono="verde">Registrado</Insignia>}
                    </td>
                    {puedeAnular && (
                      <td className={estiloTabla.td}>
                        {m.estado === "REGISTRADO" && !m.concepto.nombre.startsWith("Devolución") && (
                          <button className="text-xs font-medium text-red-700 hover:underline dark:text-red-400" onClick={() => setAnular(m)}>Anular</button>
                        )}
                      </td>
                    )}
                  </tr>
                ))}
              </tbody>
            </table>
            {lista.hasNextPage && (
              <div className="flex justify-center p-4">
                <Boton variante="secundario" onClick={() => lista.fetchNextPage()}>Cargar más</Boton>
              </div>
            )}
          </div>
        )}
      </Tarjeta>

      {nuevo && turno && <NuevoMovimiento turno={turno} tipoInicial="EGRESO" onCerrar={() => setNuevo(false)} />}
      {anular && <AnularMovimiento movimiento={anular} onCerrar={() => setAnular(null)} />}
    </PaginaAnimada>
  );
}
