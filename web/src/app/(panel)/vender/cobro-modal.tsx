"use client";

import { useState } from "react";
import { Plus, Trash2, User, UserRound, X } from "lucide-react";
import { api, ok } from "@/lib/api/cliente";
import type { components } from "@/lib/api/esquema";
import { useAccion } from "@/lib/acciones";
import { useSucursal } from "@/lib/hooks";
import { soles } from "@/lib/formato";
import { uuidv7 } from "@/lib/uuid";
import { Campo, FormularioAccion, Modal, aCantidad, aDinero, campo } from "@/components/formulario";
import { Boton } from "@/components/ui";

type MetodoPago = components["schemas"]["MetodoPago"];
type Cliente = components["schemas"]["Cliente"];
type Venta = components["schemas"]["Venta"];

export type ItemCarrito = {
  clave: string;
  varianteId?: string;
  descripcion: string;
  unidadMedida: string;
  cantidad: number;
  precioUnitario: number;
  descuento: number;
  esLibre?: boolean;
  // Control de stock en la sucursal (ver carrito.ts)
  skuId?: string | null;
  factor?: number;
  stockBase?: number | null;
  stockVariante?: number | null;
};

/** Una forma de pago. `manual`: el cajero escribió el monto; las demás absorben lo que falta. */
type FilaPago = {
  idLocal: string;
  metodoId: string;
  monto: string;
  manual: boolean;
  recibido: string; // "Paga con" (solo efectivo); vacío = exacto
  referencia: string;
};

const BILLETES = [10, 20, 50, 100, 200];
const aCent = (v: string) => Math.round((Number(v.replace(",", ".")) || 0) * 100);
const deCent = (c: number) => (c > 0 ? (c / 100).toFixed(2) : "");

/** Reparte lo que falta: respeta las filas manuales y la primera automática recibe el resto. */
function rebalancear(filas: FilaPago[], totalCent: number): FilaPago[] {
  let resto = totalCent - filas.filter((f) => f.manual).reduce((s, f) => s + aCent(f.monto), 0);
  return filas.map((f) => {
    if (f.manual) return f;
    const asignado = Math.max(0, resto);
    resto -= asignado;
    return { ...f, monto: deCent(asignado) };
  });
}

export function CobroModal({
  lineas,
  descuentoGlobal,
  total,
  cliente,
  turnoId,
  metodos,
  observaciones,
  onElegirCliente,
  onQuitarCliente,
  onExito,
  onCerrar,
}: {
  lineas: ItemCarrito[];
  descuentoGlobal: number;
  total: number;
  cliente: Cliente | null;
  turnoId?: string;
  metodos: MetodoPago[];
  observaciones: string;
  onElegirCliente?: () => void;
  onQuitarCliente?: () => void;
  onExito: (venta: Venta) => void;
  onCerrar: () => void;
}) {
  const { cabecera } = useSucursal();
  const totalCent = Math.round(total * 100);
  const efectivo = metodos.find((m) => m.tipo === "EFECTIVO") ?? metodos[0];

  // Un solo id por cobro: si la respuesta se pierde y se reintenta, el servidor
  // reconoce la venta (y sus pagos) en lugar de registrarla dos veces.
  const [ventaId] = useState(() => uuidv7());
  const [pagos, setPagos] = useState<FilaPago[]>(() =>
    efectivo ? [{ idLocal: uuidv7(), metodoId: efectivo.id, monto: deCent(totalCent), manual: false, recibido: "", referencia: "" }] : [],
  );

  const metodoDe = (id: string) => metodos.find((m) => m.id === id);
  // El vuelto lo decide la configuración del método (permite_vuelto), no su tipo
  const daVuelto = (id: string) => metodoDe(id)?.permite_vuelto === true;
  const cobradoCent = pagos.reduce((s, p) => s + aCent(p.monto), 0);
  const vueltoCent = pagos.reduce((s, p) => {
    if (!daVuelto(p.metodoId) || !p.recibido.trim()) return s;
    return s + Math.max(0, aCent(p.recibido) - aCent(p.monto));
  }, 0);
  const diferencia = totalCent - cobradoCent; // > 0 falta, < 0 sobra
  const usados = new Set(pagos.map((p) => p.metodoId));
  const quedanMetodos = metodos.some((m) => !usados.has(m.id));
  const recibidoInsuficiente = pagos.find(
    (p) => daVuelto(p.metodoId) && p.recibido.trim() && aCent(p.recibido) < aCent(p.monto),
  );

  const enviar = useAccion(
    () =>
      ok(
        api.POST("/ventas", {
          params: { header: cabecera },
          body: {
            id: ventaId,
            turno_caja_id: turnoId,
            cliente_id: cliente?.id,
            origen: "POS",
            es_offline: false,
            descuento_global: descuentoGlobal > 0 ? descuentoGlobal.toFixed(2) : undefined,
            observaciones: observaciones.trim() || undefined,
            total_esperado: total.toFixed(2),
            lineas: lineas.map((l) => ({
              variante_id: l.varianteId,
              descripcion: l.esLibre ? l.descripcion : undefined,
              unidad_medida: l.esLibre ? l.unidadMedida : undefined,
              cantidad: aCantidad(String(l.cantidad)),
              precio_unitario: aDinero(String(l.precioUnitario)),
              descuento: l.descuento > 0 ? aDinero(String(l.descuento)) : undefined,
            })),
            pagos: pagos
              .filter((p) => aCent(p.monto) > 0)
              .map((p) => {
                const mon = aCent(p.monto);
                const rec = daVuelto(p.metodoId) ? Math.max(mon, p.recibido.trim() ? aCent(p.recibido) : mon) : undefined;
                return {
                  id: p.idLocal,
                  metodo_pago_id: p.metodoId,
                  monto: (mon / 100).toFixed(2),
                  monto_recibido: rec !== undefined ? (rec / 100).toFixed(2) : undefined,
                  referencia: p.referencia.trim() || undefined,
                };
              }),
          },
        }),
      ),
    {
      invalidar: ["dashboard", "ventas", "ventas-resumen", "ventas-ultimas", "productos", "stock", "cajas", "turnos", "cajas-kpis"],
      exito: (v) => `Venta ${v.numero_completo} registrada`,
      alTerminar: onExito,
    },
  );

  function editarMonto(idx: number, valor: string) {
    setPagos((prev) => {
      let filas = prev.map((p, i) => (i === idx ? { ...p, monto: valor, manual: true } : p));
      // Si todas quedaron manuales, la última de las otras vuelve a completar el total
      if (filas.length > 1 && filas.every((f) => f.manual)) {
        const j = filas.map((_, i) => i).filter((i) => i !== idx).pop()!;
        filas = filas.map((f, i) => (i === j ? { ...f, manual: false } : f));
      }
      return rebalancear(filas, totalCent);
    });
  }

  function actualizar(idx: number, patch: Partial<FilaPago>) {
    setPagos((prev) => prev.map((p, i) => (i === idx ? { ...p, ...patch } : p)));
  }

  function agregarPago() {
    const libre = metodos.find((m) => !usados.has(m.id));
    if (!libre) return;
    setPagos((prev) =>
      rebalancear([...prev, { idLocal: uuidv7(), metodoId: libre.id, monto: "", manual: false, recibido: "", referencia: "" }], totalCent),
    );
  }

  function quitarPago(idx: number) {
    setPagos((prev) => {
      const filas = prev.filter((_, i) => i !== idx);
      return rebalancear(filas.length === 1 ? [{ ...filas[0], manual: false }] : filas, totalCent);
    });
  }

  const puedeCobrar = diferencia === 0 && !recibidoInsuficiente && pagos.length > 0;
  const textoBoton =
    diferencia > 0 ? `Falta ${soles(diferencia / 100)}` : diferencia < 0 ? `Sobran ${soles(-diferencia / 100)}` : `Cobrar ${soles(total)}`;

  return (
    <Modal titulo="Cobrar venta" onCerrar={onCerrar} ancho="max-w-xl">
      <FormularioAccion
        onEnviar={() => {
          if (puedeCobrar) enviar.mutate(undefined);
        }}
        onCancelar={onCerrar}
        enviando={enviar.isPending}
        deshabilitado={!puedeCobrar}
        error={enviar.error}
        textoEnviar={textoBoton}
      >
        <div className="flex items-center justify-between rounded-xl border border-borde bg-superficie-alt px-4 py-3">
          <span className="text-sm font-medium text-tenue">Total a cobrar</span>
          <span className="text-2xl font-semibold tabular-nums text-tinta">{soles(total)}</span>
        </div>

        {/* Cliente al que se cobra: siempre visible y editable desde aquí */}
        <div className="flex items-center gap-3 rounded-xl border border-borde px-4 py-2.5">
          {cliente ? <User className="size-5 text-marca" aria-hidden /> : <UserRound className="size-5 text-tenue" aria-hidden />}
          <div className="min-w-0 flex-1">
            <p className="text-[10px] font-semibold uppercase tracking-wider text-tenue">Cliente</p>
            <p className="truncate text-sm font-semibold text-tinta">
              {cliente ? `${cliente.nombre_razon_social}${cliente.numero_documento ? ` · ${cliente.numero_documento}` : ""}` : "Público general"}
            </p>
          </div>
          {onElegirCliente && (
            <Boton type="button" variante="secundario" onClick={onElegirCliente}>{cliente ? "Cambiar" : "Elegir"}</Boton>
          )}
          {cliente && onQuitarCliente && (
            <button type="button" onClick={onQuitarCliente} aria-label="Venta a público general" className="rounded-md p-1.5 text-tenue hover:bg-superficie-alt">
              <X className="size-4" />
            </button>
          )}
        </div>

        <div className="space-y-3">
          {pagos.map((p, idx) => {
            const m = metodoDe(p.metodoId);
            const esEf = m?.permite_vuelto === true;
            return (
              <div key={p.idLocal} className="space-y-3 rounded-xl border border-borde p-3">
                <div className="flex items-end gap-2">
                  <Campo etiqueta="Método de pago" className="flex-1">
                    <select
                      value={p.metodoId}
                      onChange={(e) => actualizar(idx, { metodoId: e.target.value, recibido: daVuelto(e.target.value) ? p.recibido : "" })}
                      className={campo}
                    >
                      {metodos.map((opt) => (
                        <option key={opt.id} value={opt.id} disabled={opt.id !== p.metodoId && usados.has(opt.id)}>{opt.nombre}</option>
                      ))}
                    </select>
                  </Campo>
                  <Campo etiqueta="Monto (S/)" className="w-36">
                    <input inputMode="decimal" value={p.monto} onChange={(e) => editarMonto(idx, e.target.value)} className={`${campo} tabular-nums`} placeholder="0.00" />
                  </Campo>
                  {pagos.length > 1 && (
                    <button type="button" onClick={() => quitarPago(idx)} className="mb-0.5 rounded-lg p-2 text-red-600 hover:bg-red-50 dark:hover:bg-red-950/40" aria-label="Quitar método de pago">
                      <Trash2 className="size-4" />
                    </button>
                  )}
                </div>

                {esEf ? (
                  <>
                    <Campo etiqueta="Paga con (opcional, para calcular el vuelto)">
                      <input inputMode="decimal" value={p.recibido} onChange={(e) => actualizar(idx, { recibido: e.target.value })} className={`${campo} tabular-nums`} placeholder="Exacto" />
                    </Campo>
                    <div className="flex flex-wrap gap-1.5">
                      {BILLETES.filter((b) => b * 100 > aCent(p.monto)).map((b) => (
                        <button key={b} type="button" onClick={() => actualizar(idx, { recibido: b.toFixed(2) })}
                          className="rounded-md border border-borde bg-superficie-alt px-2.5 py-1 text-xs font-medium tabular-nums text-tinta hover:border-marca">
                          S/ {b}
                        </button>
                      ))}
                    </div>
                  </>
                ) : (
                  <Campo etiqueta={m?.requiere_referencia ? "N.º de operación (requerido)" : "Referencia (opcional)"}>
                    <input required={m?.requiere_referencia} value={p.referencia} onChange={(e) => actualizar(idx, { referencia: e.target.value })}
                      placeholder="Voucher / operación" className={campo} />
                  </Campo>
                )}
              </div>
            );
          })}

          {quedanMetodos && (
            <Boton type="button" variante="secundario" onClick={agregarPago} className="w-full">
              <Plus className="size-4" /> Agregar otro método de pago
            </Boton>
          )}
        </div>

        <div className="space-y-1 rounded-xl border border-borde bg-superficie-alt px-4 py-3 text-sm tabular-nums">
          <div className="flex justify-between"><span className="text-tenue">Total de la venta</span><span className="font-medium">{soles(total)}</span></div>
          <div className="flex justify-between"><span className="text-tenue">Cobrado</span><span className="font-medium">{soles(cobradoCent / 100)}</span></div>
          {diferencia !== 0 && (
            <div className="flex justify-between font-semibold text-red-600 dark:text-red-400">
              <span>{diferencia > 0 ? "Falta" : "Sobra"}</span><span>{soles(Math.abs(diferencia) / 100)}</span>
            </div>
          )}
          {vueltoCent > 0 && (
            <div className="flex justify-between font-semibold text-emerald-700 dark:text-emerald-300">
              <span>Vuelto</span><span>{soles(vueltoCent / 100)}</span>
            </div>
          )}
          {recibidoInsuficiente && (
            <p className="pt-1 text-xs text-red-600 dark:text-red-400">Con lo que paga el cliente en efectivo no alcanza para su monto.</p>
          )}
        </div>
      </FormularioAccion>
    </Modal>
  );
}
