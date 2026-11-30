"use client";

import { useState } from "react";
import { useQuery, useQueryClient } from "@tanstack/react-query";
import { DollarSign, Eye, Plus, Search } from "lucide-react";
import { api, ok } from "@/lib/api/cliente";
import type { components } from "@/lib/api/esquema";
import { useAccion } from "@/lib/acciones";
import { usePaginado, useSucursal } from "@/lib/hooks";
import { tienePermiso } from "@/lib/sesion";
import { fecha, fechaHora, hoyLima, soles } from "@/lib/formato";
import { Campo, FormularioAccion, Modal, aDinero, campo } from "@/components/formulario";
import { Boton, Cargando, EsqueletoTabla, Encabezado, Insignia, Kpi, MensajeError, PaginacionCargarMas, Tarjeta, Vacio, estiloCampo, estiloTabla } from "@/components/ui";
import { PaginaAnimada } from "@/components/animacion";

type CuentaPorPagar = components["schemas"]["CuentaPorPagar"];
type EstadoCXP = components["schemas"]["EstadoCuentaPorPagar"];

function tonoEstado(e: EstadoCXP): "verde" | "ambar" | "rojo" | "gris" {
  switch (e) {
    case "PAGADA":
      return "verde";
    case "PARCIAL":
      return "ambar";
    case "PENDIENTE":
      return "rojo";
    default:
      return "gris";
  }
}

function NuevaCxpModal({ onCerrar }: { onCerrar: () => void }) {
  const { cabecera, sesion } = useSucursal();
  const puedeProv = tienePermiso(sesion, "proveedores.gestionar");
  const provs = useQuery({ queryKey: ["proveedores-act"], enabled: puedeProv, queryFn: () => ok(api.GET("/proveedores", { params: { query: { activo: true, limit: 200 } } })) });
  const [proveedorId, setProveedorId] = useState("");
  const [doc, setDoc] = useState("");
  const [concepto, setConcepto] = useState("");
  const [emision, setEmision] = useState(hoyLima());
  const [vence, setVence] = useState("");
  const [monto, setMonto] = useState("");
  const [obs, setObs] = useState("");

  const provFinal = proveedorId || provs.data?.data[0]?.id || "";
  const crear = useAccion(
    () =>
      ok(
        api.POST("/cuentas-por-pagar", {
          params: { header: cabecera },
          body: {
            proveedor_id: provFinal,
            documento_referencia: doc.trim() || undefined,
            concepto: concepto.trim(),
            fecha_emision: emision,
            fecha_vencimiento: vence || undefined,
            monto_total: aDinero(monto),
            observaciones: obs.trim() || undefined,
          },
        }),
      ),
    { invalidar: ["cxp"], exito: "Cuenta por pagar registrada", alTerminar: onCerrar },
  );

  return (
    <Modal titulo="Nueva cuenta por pagar" descripcion="Registra una obligación pendiente con un proveedor" onCerrar={onCerrar}>
      <FormularioAccion onEnviar={() => crear.mutate(undefined)} onCancelar={onCerrar} enviando={crear.isPending} error={crear.error} textoEnviar="Registrar">
        <Campo etiqueta="Proveedor">
          <select required value={provFinal} onChange={(e) => setProveedorId(e.target.value)} className={campo}>
            {(provs.data?.data ?? []).map((p) => <option key={p.id} value={p.id}>{p.razon_social}</option>)}
          </select>
        </Campo>
        <div className="grid gap-4 sm:grid-cols-2">
          <Campo etiqueta="Concepto"><input required minLength={2} value={concepto} onChange={(e) => setConcepto(e.target.value)} placeholder="Factura proteína lote mayo" className={campo} /></Campo>
          <Campo etiqueta="Documento ref."><input maxLength={40} value={doc} onChange={(e) => setDoc(e.target.value)} placeholder="F001-00412" className={campo} /></Campo>
          <Campo etiqueta="Fecha emisión"><input type="date" value={emision} onChange={(e) => setEmision(e.target.value)} className={campo} /></Campo>
          <Campo etiqueta="Vencimiento"><input type="date" value={vence} onChange={(e) => setVence(e.target.value)} className={campo} /></Campo>
          <Campo etiqueta="Monto total (S/)"><input required inputMode="decimal" value={monto} onChange={(e) => setMonto(e.target.value)} placeholder="0.00" className={campo} /></Campo>
          <Campo etiqueta="Observaciones"><input value={obs} onChange={(e) => setObs(e.target.value)} className={campo} /></Campo>
        </div>
      </FormularioAccion>
    </Modal>
  );
}

function DetalleCxpModal({ id, onCerrar }: { id: string; onCerrar: () => void }) {
  const { id: sucId, cabecera, sesion } = useSucursal();
  const qc = useQueryClient();
  const puedeGestionar = tienePermiso(sesion, "cxp.gestionar");
  const det = useQuery({ queryKey: ["cxp-det", id], queryFn: () => ok(api.GET("/cuentas-por-pagar/{id}", { params: { path: { id }, header: cabecera } })) });
  const metodos = useQuery({ queryKey: ["metodos-sucursal", sucId], enabled: puedeGestionar && !!sucId, queryFn: () => ok(api.GET("/sucursales/{id}/metodos-pago", { params: { path: { id: sucId } } })) });

  const [pagarAbierto, setPagarAbierto] = useState(false);
  const [metodoId, setMetodoId] = useState("");
  const [monto, setMonto] = useState("");
  const [referencia, setReferencia] = useState("");
  const [egresoCaja, setEgresoCaja] = useState(false);

  const c: CuentaPorPagar | undefined = det.data;
  const metodoFinal = metodoId || metodos.data?.data.find((m) => m.habilitado)?.id || "";

  const pagar = useAccion(
    () =>
      ok(
        api.POST("/cuentas-por-pagar/{id}/pagos", {
          params: { path: { id }, header: cabecera },
          body: {
            metodo_pago_id: metodoFinal,
            monto: aDinero(monto || c?.saldo_pendiente || "0"),
            referencia: referencia.trim() || undefined,
            registrar_egreso_caja: egresoCaja,
          },
        }),
      ),
    {
      invalidar: ["cxp", "cajas", "dashboard", "compras"],
      exito: "Abono registrado",
      alTerminar: () => {
        void qc.invalidateQueries({ queryKey: ["cxp-det", id] });
        setPagarAbierto(false);
      },
    },
  );

  return (
    <Modal titulo={c ? `CxP · ${c.proveedor.nombre}` : "Cuenta por pagar"} onCerrar={onCerrar} ancho="max-w-2xl">
      {det.isPending ? <Cargando /> : det.error || !c ? <MensajeError error={det.error} /> : (
        <div className="space-y-4">
          <div className="flex flex-wrap items-center justify-between gap-2 rounded-xl border border-borde bg-fondo p-4 text-sm">
            <div>
              <p className="font-semibold text-tinta">{c.concepto}</p>
              <p className="text-xs text-tenue">{c.documento_referencia || "Sin documento"} · Emisión {fecha(c.fecha_emision)}{c.fecha_vencimiento ? ` · Vence ${fecha(c.fecha_vencimiento)}` : ""}</p>
            </div>
            <Insignia tono={tonoEstado(c.estado)}>{c.estado}</Insignia>
          </div>

          <div className="grid grid-cols-3 gap-3 text-sm tabular-nums">
            <div className="rounded-lg border border-borde p-3"><p className="text-xs text-tenue">Total</p><p className="font-semibold">{soles(c.monto_total)}</p></div>
            <div className="rounded-lg border border-borde p-3"><p className="text-xs text-tenue">Pagado</p><p className="font-semibold text-emerald-700 dark:text-emerald-400">{soles(c.monto_pagado)}</p></div>
            <div className="rounded-lg border border-borde p-3"><p className="text-xs text-tenue">Saldo pendiente</p><p className="font-semibold text-amber-700 dark:text-amber-400">{soles(c.saldo_pendiente)}</p></div>
          </div>

          {puedeGestionar && (c.estado === "PENDIENTE" || c.estado === "PARCIAL") && (
            <div className="flex justify-end">
              <Boton onClick={() => { setMonto(c.saldo_pendiente); setPagarAbierto((v) => !v); }}>
                <DollarSign className="size-4" /> Registrar pago
              </Boton>
            </div>
          )}

          {pagarAbierto && (
            <form onSubmit={(e) => { e.preventDefault(); pagar.mutate(undefined); }} className="space-y-3 rounded-xl border border-marca/40 bg-marca-suave/40 p-4">
              {pagar.error !== null && <MensajeError error={pagar.error} />}
              <div className="grid gap-3 sm:grid-cols-3">
                <Campo etiqueta="Método de pago">
                  <select value={metodoFinal} onChange={(e) => setMetodoId(e.target.value)} className={campo}>
                    {(metodos.data?.data ?? []).filter((m) => m.habilitado).map((m) => <option key={m.id} value={m.id}>{m.nombre}</option>)}
                  </select>
                </Campo>
                <Campo etiqueta="Monto (S/)"><input required inputMode="decimal" value={monto} onChange={(e) => setMonto(e.target.value)} className={campo} /></Campo>
                <Campo etiqueta="Referencia"><input value={referencia} onChange={(e) => setReferencia(e.target.value)} className={campo} /></Campo>
              </div>
              <label className="flex items-center gap-2 text-sm text-tinta">
                <input type="checkbox" checked={egresoCaja} onChange={(e) => setEgresoCaja(e.target.checked)} className="size-4 accent-marca" />
                Registrar salida automática como egreso en el turno de caja abierto
              </label>
              <div className="flex justify-end gap-2">
                <Boton type="button" variante="secundario" onClick={() => setPagarAbierto(false)}>Cancelar</Boton>
                <Boton type="submit" disabled={pagar.isPending}>Confirmar pago</Boton>
              </div>
            </form>
          )}

          <div>
            <h3 className="mb-2 text-xs font-semibold uppercase tracking-wider text-tenue">Historial de pagos</h3>
            {c.pagos.length === 0 ? <p className="text-sm text-tenue">Sin pagos registrados.</p> : (
              <ul className="divide-y divide-borde rounded-xl border border-borde text-sm">
                {c.pagos.map((p) => (
                  <li key={p.id} className="flex items-center justify-between px-3 py-2">
                    <div>
                      <p className="font-medium text-tinta">{p.metodo} {p.referencia ? `· ${p.referencia}` : ""}</p>
                      <p className="text-xs text-tenue">{fechaHora(p.fecha)} · {p.usuario}</p>
                    </div>
                    <span className="font-semibold tabular-nums">{soles(p.monto)}</span>
                  </li>
                ))}
              </ul>
            )}
          </div>
        </div>
      )}
    </Modal>
  );
}

export default function PaginaCuentasPorPagar() {
  const { id: sucId, cabecera, sesion } = useSucursal();
  const puedeGestionar = tienePermiso(sesion, "cxp.gestionar");
  const [texto, setTexto] = useState("");
  const [q, setQ] = useState("");
  const [estado, setEstado] = useState("");
  const [nueva, setNueva] = useState(false);
  const [detalleId, setDetalleId] = useState<string | null>(null);

  const lista = usePaginado(
    ["cxp", sucId, q, estado],
    (cursor) => ok(api.GET("/cuentas-por-pagar", { params: { header: cabecera, query: { q: q || undefined, estado: (estado || undefined) as EstadoCXP | undefined, limit: 25, cursor } } })),
    !!sucId && tienePermiso(sesion, "cxp.ver"),
  );
  const resumen = (lista.data?.pages[0] as components["schemas"]["PaginaCuentasPorPagar"] | undefined)?.resumen;

  return (
    <PaginaAnimada>
      <Encabezado
        titulo="Cuentas por pagar"
        descripcion="Obligaciones con proveedores, compras al crédito y registro de pagos"
        acciones={puedeGestionar ? <Boton onClick={() => setNueva(true)}><Plus className="size-4" /> Nueva cuenta</Boton> : undefined}
      />

      {resumen && (
        <div className="mb-6 grid gap-4 sm:grid-cols-4">
          <Kpi etiqueta="Saldo pendiente" valor={soles(resumen.total_pendiente)} />
          <Kpi etiqueta="Vencido" valor={soles(resumen.total_vencido)} />
          <Kpi etiqueta="Pagado histórico" valor={soles(resumen.total_pagado)} />
          <Kpi etiqueta="Cuentas abiertas" valor={String(resumen.cantidad_abiertas)} />
        </div>
      )}

      <Tarjeta>
        <form className="mb-5 flex flex-wrap items-end gap-3" onSubmit={(e) => { e.preventDefault(); setQ(texto.trim()); }}>
          <label className="min-w-56 flex-1 space-y-1 text-xs text-tenue">
            Buscar
            <div className="relative">
              <Search className="pointer-events-none absolute left-3 top-1/2 size-4 -translate-y-1/2 text-tenue" />
              <input value={texto} onChange={(e) => setTexto(e.target.value)} placeholder="Proveedor, concepto o documento" className={`${estiloCampo} block w-full pl-9`} />
            </div>
          </label>
          <label className="space-y-1 text-xs text-tenue">
            Estado
            <select value={estado} onChange={(e) => setEstado(e.target.value)} className={`${estiloCampo} block`}>
              <option value="">Todos</option>
              <option value="PENDIENTE">Pendiente</option>
              <option value="PARCIAL">Parcial</option>
              <option value="PAGADA">Pagada</option>
              <option value="ANULADA">Anulada</option>
            </select>
          </label>
          <Boton type="submit">Filtrar</Boton>
        </form>

        {lista.isPending ? <EsqueletoTabla /> : lista.error ? <MensajeError error={lista.error} /> : lista.filas.length === 0 ? (
          <Vacio texto="Sin cuentas por pagar registradas" />
        ) : (
          <div className={estiloTabla.contenedor}>
            <table className={estiloTabla.tabla}>
              <thead>
                <tr>
                  <th className={estiloTabla.th}>Proveedor</th>
                  <th className={estiloTabla.th}>Concepto / Doc.</th>
                  <th className={estiloTabla.th}>Vencimiento</th>
                  <th className={estiloTabla.th}>Estado</th>
                  <th className={`${estiloTabla.th} text-right`}>Total</th>
                  <th className={`${estiloTabla.th} text-right`}>Saldo</th>
                  <th className={estiloTabla.th}><span className="sr-only">Ver</span></th>
                </tr>
              </thead>
              <tbody>
                {lista.filas.map((c) => (
                  <tr key={c.id} className={estiloTabla.fila}>
                    <td className={`${estiloTabla.td} font-medium`}>{c.proveedor.nombre}</td>
                    <td className={estiloTabla.td}>
                      <p>{c.concepto}</p>
                      {c.documento_referencia && <p className="font-mono text-xs text-tenue">{c.documento_referencia}</p>}
                    </td>
                    <td className={`${estiloTabla.td} text-tenue`}>{c.fecha_vencimiento ? fecha(c.fecha_vencimiento) : "—"}</td>
                    <td className={estiloTabla.td}><Insignia tono={tonoEstado(c.estado)}>{c.estado}</Insignia></td>
                    <td className={`${estiloTabla.td} text-right tabular-nums`}>{soles(c.monto_total)}</td>
                    <td className={`${estiloTabla.td} text-right tabular-nums font-semibold`}>{soles(c.saldo_pendiente)}</td>
                    <td className={`${estiloTabla.td} text-right`}>
                      <button type="button" onClick={() => setDetalleId(c.id)} className="rounded p-1.5 text-tenue hover:bg-superficie-alt hover:text-tinta" aria-label={`Ver ${c.concepto}`}>
                        <Eye className="size-4" />
                      </button>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
            <PaginacionCargarMas visible={lista.hasNextPage} cargando={lista.isFetchingNextPage} onClick={() => lista.fetchNextPage()} />
          </div>
        )}
      </Tarjeta>

      {nueva && <NuevaCxpModal onCerrar={() => setNueva(false)} />}
      {detalleId && <DetalleCxpModal id={detalleId} onCerrar={() => setDetalleId(null)} />}
    </PaginaAnimada>
  );
}
