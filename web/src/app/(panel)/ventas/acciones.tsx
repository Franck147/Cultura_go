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

const INVALIDAR = ["dashboard", "ventas", "venta", "ventas-resumen", "ventas-ultimas", "movimientos", "cajas", "turnos", "stock", "productos", "cajas-kpis", "clientes"];

export function RegistrarAbono({ venta, onCerrar }: { venta: Venta; onCerrar: () => void }) {
  const { id: sucursalId, cabecera } = useSucursal();
  const [metodoId, setMetodoId] = useState("");
  const [monto, setMonto] = useState(venta.saldo_pendiente);
  const [referencia, setReferencia] = useState("");

  const metodos = useQuery({
    queryKey: ["metodos-sucursal", sucursalId],
    enabled: !!sucursalId,
    queryFn: () => ok(api.GET("/sucursales/{id}/metodos-pago", { params: { path: { id: sucursalId } } })),
  });
  const habilitados = (metodos.data?.data ?? []).filter((m) => m.habilitado && m.activo);
  const seleccionado = habilitados.find((m) => m.id === (metodoId || habilitados[0]?.id));

  const accion = useAccion(
    () =>
      ok(
        api.POST("/ventas/{id}/pagos", {
          params: { path: { id: venta.id }, header: cabecera },
          body: {
            id: uuidv7(),
            metodo_pago_id: seleccionado!.id,
            monto: aDinero(monto),
            monto_recibido: seleccionado?.tipo === "EFECTIVO" ? aDinero(monto) : undefined,
            referencia: referencia.trim() || undefined,
          },
        }),
      ),
    { invalidar: INVALIDAR, exito: `Abono registrado en ${venta.numero_completo}`, alTerminar: onCerrar },
  );

  return (
    <Modal titulo={`Registrar abono · ${venta.numero_completo}`} descripcion={`Saldo pendiente: ${soles(venta.saldo_pendiente)}`} onCerrar={onCerrar}>
      <FormularioAccion
        onEnviar={() => { if (seleccionado) accion.mutate(undefined); }}
        onCancelar={onCerrar}
        enviando={accion.isPending || metodos.isPending}
        error={accion.error}
        textoEnviar="Registrar abono"
      >
        <Campo etiqueta="Método de pago">
          <select value={seleccionado?.id ?? ""} onChange={(e) => setMetodoId(e.target.value)} className={campo}>
            {habilitados.map((m) => <option key={m.id} value={m.id}>{m.nombre}</option>)}
          </select>
        </Campo>
        <Campo etiqueta="Monto del abono (S/)" ayuda={`Máximo ${soles(venta.saldo_pendiente)}`}>
          <input required inputMode="decimal" value={monto} onChange={(e) => setMonto(e.target.value)} className={`${campo} tabular-nums`} />
        </Campo>
        {seleccionado && seleccionado.tipo !== "EFECTIVO" && (
          <Campo etiqueta={seleccionado.requiere_referencia ? "N.º operación (requerido)" : "Referencia (opcional)"}>
            <input required={seleccionado.requiere_referencia} value={referencia} onChange={(e) => setReferencia(e.target.value)} className={campo} />
          </Campo>
        )}
      </FormularioAccion>
    </Modal>
  );
}

export function AnularVenta({ venta, onCerrar }: { venta: Venta; onCerrar: () => void }) {
  const { id: sucursalId, cabecera } = useSucursal();
  const [motivo, setMotivo] = useState("");
  const [reembolsar, setReembolsar] = useState(Number(venta.total_pagado) > 0);
  const descuentos = useQuery({
    queryKey: ["movimientos", "venta", sucursalId, venta.id],
    enabled: Number(venta.total_pagado) > 0,
    queryFn: () => ok(api.GET("/movimientos-caja", { params: { header: cabecera, query: { venta_id: venta.id, limit: 50 } } })),
  });
  const descuentoCaja = (descuentos.data?.data ?? [])
    .filter((m) => m.estado === "REGISTRADO")
    .reduce((s, m) => s + Number(m.monto), 0);
  const netoReembolso = Math.max(0, Number(venta.total_pagado) - descuentoCaja);

  const accion = useAccion(
    () => ok(api.POST("/ventas/{id}/anular", {
      params: { path: { id: venta.id }, header: cabecera },
      body: { motivo, reembolsar },
    })),
    { invalidar: INVALIDAR, exito: `Venta ${venta.numero_completo} anulada`, alTerminar: onCerrar },
  );
  return (
    <Modal titulo={`Anular ${venta.numero_completo}`} descripcion="Reingresa todo el stock a sus lotes. No se puede deshacer." onCerrar={onCerrar}>
      <FormularioAccion onEnviar={() => accion.mutate(undefined)} onCancelar={onCerrar} enviando={accion.isPending} error={accion.error} textoEnviar="Anular venta" peligro>
        <Campo etiqueta="Motivo">
          <input required minLength={3} maxLength={300} value={motivo} onChange={(e) => setMotivo(e.target.value)} className={campo} placeholder="Ej.: el cliente desistió de la compra" />
        </Campo>
        {Number(venta.total_pagado) > 0 && (
          <label className="flex items-start gap-2 text-sm">
            <input type="checkbox" checked={reembolsar} onChange={(e) => setReembolsar(e.target.checked)} className="mt-0.5 size-4 accent-marca" />
            <span>
              Devolver al cliente lo cobrado ({soles(netoReembolso)}
              {descuentoCaja > 0 ? `, descontando ${soles(descuentoCaja)} de descuento en caja` : ""}) como egreso de la caja abierta.
            </span>
          </label>
        )}
      </FormularioAccion>
    </Modal>
  );
}

export function DevolverVenta({ venta, onCerrar }: { venta: Venta; onCerrar: () => void }) {
  const { id: sucursalId, cabecera } = useSucursal();
  const [cantidades, setCantidades] = useState<Record<string, string>>({});
  const [motivo, setMotivo] = useState("");
  const [reintegra, setReintegra] = useState(true);
  const [metodoId, setMetodoId] = useState("");
  const [reembolso, setReembolso] = useState<string | null>(null);

  const metodos = useQuery({ queryKey: ["metodos-pago", sucursalId], queryFn: () => ok(api.GET("/metodos-pago", { params: { header: cabecera } })) });
  const descuentos = useQuery({
    queryKey: ["movimientos", "venta", sucursalId, venta.id],
    queryFn: () => ok(api.GET("/movimientos-caja", { params: { header: cabecera, query: { venta_id: venta.id, limit: 50 } } })),
  });
  const habilitados = (metodos.data?.data ?? []).filter((m) => m.habilitado);
  const efectivo = habilitados.find((m) => m.tipo === "EFECTIVO");
  // Sin efectivo habilitado en la sucursal, el reembolso sale por el primer método disponible
  const metodoReembolso = metodoId || efectivo?.id || habilitados[0]?.id;

  const pendiente = (l: Venta["lineas"][number]) => Number(l.cantidad) - Number(l.cantidad_devuelta ?? 0);
  const lineas = venta.lineas.filter((l) => pendiente(l) > 0);
  const elegidas = lineas.filter((l) => Number(cantidades[l.id] ?? 0) > 0);
  const todo = lineas.length > 0 && lineas.every((l) => Number(cantidades[l.id] ?? 0) >= pendiente(l));

  const suma = venta.lineas.reduce((s, l) => s + Number(l.total), 0);
  const factor = suma > 0 ? Number(venta.total) / suma : 0;
  const devuelto = venta.devoluciones.filter((d) => d.estado === "REGISTRADA").reduce((s, d) => s + Number(d.total), 0);
  const yaReembolsado = venta.devoluciones.filter((d) => d.estado === "REGISTRADA").reduce((s, d) => s + Number(d.monto_reembolsado), 0);
  const descuentoCaja = (descuentos.data?.data ?? [])
    .filter((m) => m.estado === "REGISTRADO")
    .reduce((s, m) => s + Number(m.monto), 0);
  let total = elegidas.reduce((s, l) => s + Math.round(Number(l.total) * (Number(cantidades[l.id]) / Number(l.cantidad)) * factor * 100) / 100, 0);
  if (todo) total = Number(venta.total) - devuelto;
  const estimado = Math.max(0, Math.round(total * 100) / 100);
  const saldo = Number(venta.saldo_pendiente ?? 0);
  const maxReembolsable = Math.max(0, Math.round((Number(venta.total_pagado) - descuentoCaja - yaReembolsado) * 100) / 100);
  const sugerido = Math.max(0, Math.min(maxReembolsable, Math.round((estimado - saldo) * 100) / 100));

  const montoReembolso = reembolso ?? sugerido.toFixed(2);

  const accion = useAccion(
    async () => {
      const conReembolso = Number(montoReembolso) > 0;
      if (conReembolso && !metodoReembolso) {
        throw new Error("No hay métodos de pago habilitados en la sucursal para registrar el reembolso");
      }
      return ok(api.POST("/ventas/{id}/devoluciones", {
        params: { path: { id: venta.id }, header: cabecera },
        body: {
          id: uuidv7(),
          tipo: todo ? "DEVOLUCION_TOTAL" : "DEVOLUCION_PARCIAL",
          motivo,
          reintegra_stock: reintegra,
          lineas: elegidas.map((l) => ({ venta_detalle_id: l.id, cantidad: aCantidad(cantidades[l.id]) })),
          reembolso: conReembolso && metodoReembolso ? { metodo_pago_id: metodoReembolso, monto: aDinero(montoReembolso) } : undefined,
        },
      }));
    },
    { invalidar: INVALIDAR, exito: (d) => `Devolución de ${soles(d.total)} registrada`, alTerminar: onCerrar },
  );

  return (
    <Modal titulo={`Devolución · ${venta.numero_completo}`} descripcion="Indica cuántas unidades devuelve el cliente" onCerrar={onCerrar} ancho="max-w-2xl">
      <FormularioAccion onEnviar={() => accion.mutate(undefined)} onCancelar={onCerrar} enviando={accion.isPending}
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
          <Campo
            etiqueta="Reembolso al cliente (S/)"
            ayuda={descuentoCaja > 0 ? `0 si no se devuelve dinero · Máx. neto ${soles(maxReembolsable)} (descuento caja ${soles(descuentoCaja)})` : "0 si no se devuelve dinero"}
          >
            <input inputMode="decimal" value={montoReembolso} onChange={(e) => setReembolso(e.target.value)} className={campo} />
          </Campo>
          <Campo etiqueta="Método del reembolso">
            <select value={metodoReembolso ?? ""} onChange={(e) => setMetodoId(e.target.value)} className={campo} disabled={habilitados.length === 0}>
              {habilitados.length === 0 && <option value="">Sin métodos habilitados</option>}
              {habilitados.map((m) => <option key={m.id} value={m.id}>{m.nombre}</option>)}
            </select>
          </Campo>
        </div>
        {todo && <p className="text-xs text-tenue">Se devuelve todo lo pendiente: se registrará como devolución total.</p>}
      </FormularioAccion>
    </Modal>
  );
}
