"use client";

import { useState } from "react";
import { Plus, Trash2 } from "lucide-react";
import { api, ok } from "@/lib/api/cliente";
import type { components } from "@/lib/api/esquema";
import { useAccion } from "@/lib/acciones";
import { useSucursal } from "@/lib/hooks";
import { tienePermiso } from "@/lib/sesion";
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
};

type FilaPago = {
  idLocal: string;
  metodoId: string;
  monto: string;
  recibido: string;
  referencia: string;
};

const CHIPS_EFECTIVO = [10, 20, 50, 100];

export function CobroModal({
  lineas,
  descuentoGlobal,
  total,
  cliente,
  turnoId,
  metodos,
  observaciones,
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
  onExito: (venta: Venta) => void;
  onCerrar: () => void;
}) {
  const { cabecera, sesion } = useSucursal();
  const puedeCredito = tienePermiso(sesion, "ventas.credito");
  const efectivo = metodos.find((m) => m.tipo === "EFECTIVO") ?? metodos[0];

  const [esCredito, setEsCredito] = useState(false);
  const [pagos, setPagos] = useState<FilaPago[]>(() =>
    efectivo ? [{ idLocal: "p1", metodoId: efectivo.id, monto: total.toFixed(2), recibido: total.toFixed(2), referencia: "" }] : [],
  );

  const metodoDe = (id: string) => metodos.find((m) => m.id === id);
  const sumaPagada = pagos.reduce((s, p) => s + (Number(p.monto) || 0), 0);
  const vueltoTotal = pagos.reduce((s, p) => {
    const m = metodoDe(p.metodoId);
    if (m?.tipo !== "EFECTIVO") return s;
    const rec = Number(p.recibido) || 0;
    const mon = Number(p.monto) || 0;
    return s + Math.max(0, rec - mon);
  }, 0);
  const restante = Math.max(0, Math.round((total - sumaPagada) * 100) / 100);

  const enviar = useAccion(
    () =>
      ok(
        api.POST("/ventas", {
          params: { header: cabecera },
          body: {
            id: uuidv7(),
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
              .filter((p) => Number(p.monto) > 0)
              .map((p) => {
                const m = metodoDe(p.metodoId);
                const esEf = m?.tipo === "EFECTIVO";
                const mon = Number(p.monto);
                const rec = esEf ? Math.max(mon, Number(p.recibido) || mon) : undefined;
                return {
                  id: uuidv7(),
                  metodo_pago_id: p.metodoId,
                  monto: mon.toFixed(2),
                  monto_recibido: rec !== undefined ? rec.toFixed(2) : undefined,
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

  function actualizarPago(idx: number, patch: Partial<FilaPago>) {
    setPagos((prev) => prev.map((p, i) => (i === idx ? { ...p, ...patch } : p)));
  }

  function agregarPago() {
    const otro = metodos.find((m) => m.id !== pagos[0]?.metodoId) ?? metodos[0];
    if (!otro) return;
    const falta = Math.max(0, total - sumaPagada).toFixed(2);
    setPagos([...pagos, { idLocal: `p${Date.now()}`, metodoId: otro.id, monto: falta, recibido: falta, referencia: "" }]);
  }

  const faltaCubrir = !esCredito && Math.abs(total - sumaPagada) > 0.009;
  const creditoSinCliente = esCredito && !cliente;

  return (
    <Modal titulo="Cobrar venta" descripcion={cliente ? `Cliente: ${cliente.nombre_razon_social}` : "Público general"} onCerrar={onCerrar} ancho="max-w-xl">
      <FormularioAccion
        onEnviar={() => {
          if (faltaCubrir || creditoSinCliente) return;
          enviar.mutate(undefined);
        }}
        onCancelar={onCerrar}
        enviando={enviar.isPending}
        error={enviar.error}
        textoEnviar={esCredito ? "Registrar crédito" : `Confirmar cobro (${soles(total)})`}
      >
        <div className="flex items-center justify-between rounded-xl border border-borde bg-superficie-alt px-4 py-3">
          <span className="text-sm font-medium text-tenue">Total a cobrar</span>
          <span className="text-2xl font-semibold tabular-nums text-tinta">{soles(total)}</span>
        </div>

        {puedeCredito && (
          <div className="grid grid-cols-2 gap-2" role="radiogroup" aria-label="Condición de venta">
            <button
              type="button"
              onClick={() => {
                setEsCredito(false);
                if (pagos.length === 0 && efectivo) {
                  setPagos([{ idLocal: "p1", metodoId: efectivo.id, monto: total.toFixed(2), recibido: total.toFixed(2), referencia: "" }]);
                }
              }}
              className={`rounded-lg border px-3 py-2 text-sm font-medium transition-colors ${!esCredito ? "border-marca bg-marca-suave text-marca" : "border-borde text-tinta hover:bg-superficie-alt"}`}
            >
              Contado
            </button>
            <button
              type="button"
              onClick={() => setEsCredito(true)}
              className={`rounded-lg border px-3 py-2 text-sm font-medium transition-colors ${esCredito ? "border-amber-500 bg-amber-50 text-amber-800 dark:bg-amber-950/60 dark:text-amber-300" : "border-borde text-tinta hover:bg-superficie-alt"}`}
            >
              Al crédito
            </button>
          </div>
        )}

        {creditoSinCliente && (
          <p className="rounded-lg border border-amber-300 bg-amber-50 px-3 py-2 text-xs text-amber-800 dark:border-amber-800 dark:bg-amber-950/50 dark:text-amber-200">
            Para vender al crédito primero selecciona o crea un cliente en el carrito.
          </p>
        )}

        <div className="space-y-3">
          {pagos.map((p, idx) => {
            const m = metodoDe(p.metodoId);
            const esEf = m?.tipo === "EFECTIVO";
            return (
              <div key={p.idLocal} className="space-y-3 rounded-xl border border-borde p-3">
                <div className="flex items-center justify-between gap-2">
                  <select
                    aria-label="Método de pago"
                    value={p.metodoId}
                    onChange={(e) => actualizarPago(idx, { metodoId: e.target.value })}
                    className={`${campo} flex-1`}
                  >
                    {metodos.map((opt) => (
                      <option key={opt.id} value={opt.id}>{opt.nombre}</option>
                    ))}
                  </select>
                  {(pagos.length > 1 || esCredito) && (
                    <button type="button" onClick={() => setPagos(pagos.filter((_, i) => i !== idx))} className="rounded-lg p-2 text-red-600 hover:bg-red-50 dark:hover:bg-red-950/40" aria-label="Quitar pago">
                      <Trash2 className="size-4" />
                    </button>
                  )}
                </div>

                <div className="grid gap-3 sm:grid-cols-2">
                  <Campo etiqueta="Monto aplicado (S/)">
                    <input
                      inputMode="decimal"
                      value={p.monto}
                      onChange={(e) => {
                        const v = e.target.value;
                        actualizarPago(idx, { monto: v, recibido: esEf && (Number(p.recibido) || 0) < (Number(v) || 0) ? v : p.recibido });
                      }}
                      className={`${campo} tabular-nums`}
                    />
                  </Campo>
                  {esEf ? (
                    <Campo etiqueta="Recibido del cliente (S/)">
                      <input
                        inputMode="decimal"
                        value={p.recibido}
                        onChange={(e) => actualizarPago(idx, { recibido: e.target.value })}
                        className={`${campo} tabular-nums`}
                      />
                    </Campo>
                  ) : (
                    <Campo etiqueta={m?.requiere_referencia ? "N.º operación (requerido)" : "Referencia (opcional)"}>
                      <input
                        required={m?.requiere_referencia}
                        value={p.referencia}
                        onChange={(e) => actualizarPago(idx, { referencia: e.target.value })}
                        placeholder="Voucher / operación"
                        className={campo}
                      />
                    </Campo>
                  )}
                </div>

                {esEf && (
                  <div className="flex flex-wrap gap-1.5">
                    <button
                      type="button"
                      onClick={() => actualizarPago(idx, { recibido: p.monto })}
                      className="rounded-md border border-borde bg-superficie-alt px-2.5 py-1 text-xs font-medium text-tinta hover:border-marca"
                    >
                      Exacto
                    </button>
                    {CHIPS_EFECTIVO.map((billete) => (
                      <button
                        key={billete}
                        type="button"
                        onClick={() => actualizarPago(idx, { recibido: billete.toFixed(2) })}
                        className="rounded-md border border-borde bg-superficie-alt px-2.5 py-1 text-xs font-medium tabular-nums text-tinta hover:border-marca"
                      >
                        S/ {billete}
                      </button>
                    ))}
                  </div>
                )}
              </div>
            );
          })}

          {metodos.length > 1 && (
            <Boton type="button" variante="secundario" onClick={agregarPago} className="w-full">
              <Plus className="size-4" /> Agregar otro método (pago mixto)
            </Boton>
          )}
        </div>

        <div className="space-y-1 rounded-xl border border-borde bg-superficie-alt px-4 py-3 text-sm tabular-nums">
          <div className="flex justify-between">
            <span className="text-tenue">Pagado</span>
            <span className="font-medium">{soles(sumaPagada)}</span>
          </div>
          {vueltoTotal > 0 && (
            <div className="flex justify-between text-emerald-700 dark:text-emerald-300 font-semibold">
              <span>Vuelto</span>
              <span>{soles(vueltoTotal)}</span>
            </div>
          )}
          {esCredito ? (
            <div className="flex justify-between text-amber-700 dark:text-amber-300 font-semibold">
              <span>Saldo pendiente (crédito)</span>
              <span>{soles(restante)}</span>
            </div>
          ) : faltaCubrir ? (
            <p className="pt-1 text-xs text-red-600 dark:text-red-400">
              La suma de pagos ({soles(sumaPagada)}) debe coincidir con el total ({soles(total)}).
            </p>
          ) : null}
        </div>
      </FormularioAccion>
    </Modal>
  );
}
