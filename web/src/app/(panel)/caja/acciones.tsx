"use client";

import { useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { api, ok } from "@/lib/api/cliente";
import type { components } from "@/lib/api/esquema";
import { useAccion } from "@/lib/acciones";
import { useSucursal } from "@/lib/hooks";
import { tienePermiso } from "@/lib/sesion";
import { uuidv7 } from "@/lib/uuid";
import { soles } from "@/lib/formato";
import { Campo, FormularioAccion, Modal, aDinero, campo } from "@/components/formulario";
import { Cargando, Insignia } from "@/components/ui";

type Caja = components["schemas"]["Caja"];
type Turno = components["schemas"]["Turno"];
type Jornada = components["schemas"]["Jornada"];
type Movimiento = components["schemas"]["MovimientoCaja"];
type Venta = components["schemas"]["Venta"];

const INVALIDAR = ["dashboard", "cajas", "turnos", "jornadas", "jornada-actual", "movimientos", "cajas-kpis"];

// ---------------------------------------------------------------- Jornada

export function AbrirJornada({ onCerrar }: { onCerrar: () => void }) {
  const { cabecera } = useSucursal();
  const [monto, setMonto] = useState("0.00");
  const accion = useAccion(
    () => ok(api.POST("/jornadas", { params: { header: cabecera }, body: { id: uuidv7(), monto_inicial: aDinero(monto) } })),
    { invalidar: INVALIDAR, exito: "Jornada abierta", alTerminar: onCerrar },
  );
  return (
    <Modal titulo="Abrir jornada" descripcion="Inicia el día de operación de la sucursal" onCerrar={onCerrar}>
      <FormularioAccion onEnviar={() => accion.mutate(undefined)} onCancelar={onCerrar} enviando={accion.isPending} error={accion.error} textoEnviar="Abrir jornada">
        <Campo etiqueta="Fondo inicial de la sucursal (S/)">
          <input inputMode="decimal" value={monto} onChange={(e) => setMonto(e.target.value)} className={campo} />
        </Campo>
      </FormularioAccion>
    </Modal>
  );
}

export function CerrarJornada({ jornada, onCerrar }: { jornada: Jornada; onCerrar: () => void }) {
  const { cabecera } = useSucursal();
  const [obs, setObs] = useState("");
  const accion = useAccion(
    () => ok(api.POST("/jornadas/{id}/cerrar", { params: { path: { id: jornada.id }, header: cabecera }, body: { observaciones: obs || undefined } })),
    { invalidar: INVALIDAR, exito: (j) => `Jornada cerrada: ${j.cantidad_ventas} ventas por ${soles(j.total_ventas)}`, alTerminar: onCerrar },
  );
  return (
    <Modal titulo="Cerrar jornada" descripcion="Consolida las ventas, ingresos y egresos del día. Primero deben cerrarse todos los turnos." onCerrar={onCerrar}>
      <FormularioAccion onEnviar={() => accion.mutate(undefined)} onCancelar={onCerrar} enviando={accion.isPending} error={accion.error} textoEnviar="Cerrar jornada">
        <p className="rounded-lg bg-fondo p-3 text-sm">Hasta ahora: <strong>{jornada.cantidad_ventas}</strong> ventas por <strong>{soles(jornada.total_ventas)}</strong>.</p>
        <Campo etiqueta="Observaciones (opcional)">
          <textarea value={obs} onChange={(e) => setObs(e.target.value)} rows={3} maxLength={500} className={campo} />
        </Campo>
      </FormularioAccion>
    </Modal>
  );
}

// ---------------------------------------------------------------- Turnos

export function AbrirTurno({ caja, onCerrar }: { caja: Caja; onCerrar: () => void }) {
  const { cabecera } = useSucursal();
  const [monto, setMonto] = useState("0.00");
  const accion = useAccion(
    () => ok(api.POST("/turnos", { params: { header: cabecera }, body: { id: uuidv7(), caja_id: caja.id, monto_inicial: aDinero(monto) } })),
    { invalidar: INVALIDAR, exito: `Turno abierto en ${caja.nombre}`, alTerminar: onCerrar },
  );
  return (
    <Modal titulo={`Abrir turno · ${caja.nombre}`} descripcion="Requiere la jornada de la sucursal abierta" onCerrar={onCerrar}>
      <FormularioAccion onEnviar={() => accion.mutate(undefined)} onCancelar={onCerrar} enviando={accion.isPending} error={accion.error} textoEnviar="Abrir turno">
        <Campo etiqueta="Sencillo inicial en efectivo (S/)">
          <input inputMode="decimal" value={monto} onChange={(e) => setMonto(e.target.value)} className={campo} />
        </Campo>
      </FormularioAccion>
    </Modal>
  );
}

/**
 * Arqueo y cierre. Cierre ciego: quien no supervisa no ve el esperado; declara
 * lo contado y recién al cerrar ve esperado y diferencia. Los métodos digitales
 * que se dejen vacíos se dan por conciliados.
 */
export function CerrarTurno({ turno, onCerrar }: { turno: Turno; onCerrar: () => void }) {
  const { id: sucursalId, cabecera, sesion } = useSucursal();
  const supervisa = tienePermiso(sesion, "jornadas.cerrar");
  const [montos, setMontos] = useState<Record<string, string>>({});
  const [obs, setObs] = useState("");
  const [resultado, setResultado] = useState<Turno | null>(null);

  const metodos = useQuery({
    queryKey: ["metodos-pago", sucursalId],
    queryFn: () => ok(api.GET("/metodos-pago", { params: { header: cabecera } })),
  });
  const resumen = useQuery({
    queryKey: ["resumen-turno", turno.id],
    enabled: supervisa,
    queryFn: () => ok(api.GET("/turnos/{id}/resumen", { params: { path: { id: turno.id }, header: cabecera } })),
  });
  const habilitados = (metodos.data?.data ?? []).filter((m) => m.habilitado);
  const esperado = (id: string) => resumen.data?.metodos.find((m) => m.metodo_pago_id === id)?.esperado;

  const accion = useAccion(
    () => ok(api.POST("/turnos/{id}/cerrar", {
      params: { path: { id: turno.id }, header: cabecera },
      body: {
        tipo_cierre: supervisa ? "DECLARADO" : "CIEGO",
        declarado: habilitados
          .filter((m) => (montos[m.id] ?? "").trim() !== "" || m.tipo === "EFECTIVO")
          .map((m) => ({ metodo_pago_id: m.id, monto: aDinero(montos[m.id] ?? "0") })),
        observaciones: obs || undefined,
      },
    })),
    { invalidar: INVALIDAR, exito: "Turno cerrado", alTerminar: setResultado },
  );

  if (resultado) {
    const dif = Number(resultado.diferencia ?? 0);
    return (
      <Modal titulo="Turno cerrado" onCerrar={onCerrar}>
        <div className="space-y-4 text-sm">
          <div className={`rounded-lg p-4 text-center ${dif === 0 ? "bg-emerald-50 text-emerald-900 dark:bg-emerald-950/60 dark:text-emerald-200" : dif < 0 ? "bg-red-50 text-red-900 dark:bg-red-950/60 dark:text-red-200" : "bg-amber-50 text-amber-900 dark:bg-amber-950/60 dark:text-amber-200"}`}>
            <p className="text-xs uppercase tracking-wide">Diferencia en efectivo</p>
            <p className="mt-1 text-3xl font-semibold tabular-nums">{dif > 0 ? "+" : ""}{soles(resultado.diferencia)}</p>
            <p className="mt-1 text-xs">{dif === 0 ? "La caja cuadra" : dif < 0 ? "Falta dinero" : "Sobra dinero"}</p>
          </div>
          <table className="w-full tabular-nums">
            <thead><tr className="text-left text-xs text-tenue"><th className="py-1 font-medium">Método</th><th className="py-1 text-right font-medium">Esperado</th><th className="py-1 text-right font-medium">Contado</th><th className="py-1 text-right font-medium">Diferencia</th></tr></thead>
            <tbody>
              {(resultado.arqueos ?? []).map((a) => (
                <tr key={a.metodo_pago_id} className="border-t border-borde"><td className="py-2">{a.metodo}</td><td className="py-2 text-right">{soles(a.monto_esperado)}</td><td className="py-2 text-right">{soles(a.monto_declarado)}</td><td className="py-2 text-right">{soles(a.diferencia)}</td></tr>
              ))}
            </tbody>
          </table>
          <div className="flex justify-end"><button onClick={onCerrar} className="rounded-lg bg-marca px-3.5 py-2 text-sm font-medium text-white hover:bg-marca-oscuro">Listo</button></div>
        </div>
      </Modal>
    );
  }

  return (
    <Modal titulo={`Cerrar turno · ${turno.caja.nombre}`} descripcion={supervisa ? "Cierre declarado: ves el esperado de cada método." : "Cierre ciego: cuenta el dinero y declara lo que hay; el esperado se muestra al cerrar."} onCerrar={onCerrar}>
      {metodos.isPending ? <Cargando /> : (
        <FormularioAccion onEnviar={() => accion.mutate(undefined)} onCancelar={onCerrar} enviando={accion.isPending} error={accion.error} textoEnviar="Cerrar turno">
          <div className="space-y-3">
            {habilitados.map((m) => (
              <Campo key={m.id} etiqueta={`${m.nombre}${m.tipo === "EFECTIVO" ? " (obligatorio)" : ""}`}
                ayuda={supervisa && esperado(m.id) !== undefined ? <>Esperado: <strong>{soles(esperado(m.id))}</strong></> : m.tipo !== "EFECTIVO" ? "Vacío = conciliado con lo registrado" : undefined}>
                <input inputMode="decimal" required={m.tipo === "EFECTIVO"} placeholder={m.tipo === "EFECTIVO" ? "Efectivo contado" : "Opcional"}
                  value={montos[m.id] ?? ""} onChange={(e) => setMontos({ ...montos, [m.id]: e.target.value })} className={campo} />
              </Campo>
            ))}
          </div>
          <Campo etiqueta="Observaciones (opcional)">
            <textarea value={obs} onChange={(e) => setObs(e.target.value)} rows={2} maxLength={500} className={campo} />
          </Campo>
        </FormularioAccion>
      )}
    </Modal>
  );
}

// ---------------------------------------------------------------- Movimientos

export function NuevoMovimiento({ turno, onCerrar, tipoInicial = "INGRESO" }: { turno: Turno; onCerrar: () => void; tipoInicial?: "INGRESO" | "EGRESO" }) {
  const { id: sucursalId, cabecera, sesion } = useSucursal();
  const puedeEgreso = tienePermiso(sesion, "caja.egreso");
  const puedeIngreso = tienePermiso(sesion, "caja.ingreso");
  const [tipo, setTipo] = useState<"INGRESO" | "EGRESO">(
    (tipoInicial === "EGRESO" && puedeEgreso) || !puedeIngreso ? "EGRESO" : "INGRESO",
  );
  const [conceptoId, setConceptoId] = useState("");
  const [metodoId, setMetodoId] = useState("");
  const [monto, setMonto] = useState("");
  const [descripcion, setDescripcion] = useState("");
  const [documento, setDocumento] = useState("");

  const conceptos = useQuery({ queryKey: ["conceptos-caja"], queryFn: () => ok(api.GET("/conceptos-caja")) });
  const metodos = useQuery({ queryKey: ["metodos-pago", sucursalId], queryFn: () => ok(api.GET("/metodos-pago", { params: { header: cabecera } })) });
  // Los reembolsos van con su devolución y los descuentos con su ticket (DescuentoEnGastos)
  const delTipo = (conceptos.data?.data ?? []).filter(
    (c) => c.tipo === tipo && c.codigo !== "DEVOLUCION_CLIENTE" && c.codigo !== "DESCUENTO_CLIENTE",
  );

  const accion = useAccion(
    () => ok(api.POST("/movimientos-caja", {
      params: { header: cabecera },
      body: {
        id: uuidv7(), tipo, concepto_id: conceptoId || delTipo[0]?.id, monto: aDinero(monto), turno_caja_id: turno.id,
        metodo_pago_id: metodoId || undefined, descripcion: descripcion || undefined, documento_ref: documento || undefined,
      },
    })),
    { invalidar: INVALIDAR, exito: (m) => `${m.tipo === "INGRESO" ? "Ingreso" : "Egreso"} de ${soles(m.monto)} registrado`, alTerminar: onCerrar },
  );

  return (
    <Modal titulo={`Movimiento de caja · ${turno.caja.nombre}`} descripcion="Caja chica, gastos, retiros o pagos. Las ventas se cobran desde el POS." onCerrar={onCerrar}>
      <FormularioAccion onEnviar={() => accion.mutate(undefined)} onCancelar={onCerrar} enviando={accion.isPending} error={accion.error} textoEnviar="Registrar">
        <div className="grid grid-cols-2 gap-2" role="radiogroup" aria-label="Tipo de movimiento">
          {(["INGRESO", "EGRESO"] as const).map((t) => (
            <button key={t} type="button" role="radio" aria-checked={tipo === t} disabled={t === "EGRESO" ? !puedeEgreso : !puedeIngreso}
              onClick={() => { setTipo(t); setConceptoId(""); }}
              className={`rounded-lg border px-3 py-2 text-sm font-medium disabled:opacity-40 ${tipo === t ? (t === "INGRESO" ? "border-emerald-600 bg-emerald-50 text-emerald-800 dark:bg-emerald-950/60 dark:text-emerald-200" : "border-red-600 bg-red-50 text-red-800 dark:bg-red-950/60 dark:text-red-200") : "border-borde"}`}>
              {t === "INGRESO" ? "Ingreso" : "Egreso"}
            </button>
          ))}
        </div>
        <div className="grid gap-4 sm:grid-cols-2">
          <Campo etiqueta="Concepto">
            <select value={conceptoId || delTipo[0]?.id || ""} onChange={(e) => setConceptoId(e.target.value)} className={campo}>
              {delTipo.map((c) => <option key={c.id} value={c.id}>{c.nombre}</option>)}
            </select>
          </Campo>
          <Campo etiqueta="Método">
            <select value={metodoId} onChange={(e) => setMetodoId(e.target.value)} className={campo}>
              <option value="">Efectivo</option>
              {(metodos.data?.data ?? []).filter((m) => m.habilitado && m.tipo !== "EFECTIVO").map((m) => <option key={m.id} value={m.id}>{m.nombre}</option>)}
            </select>
          </Campo>
        </div>
        <Campo etiqueta="Monto (S/)" ayuda={tipo === "EGRESO" ? "Un egreso en efectivo no puede superar el efectivo del turno" : undefined}>
          <input inputMode="decimal" required value={monto} onChange={(e) => setMonto(e.target.value)} className={campo} placeholder="0.00" />
        </Campo>
        <Campo etiqueta="Descripción (opcional)"><input value={descripcion} onChange={(e) => setDescripcion(e.target.value)} maxLength={300} className={campo} /></Campo>
        <Campo etiqueta="N.º de comprobante (opcional)"><input value={documento} onChange={(e) => setDocumento(e.target.value)} maxLength={40} className={campo} /></Campo>
      </FormularioAccion>
    </Modal>
  );
}

const MOTIVOS_DESCUENTO = ["Cliente frecuente", "Promoción", "Producto dañado", "Redondeo"];

/**
 * Descuento a cliente: la venta queda a precio de lista (el ticket no muestra
 * descuentos) y lo rebajado sale como egreso enlazado al ticket, en el mismo
 * método con el que se cobró, para que la caja cuadre con lo recibido.
 */
export function DescuentoEnGastos({
  venta,
  onCerrar,
}: {
  venta: Pick<Venta, "id" | "numero_completo" | "total" | "pagos">;
  onCerrar: () => void;
}) {
  const { cabecera } = useSucursal();
  const [monto, setMonto] = useState("");
  const [motivo, setMotivo] = useState("");
  const conceptos = useQuery({ queryKey: ["conceptos-caja"], queryFn: () => ok(api.GET("/conceptos-caja")) });
  const previos = useQuery({
    queryKey: ["movimientos", "venta", venta.id],
    queryFn: () => ok(api.GET("/movimientos-caja", { params: { header: cabecera, query: { venta_id: venta.id } } })),
  });
  const concepto = conceptos.data?.data.find((c) => c.codigo === "DESCUENTO_CLIENTE");
  // El método con el que más se cobró: ahí "falta" la plata del descuento
  const metodo = [...venta.pagos].sort((a, b) => Number(b.monto) - Number(a.monto))[0];
  const yaDescontado = (previos.data?.data ?? []).filter((m) => m.estado === "REGISTRADO").reduce((s, m) => s + Number(m.monto), 0);
  const disponible = Math.max(0, Number(venta.total) - yaDescontado);

  const accion = useAccion(
    () => ok(api.POST("/movimientos-caja", {
      params: { header: cabecera },
      body: {
        id: uuidv7(), tipo: "EGRESO", concepto_id: concepto!.id, monto: aDinero(monto), venta_id: venta.id,
        metodo_pago_id: metodo?.metodo_pago_id, descripcion: motivo.trim() || undefined,
      },
    })),
    { invalidar: [...INVALIDAR, "ventas"], exito: (m) => `Descuento de ${soles(m.monto)} registrado en Gastos`, alTerminar: onCerrar },
  );

  return (
    <Modal
      titulo={`Descuento en ticket ${venta.numero_completo}`}
      descripcion="El ticket queda con su precio de lista; el descuento se registra en Gastos enlazado a esta venta."
      onCerrar={onCerrar}
    >
      {conceptos.isPending || previos.isPending ? (
        <Cargando />
      ) : !concepto ? (
        <p className="text-sm text-red-600">Falta el concepto de caja «Descuento a cliente». Aplica la migración 017.</p>
      ) : (
        <FormularioAccion onEnviar={() => accion.mutate(undefined)} onCancelar={onCerrar} enviando={accion.isPending} error={accion.error} textoEnviar="Registrar descuento">
          <div className="grid grid-cols-2 gap-3 rounded-lg bg-superficie-alt px-3 py-2.5 text-sm">
            <div><p className="text-xs text-tenue">Total del ticket</p><p className="font-semibold tabular-nums">{soles(venta.total)}</p></div>
            <div><p className="text-xs text-tenue">Sale de</p><p className="font-semibold">{metodo?.metodo ?? "Efectivo"}</p></div>
            {yaDescontado > 0 && (
              <div className="col-span-2 text-xs text-amber-700 dark:text-amber-300">Ya se descontó {soles(yaDescontado)}; quedan {soles(disponible)}.</div>
            )}
          </div>
          <Campo etiqueta="Monto del descuento (S/)">
            <input inputMode="decimal" required autoFocus value={monto} onChange={(e) => setMonto(e.target.value)} className={campo} placeholder="0.00" />
          </Campo>
          <Campo etiqueta="Motivo">
            <input required minLength={3} maxLength={300} value={motivo} onChange={(e) => setMotivo(e.target.value)} className={campo} placeholder="Ej.: Cliente frecuente" />
            <div className="mt-2 flex flex-wrap gap-1.5">
              {MOTIVOS_DESCUENTO.map((m) => (
                <button key={m} type="button" onClick={() => setMotivo(m)}
                  className={`rounded-full px-2.5 py-1 text-xs transition-colors ${motivo === m ? "bg-marca text-white" : "bg-superficie-alt text-tenue hover:text-tinta"}`}>
                  {m}
                </button>
              ))}
            </div>
          </Campo>
        </FormularioAccion>
      )}
    </Modal>
  );
}

export function AnularMovimiento({ movimiento, onCerrar }: { movimiento: Movimiento; onCerrar: () => void }) {
  const { cabecera } = useSucursal();
  const [motivo, setMotivo] = useState("");
  const accion = useAccion(
    () => ok(api.POST("/movimientos-caja/{id}/anular", { params: { path: { id: movimiento.id }, header: cabecera }, body: { motivo } })),
    { invalidar: INVALIDAR, exito: "Movimiento anulado", alTerminar: onCerrar },
  );
  return (
    <Modal titulo="Anular movimiento" descripcion={`${movimiento.concepto.nombre} · ${soles(movimiento.monto)}`} onCerrar={onCerrar}>
      <FormularioAccion onEnviar={() => accion.mutate(undefined)} onCancelar={onCerrar} enviando={accion.isPending} error={accion.error} textoEnviar="Anular" peligro>
        <Campo etiqueta="Motivo" ayuda="Solo se anulan movimientos manuales de un turno abierto">
          <input required minLength={3} value={motivo} onChange={(e) => setMotivo(e.target.value)} className={campo} />
        </Campo>
      </FormularioAccion>
    </Modal>
  );
}

// ---------------------------------------------------------------- Cajas

export function FormCaja({ caja, onCerrar }: { caja?: Caja; onCerrar: () => void }) {
  const { cabecera } = useSucursal();
  const [codigo, setCodigo] = useState(caja?.codigo ?? "");
  const [nombre, setNombre] = useState(caja?.nombre ?? "");
  const [activo, setActivo] = useState(caja?.activo ?? true);
  const accion = useAccion(
    () => caja
      ? ok(api.PATCH("/cajas/{id}", { params: { path: { id: caja.id }, header: cabecera }, body: { codigo, nombre, activo } }))
      : ok(api.POST("/cajas", { params: { header: cabecera }, body: { codigo, nombre, activo } })),
    { invalidar: INVALIDAR, exito: caja ? "Caja actualizada" : "Caja creada", alTerminar: onCerrar },
  );
  return (
    <Modal titulo={caja ? `Editar ${caja.nombre}` : "Nueva caja"} onCerrar={onCerrar}>
      <FormularioAccion onEnviar={() => accion.mutate(undefined)} onCancelar={onCerrar} enviando={accion.isPending} error={accion.error} textoEnviar="Guardar">
        <div className="grid gap-4 sm:grid-cols-3">
          <Campo etiqueta="Código" ayuda="Ej.: C2">
            <input required pattern="[A-Z0-9]{1,10}" value={codigo} onChange={(e) => setCodigo(e.target.value.toUpperCase())} className={campo} />
          </Campo>
          <Campo etiqueta="Nombre" className="sm:col-span-2">
            <input required minLength={2} maxLength={60} value={nombre} onChange={(e) => setNombre(e.target.value)} className={campo} />
          </Campo>
        </div>
        <label className="flex items-center gap-2 text-sm">
          <input type="checkbox" checked={activo} onChange={(e) => setActivo(e.target.checked)} className="size-4 accent-marca" /> Activa
          {caja?.turno_abierto && <Insignia tono="ambar">Tiene turno abierto</Insignia>}
        </label>
      </FormularioAccion>
    </Modal>
  );
}
