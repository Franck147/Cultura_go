"use client";

import { useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { api, ok } from "@/lib/api/cliente";
import type { components } from "@/lib/api/esquema";
import { useAccion } from "@/lib/acciones";
import { useSucursal } from "@/lib/hooks";
import { uuidv7 } from "@/lib/uuid";
import { cantidad, soles } from "@/lib/formato";
import { Campo, FormularioAccion, Modal, aCantidad, aDinero, campo } from "@/components/formulario";

type Venta = components["schemas"]["Venta"];

const INVALIDAR = ["dashboard", "ventas", "venta", "ventas-resumen", "ventas-ultimas", "movimientos", "cajas", "turnos", "stock", "productos", "cajas-kpis"];

const MOTIVOS_ANULACION = [
  { codigo: "01", texto: "Anulación de la operación" },
  { codigo: "02", texto: "Anulación por error en el RUC" },
  { codigo: "06", texto: "Devolución total" },
];

export function AnularVenta({ venta, onCerrar }: { venta: Venta; onCerrar: () => void }) {
  const { cabecera } = useSucursal();
  const [motivo, setMotivo] = useState("");
  const [codigo, setCodigo] = useState("01");
  const [reembolsar, setReembolsar] = useState(Number(venta.total_pagado) > 0);
  const accion = useAccion(
    () => ok(api.POST("/ventas/{id}/anular", {
      params: { path: { id: venta.id }, header: cabecera },
      body: { motivo, motivo_codigo: codigo, reembolsar },
    })),
    { invalidar: INVALIDAR, exito: `Venta ${venta.numero_completo} anulada`, alTerminar: onCerrar },
  );
  return (
    <Modal titulo={`Anular ${venta.numero_completo}`} descripcion="Reingresa todo el stock a sus lotes. No se puede deshacer." onCerrar={onCerrar}>
      <FormularioAccion onEnviar={() => accion.mutate(undefined)} onCancelar={onCerrar} enviando={accion.isPending} error={accion.error} textoEnviar="Anular venta" peligro>
        <Campo etiqueta="Tipo">
          <select value={codigo} onChange={(e) => setCodigo(e.target.value)} className={campo}>
            {MOTIVOS_ANULACION.map((m) => <option key={m.codigo} value={m.codigo}>{m.codigo} · {m.texto}</option>)}
          </select>
        </Campo>
        <Campo etiqueta="Motivo">
          <input required minLength={3} maxLength={300} value={motivo} onChange={(e) => setMotivo(e.target.value)} className={campo} placeholder="Ej.: el cliente desistió de la compra" />
        </Campo>
        {Number(venta.total_pagado) > 0 && (
          <label className="flex items-start gap-2 text-sm">
            <input type="checkbox" checked={reembolsar} onChange={(e) => setReembolsar(e.target.checked)} className="mt-0.5 size-4 accent-marca" />
            <span>Devolver al cliente lo cobrado ({soles(venta.total_pagado)}) como egreso del turno abierto, por el mismo método de pago.</span>
          </label>
        )}
        {venta.tipo_comprobante !== "TICKET" && (
          <p className="rounded-lg bg-amber-50 p-3 text-xs text-amber-900">La nota de crédito o la comunicación de baja ante SUNAT se emitirá cuando se integre APIsPERU.</p>
        )}
      </FormularioAccion>
    </Modal>
  );
}

/**
 * Devolución parcial o total. El monto estimado replica el cálculo del
 * servidor (proporcional a la línea con el descuento global prorrateado); el
 * servidor tiene la última palabra.
 */
export function DevolverVenta({ venta, onCerrar }: { venta: Venta; onCerrar: () => void }) {
  const { id: sucursalId, cabecera } = useSucursal();
  const [cantidades, setCantidades] = useState<Record<string, string>>({});
  const [motivo, setMotivo] = useState("");
  const [reintegra, setReintegra] = useState(true);
  const [metodoId, setMetodoId] = useState("");
  const [reembolso, setReembolso] = useState<string | null>(null);

  const metodos = useQuery({ queryKey: ["metodos-pago", sucursalId], queryFn: () => ok(api.GET("/metodos-pago", { params: { header: cabecera } })) });
  const efectivo = metodos.data?.data.find((m) => m.tipo === "EFECTIVO");

  const pendiente = (l: Venta["lineas"][number]) => Number(l.cantidad) - Number(l.cantidad_devuelta ?? 0);
  const lineas = venta.lineas.filter((l) => pendiente(l) > 0);
  const elegidas = lineas.filter((l) => Number(cantidades[l.id] ?? 0) > 0);
  const todo = lineas.length > 0 && lineas.every((l) => Number(cantidades[l.id] ?? 0) >= pendiente(l));

  const suma = venta.lineas.reduce((s, l) => s + Number(l.total), 0);
  const factor = suma > 0 ? Number(venta.total) / suma : 0;
  const devuelto = venta.devoluciones.filter((d) => d.estado === "REGISTRADA").reduce((s, d) => s + Number(d.total), 0);
  let total = elegidas.reduce((s, l) => s + Math.round(Number(l.total) * (Number(cantidades[l.id]) / Number(l.cantidad)) * factor * 100) / 100, 0);
  if (todo) total = Number(venta.total) - devuelto;
  const estimado = Math.max(0, Math.round(total * 100) / 100);

  const montoReembolso = reembolso ?? estimado.toFixed(2);

  const accion = useAccion(
    () => ok(api.POST("/ventas/{id}/devoluciones", {
      params: { path: { id: venta.id }, header: cabecera },
      body: {
        id: uuidv7(),
        tipo: todo ? "DEVOLUCION_TOTAL" : "DEVOLUCION_PARCIAL",
        motivo_codigo: "07",
        motivo,
        reintegra_stock: reintegra,
        lineas: elegidas.map((l) => ({ venta_detalle_id: l.id, cantidad: aCantidad(cantidades[l.id]) })),
        reembolso: Number(montoReembolso) > 0 ? { metodo_pago_id: metodoId || efectivo!.id, monto: aDinero(montoReembolso) } : undefined,
      },
    })),
    { invalidar: INVALIDAR, exito: (d) => `Devolución de ${soles(d.total)} registrada`, alTerminar: onCerrar },
  );

  return (
    <Modal titulo={`Devolución · ${venta.numero_completo}`} descripcion="Indica cuántas unidades devuelve el cliente" onCerrar={onCerrar} ancho="max-w-2xl">
      <FormularioAccion onEnviar={() => accion.mutate(undefined)} onCancelar={onCerrar} enviando={accion.isPending || metodos.isPending}
        error={accion.error} textoEnviar={`Registrar devolución${estimado > 0 ? ` (${soles(estimado)})` : ""}`}>
        <ul className="divide-y divide-borde rounded-lg border border-borde">
          {lineas.map((l) => (
            <li key={l.id} className="flex items-center justify-between gap-4 px-4 py-3 text-sm">
              <div className="min-w-0">
                <p className="font-medium">{l.descripcion}</p>
                <p className="text-xs text-tenue">Vendidas {cantidad(l.cantidad)} · por devolver {cantidad(String(pendiente(l)))} · {soles(l.total)}</p>
              </div>
              <input aria-label={`Unidades a devolver de ${l.descripcion}`} inputMode="decimal" placeholder="0"
                value={cantidades[l.id] ?? ""} onChange={(e) => { setCantidades({ ...cantidades, [l.id]: e.target.value }); setReembolso(null); }}
                className={`${campo} w-24 text-right`} />
            </li>
          ))}
        </ul>
        <Campo etiqueta="Motivo">
          <input required minLength={3} maxLength={300} value={motivo} onChange={(e) => setMotivo(e.target.value)} className={campo} placeholder="Ej.: envase dañado" />
        </Campo>
        <label className="flex items-center gap-2 text-sm">
          <input type="checkbox" checked={reintegra} onChange={(e) => setReintegra(e.target.checked)} className="size-4 accent-marca" />
          Reingresar los productos al stock
        </label>
        <div className="grid gap-4 sm:grid-cols-2">
          <Campo etiqueta="Reembolso al cliente (S/)" ayuda="0 si no se devuelve dinero">
            <input inputMode="decimal" value={montoReembolso} onChange={(e) => setReembolso(e.target.value)} className={campo} />
          </Campo>
          <Campo etiqueta="Método del reembolso">
            <select value={metodoId} onChange={(e) => setMetodoId(e.target.value)} className={campo}>
              {(metodos.data?.data ?? []).filter((m) => m.habilitado).map((m) => <option key={m.id} value={m.tipo === "EFECTIVO" ? "" : m.id}>{m.nombre}</option>)}
            </select>
          </Campo>
        </div>
        {todo && <p className="text-xs text-tenue">Se devuelve todo lo pendiente: se registrará como devolución total.</p>}
      </FormularioAccion>
    </Modal>
  );
}
