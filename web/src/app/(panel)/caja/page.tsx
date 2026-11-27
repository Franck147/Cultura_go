"use client";

import { useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { EyeOff } from "lucide-react";
import { api, ok } from "@/lib/api/cliente";
import { usePaginado, useSucursal } from "@/lib/hooks";
import { tienePermiso } from "@/lib/sesion";
import { duracion, fecha, fechaHora, soles } from "@/lib/formato";
import { Boton, Cargando, Encabezado, Insignia, Kpi, MensajeError, Tarjeta, Vacio, estiloCampo, estiloTabla } from "@/components/ui";

const PESTANAS = [
  { id: "turnos", etiqueta: "Cajas y turnos" },
  { id: "jornadas", etiqueta: "Jornadas" },
  { id: "movimientos", etiqueta: "Movimientos" },
] as const;

type Pestana = (typeof PESTANAS)[number]["id"];

export default function PaginaCaja() {
  const { id, cabecera } = useSucursal();
  const [pestana, setPestana] = useState<Pestana>("turnos");
  const kpis = useQuery({
    queryKey: ["cajas-kpis", id],
    queryFn: () => ok(api.GET("/cajas/kpis", { params: { header: cabecera } })),
  });

  return (
    <>
      <Encabezado titulo="Caja" descripcion="Cajas registradoras, jornadas, turnos con arqueo y movimientos de efectivo" />
      <div className="mb-6 grid gap-4 sm:grid-cols-2 xl:grid-cols-4">
        <Kpi etiqueta="Cajas activas" valor={kpis.data?.cajas_totales ?? "…"} />
        <Kpi etiqueta="Aperturas de hoy" valor={kpis.data?.aperturas_hoy ?? "…"} />
        <Kpi etiqueta="Efectivo de hoy" valor={kpis.data ? soles(kpis.data.efectivo_hoy) : "…"} detalle="Cobros en efectivo + ingresos − egresos" />
        <Kpi etiqueta="Efectivo del mes" valor={kpis.data ? soles(kpis.data.efectivo_mes) : "…"} />
      </div>

      <div className="mb-4 flex gap-1 border-b border-borde" role="tablist">
        {PESTANAS.map((p) => (
          <button key={p.id} role="tab" aria-selected={pestana === p.id} onClick={() => setPestana(p.id)}
            className={`-mb-px border-b-2 px-4 py-2 text-sm font-medium ${pestana === p.id ? "border-marca text-marca" : "border-transparent text-tenue hover:text-tinta"}`}>
            {p.etiqueta}
          </button>
        ))}
      </div>

      {pestana === "turnos" && <CajasYTurnos />}
      {pestana === "jornadas" && <Jornadas />}
      {pestana === "movimientos" && <Movimientos />}
    </>
  );
}

function Diferencia({ valor }: { valor?: string }) {
  if (valor === undefined) return <span className="text-tenue">—</span>;
  const n = Number(valor);
  return <span className={`tabular-nums font-medium ${n < 0 ? "text-red-700" : n > 0 ? "text-amber-700" : "text-emerald-700"}`}>{n > 0 ? "+" : ""}{soles(valor)}</span>;
}

function CajasYTurnos() {
  const { id, cabecera, sesion } = useSucursal();
  const [estado, setEstado] = useState<"" | "ABIERTO" | "CERRADO">("");
  const cajas = useQuery({
    queryKey: ["cajas", id],
    queryFn: () => ok(api.GET("/cajas", { params: { header: cabecera } })),
  });
  const turnos = usePaginado(["turnos", id, estado], (cursor) =>
    ok(api.GET("/turnos", { params: { header: cabecera, query: { estado: estado || undefined, limit: 20, cursor } } })),
  );
  const supervisa = tienePermiso(sesion, "jornadas.cerrar");

  return (
    <div className="space-y-6">
      <div className="grid gap-4 md:grid-cols-2 xl:grid-cols-3">
        {cajas.isPending ? <Cargando /> : cajas.error ? <MensajeError error={cajas.error} /> : cajas.data.data.map((c) => (
          <div key={c.id} className="rounded-xl border border-borde bg-superficie p-5 shadow-sm">
            <div className="flex items-center justify-between">
              <div>
                <p className="font-semibold">{c.nombre}</p>
                <p className="font-mono text-xs text-tenue">{c.codigo}</p>
              </div>
              {!c.activo ? <Insignia>Inactiva</Insignia> : c.turno_abierto ? <Insignia tono="verde">Turno abierto</Insignia> : <Insignia tono="ambar">Cerrada</Insignia>}
            </div>
            {c.turno_abierto && (
              <dl className="mt-4 grid grid-cols-2 gap-3 text-sm">
                <div><dt className="text-xs text-tenue">Cajero</dt><dd>{c.turno_abierto.abierto_por.nombre}</dd></div>
                <div><dt className="text-xs text-tenue">Desde</dt><dd>{fechaHora(c.turno_abierto.abierto_en)}</dd></div>
                <div><dt className="text-xs text-tenue">Monto inicial</dt><dd className="tabular-nums">{soles(c.turno_abierto.monto_inicial)}</dd></div>
                <div>
                  <dt className="text-xs text-tenue">Efectivo esperado</dt>
                  <dd className="tabular-nums">{c.turno_abierto.monto_esperado ? soles(c.turno_abierto.monto_esperado) : <span className="inline-flex items-center gap-1 text-tenue"><EyeOff className="size-3.5" /> Cierre ciego</span>}</dd>
                </div>
              </dl>
            )}
          </div>
        ))}
      </div>

      <Tarjeta titulo="Turnos" acciones={
        <select aria-label="Estado del turno" value={estado} onChange={(e) => setEstado(e.target.value as typeof estado)} className={estiloCampo}>
          <option value="">Todos</option><option value="ABIERTO">Abiertos</option><option value="CERRADO">Cerrados</option>
        </select>
      }>
        {!supervisa && <p className="mb-4 text-xs text-tenue">Cierre ciego: el esperado de los turnos abiertos solo lo ven los supervisores.</p>}
        {turnos.isPending ? <Cargando /> : turnos.error ? <MensajeError error={turnos.error} /> : turnos.filas.length === 0 ? <Vacio texto="Sin turnos" /> : (
          <div className={estiloTabla.contenedor}>
            <table className={estiloTabla.tabla}>
              <thead><tr>
                <th className={estiloTabla.th}>Caja</th><th className={estiloTabla.th}>Cajero</th><th className={estiloTabla.th}>Apertura</th><th className={estiloTabla.th}>Cierre</th>
                <th className={`${estiloTabla.th} text-right`}>Inicial</th><th className={`${estiloTabla.th} text-right`}>Esperado</th><th className={`${estiloTabla.th} text-right`}>Contado</th><th className={`${estiloTabla.th} text-right`}>Diferencia</th>
              </tr></thead>
              <tbody>
                {turnos.filas.map((t) => (
                  <tr key={t.id} className={estiloTabla.fila}>
                    <td className={estiloTabla.td}>{t.caja.nombre} {t.estado === "ABIERTO" && <Insignia tono="verde">Abierto</Insignia>}</td>
                    <td className={estiloTabla.td}>{t.abierto_por.nombre}</td>
                    <td className={estiloTabla.td}>{fechaHora(t.abierto_en)}</td>
                    <td className={estiloTabla.td}>{t.cerrado_en ? <>{fechaHora(t.cerrado_en)} {t.tipo_cierre === "CIEGO" && <span className="text-xs text-tenue">· ciego</span>}</> : "—"}</td>
                    <td className={`${estiloTabla.td} text-right tabular-nums`}>{soles(t.monto_inicial)}</td>
                    <td className={`${estiloTabla.td} text-right tabular-nums`}>{soles(t.monto_esperado)}</td>
                    <td className={`${estiloTabla.td} text-right tabular-nums`}>{soles(t.monto_final)}</td>
                    <td className={`${estiloTabla.td} text-right`}><Diferencia valor={t.diferencia} /></td>
                  </tr>
                ))}
              </tbody>
            </table>
            {turnos.hasNextPage && <div className="flex justify-center p-4"><Boton variante="secundario" onClick={() => turnos.fetchNextPage()}>Cargar más</Boton></div>}
          </div>
        )}
      </Tarjeta>
    </div>
  );
}

function Jornadas() {
  const { id, cabecera } = useSucursal();
  const jornadas = usePaginado(["jornadas", id], (cursor) =>
    ok(api.GET("/jornadas", { params: { header: cabecera, query: { limit: 20, cursor } } })),
  );
  return (
    <Tarjeta titulo="Jornadas de la sucursal">
      {jornadas.isPending ? <Cargando /> : jornadas.error ? <MensajeError error={jornadas.error} /> : jornadas.filas.length === 0 ? <Vacio texto="Sin jornadas" /> : (
        <div className={estiloTabla.contenedor}>
          <table className={estiloTabla.tabla}>
            <thead><tr>
              <th className={estiloTabla.th}>Día</th><th className={estiloTabla.th}>Estado</th><th className={estiloTabla.th}>Abierta por</th><th className={estiloTabla.th}>Duración</th>
              <th className={`${estiloTabla.th} text-right`}>Ventas</th><th className={`${estiloTabla.th} text-right`}>Total vendido</th><th className={`${estiloTabla.th} text-right`}>Ingresos</th><th className={`${estiloTabla.th} text-right`}>Egresos</th>
            </tr></thead>
            <tbody>
              {jornadas.filas.map((j) => (
                <tr key={j.id} className={estiloTabla.fila}>
                  <td className={estiloTabla.td}>{fecha(j.fecha_operacion)}</td>
                  <td className={estiloTabla.td}>{j.estado === "ABIERTA" ? <Insignia tono="verde">Abierta</Insignia> : <Insignia>Cerrada</Insignia>}</td>
                  <td className={estiloTabla.td}>{j.abierta_por.nombre}<p className="text-xs text-tenue">{fechaHora(j.abierta_en)}</p></td>
                  <td className={estiloTabla.td}>{duracion(j.duracion_segundos)}</td>
                  <td className={`${estiloTabla.td} text-right tabular-nums`}>{j.cantidad_ventas}</td>
                  <td className={`${estiloTabla.td} text-right tabular-nums font-medium`}>{soles(j.total_ventas)}</td>
                  <td className={`${estiloTabla.td} text-right tabular-nums`}>{soles(j.total_ingresos)}</td>
                  <td className={`${estiloTabla.td} text-right tabular-nums`}>{soles(j.total_egresos)}</td>
                </tr>
              ))}
            </tbody>
          </table>
          {jornadas.hasNextPage && <div className="flex justify-center p-4"><Boton variante="secundario" onClick={() => jornadas.fetchNextPage()}>Cargar más</Boton></div>}
        </div>
      )}
    </Tarjeta>
  );
}

function Movimientos() {
  const { id, cabecera } = useSucursal();
  const [tipo, setTipo] = useState<"" | "INGRESO" | "EGRESO">("");
  const movs = usePaginado(["movimientos", id, tipo], (cursor) =>
    ok(api.GET("/movimientos-caja", { params: { header: cabecera, query: { tipo: tipo || undefined, limit: 25, cursor } } })),
  );
  return (
    <Tarjeta titulo="Movimientos de caja" acciones={
      <select aria-label="Tipo de movimiento" value={tipo} onChange={(e) => setTipo(e.target.value as typeof tipo)} className={estiloCampo}>
        <option value="">Todos</option><option value="INGRESO">Ingresos</option><option value="EGRESO">Egresos</option>
      </select>
    }>
      {movs.isPending ? <Cargando /> : movs.error ? <MensajeError error={movs.error} /> : movs.filas.length === 0 ? <Vacio texto="Sin movimientos" /> : (
        <div className={estiloTabla.contenedor}>
          <table className={estiloTabla.tabla}>
            <thead><tr>
              <th className={estiloTabla.th}>Fecha</th><th className={estiloTabla.th}>Concepto</th><th className={estiloTabla.th}>Detalle</th><th className={estiloTabla.th}>Método</th>
              <th className={estiloTabla.th}>Usuario</th><th className={`${estiloTabla.th} text-right`}>Monto</th><th className={estiloTabla.th}>Estado</th>
            </tr></thead>
            <tbody>
              {movs.filas.map((m) => (
                <tr key={m.id} className={`${estiloTabla.fila} ${m.estado === "ANULADO" ? "opacity-60" : ""}`}>
                  <td className={estiloTabla.td}>{fechaHora(m.fecha)}</td>
                  <td className={estiloTabla.td}>{m.concepto.nombre}</td>
                  <td className={estiloTabla.td}>{m.descripcion ?? "—"}{m.documento_ref && <span className="text-xs text-tenue"> · {m.documento_ref}</span>}</td>
                  <td className={estiloTabla.td}>{m.metodo_pago.nombre}</td>
                  <td className={estiloTabla.td}>{m.usuario.nombre}</td>
                  <td className={`${estiloTabla.td} text-right tabular-nums font-medium ${m.tipo === "EGRESO" ? "text-red-700" : "text-emerald-700"}`}>{m.tipo === "EGRESO" ? "− " : "+ "}{soles(m.monto)}</td>
                  <td className={estiloTabla.td}>{m.estado === "ANULADO" ? <Insignia tono="rojo">Anulado</Insignia> : <Insignia tono="verde">Registrado</Insignia>}</td>
                </tr>
              ))}
            </tbody>
          </table>
          {movs.hasNextPage && <div className="flex justify-center p-4"><Boton variante="secundario" onClick={() => movs.fetchNextPage()}>Cargar más</Boton></div>}
        </div>
      )}
    </Tarjeta>
  );
}
