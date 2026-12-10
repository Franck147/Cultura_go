"use client";

import { useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { ArrowDownUp, CalendarCheck, CalendarX, Download, EyeOff, FileText, Lock, Pencil, Plus, Unlock } from "lucide-react";
import { api, ok, ErrorApi } from "@/lib/api/cliente";
import type { components } from "@/lib/api/esquema";
import { AbrirJornada, AbrirTurno, AnularMovimiento, CerrarJornada, CerrarTurno, FormCaja, NuevoMovimiento } from "./acciones";
import { ReporteCierre } from "./reporte-cierre";
import { usePaginado, useSucursal } from "@/lib/hooks";
import { tienePermiso } from "@/lib/sesion";
import { duracion, fecha, fechaHora, soles } from "@/lib/formato";
import { PaginaAnimada, PestanasAnimadas } from "@/components/animacion";
import { Boton, Esqueleto, EsqueletoTabla, Encabezado, Insignia, Kpi, MensajeError, Tarjeta, Vacio, estiloCampo, estiloTabla } from "@/components/ui";

const PESTANAS = [
  { id: "turnos", etiqueta: "Cajas y turnos" },
  { id: "jornadas", etiqueta: "Jornadas" },
  { id: "movimientos", etiqueta: "Movimientos" },
] as const;

type Pestana = (typeof PESTANAS)[number]["id"];
type Caja = components["schemas"]["Caja"];
type Turno = components["schemas"]["Turno"];
type Movimiento = components["schemas"]["MovimientoCaja"];
type Dialogo =
  | { tipo: "abrir-jornada" } | { tipo: "cerrar-jornada" } | { tipo: "caja"; caja?: Caja }
  | { tipo: "abrir-turno"; caja: Caja } | { tipo: "cerrar-turno"; turno: Turno } | { tipo: "movimiento"; turno: Turno }
  | { tipo: "anular"; movimiento: Movimiento };

const botonChico = "inline-flex items-center gap-1.5 rounded-md border border-borde px-2.5 py-1.5 text-xs font-medium hover:bg-superficie-alt";

export default function PaginaCaja() {
  const { id, cabecera, sesion } = useSucursal();
  const puede = (p: string) => tienePermiso(sesion, p);
  const [pestana, setPestana] = useState<Pestana>("turnos");
  const [dialogo, setDialogo] = useState<Dialogo | null>(null);
  const cerrar = () => setDialogo(null);
  const jornada = useQuery({
    queryKey: ["jornada-actual", id],
    queryFn: async () => {
      try {
        return await ok(api.GET("/jornadas/actual", { params: { header: cabecera } }));
      } catch (e) {
        if (e instanceof ErrorApi && e.status === 404) return null;
        throw e;
      }
    },
  });
  const kpis = useQuery({
    queryKey: ["cajas-kpis", id],
    queryFn: () => ok(api.GET("/cajas/kpis", { params: { header: cabecera } })),
  });
  const cajas = useQuery({
    queryKey: ["cajas", id],
    queryFn: () => ok(api.GET("/cajas", { params: { header: cabecera } })),
  });
  // Una sola caja por sucursal: con una activa ya no se ofrece crear otra.
  const tieneCajaActiva = (cajas.data?.data ?? []).some((c) => c.activo);
  // El cajero solo ve el efectivo del día; el resto de indicadores es de administración.
  const veFinanzas = puede("reportes.financieros");

  return (
    <PaginaAnimada>
      <Encabezado titulo="Caja" descripcion="Cajas registradoras, jornadas, turnos con arqueo y movimientos de efectivo" acciones={<>
        {puede("cajas.gestionar") && cajas.data && !tieneCajaActiva && <Boton variante="secundario" onClick={() => setDialogo({ tipo: "caja" })}><Plus className="size-4" /> Nueva caja</Boton>}
        {jornada.data === null && puede("jornadas.abrir") && <Boton onClick={() => setDialogo({ tipo: "abrir-jornada" })}><CalendarCheck className="size-4" /> Abrir jornada</Boton>}
        {jornada.data && puede("jornadas.cerrar") && <Boton variante="secundario" onClick={() => setDialogo({ tipo: "cerrar-jornada" })}><CalendarX className="size-4" /> Cerrar jornada</Boton>}
      </>} />
      {jornada.data !== undefined && (
        <p className={`mb-4 rounded-lg px-4 py-2.5 text-sm ${jornada.data ? "bg-emerald-50 text-emerald-900 dark:bg-emerald-950/50 dark:text-emerald-200" : "bg-amber-50 text-amber-900 dark:bg-amber-950/50 dark:text-amber-200"}`}>
          {jornada.data ? <>Jornada del {fecha(jornada.data.fecha_operacion)} abierta por {jornada.data.abierta_por.nombre} desde {fechaHora(jornada.data.abierta_en)}</> : "No hay jornada abierta: ábrela para poder abrir turnos y vender."}
        </p>
      )}
      <div className="mb-6 grid gap-4 sm:grid-cols-2 xl:grid-cols-4">
        {veFinanzas && <Kpi etiqueta="Cajas activas" valor={kpis.data?.cajas_totales ?? "…"} />}
        {veFinanzas && <Kpi etiqueta="Aperturas de hoy" valor={kpis.data?.aperturas_hoy ?? "…"} />}
        <Kpi etiqueta="Efectivo de hoy" valor={kpis.data ? soles(kpis.data.efectivo_hoy) : "…"} detalle="Cobros en efectivo + ingresos − egresos" />
        {veFinanzas && <Kpi etiqueta="Efectivo del mes" valor={kpis.data ? soles(kpis.data.efectivo_mes) : "…"} />}
      </div>

      <PestanasAnimadas pestanas={PESTANAS} activa={pestana} onCambiar={setPestana} idGrupo="caja" />

      {pestana === "turnos" && <CajasYTurnos onDialogo={setDialogo} />}
      {pestana === "jornadas" && <Jornadas />}
      {pestana === "movimientos" && <Movimientos onAnular={(movimiento) => setDialogo({ tipo: "anular", movimiento })} />}

      {dialogo?.tipo === "abrir-jornada" && <AbrirJornada onCerrar={cerrar} />}
      {dialogo?.tipo === "cerrar-jornada" && jornada.data && <CerrarJornada jornada={jornada.data} onCerrar={cerrar} />}
      {dialogo?.tipo === "caja" && <FormCaja caja={dialogo.caja} onCerrar={cerrar} />}
      {dialogo?.tipo === "abrir-turno" && <AbrirTurno caja={dialogo.caja} onCerrar={cerrar} />}
      {dialogo?.tipo === "cerrar-turno" && <CerrarTurno turno={dialogo.turno} onCerrar={cerrar} />}
      {dialogo?.tipo === "movimiento" && <NuevoMovimiento turno={dialogo.turno} onCerrar={cerrar} />}
      {dialogo?.tipo === "anular" && <AnularMovimiento movimiento={dialogo.movimiento} onCerrar={cerrar} />}
    </PaginaAnimada>
  );
}

function Diferencia({ valor }: { valor?: string }) {
  if (valor === undefined) return <span className="text-tenue">—</span>;
  const n = Number(valor);
  return <span className={`tabular-nums font-medium ${n < 0 ? "text-red-700 dark:text-red-400" : n > 0 ? "text-amber-700 dark:text-amber-400" : "text-emerald-700 dark:text-emerald-400"}`}>{n > 0 ? "+" : ""}{soles(valor)}</span>;
}

function CajasYTurnos({ onDialogo }: { onDialogo: (d: Dialogo) => void }) {
  const { id, cabecera, sesion } = useSucursal();
  const [estado, setEstado] = useState<"" | "ABIERTO" | "CERRADO">("");
  const [cajaId, setCajaId] = useState("");
  const [desde, setDesde] = useState("");
  const [hasta, setHasta] = useState("");
  const [reporte, setReporte] = useState<Turno | null>(null);
  const cajas = useQuery({
    queryKey: ["cajas", id],
    queryFn: () => ok(api.GET("/cajas", { params: { header: cabecera } })),
  });
  const cajaFiltro = (cajas.data?.data ?? []).some((c) => c.id === cajaId) ? cajaId : "";
  const turnos = usePaginado(["turnos", id, estado, cajaFiltro, desde, hasta], (cursor) =>
    ok(api.GET("/turnos", { params: { header: cabecera, query: {
      estado: estado || undefined, caja_id: cajaFiltro || undefined, desde: desde || undefined, hasta: hasta || undefined, limit: 50, cursor,
    } } })),
  );
  const cerrados = turnos.filas.filter((t) => t.estado === "CERRADO");
  const total = (k: "monto_inicial" | "monto_esperado" | "monto_final" | "diferencia") => cerrados.reduce((s, t) => s + Number(t[k] ?? 0), 0);

  function exportarCsv() {
    const filas = [["Caja", "Cajero", "Apertura", "Cierre", "Tipo de cierre", "Inicial", "Esperado", "Contado", "Diferencia"]];
    for (const t of turnos.filas) {
      filas.push([t.caja.nombre, t.abierto_por.nombre, fechaHora(t.abierto_en), t.cerrado_en ? fechaHora(t.cerrado_en) : "",
        t.tipo_cierre ?? "", t.monto_inicial ?? "", t.monto_esperado ?? "", t.monto_final ?? "", t.diferencia ?? ""]);
    }
    const csv = filas.map((f) => f.map((c) => '"' + String(c).replaceAll('"', '""') + '"').join(",")).join("\r\n");
    const url = URL.createObjectURL(new Blob(["\uFEFF" + csv], { type: "text/csv;charset=utf-8" }));
    const a = Object.assign(document.createElement("a"), { href: url, download: "cierres-caja" + (desde ? "-" + desde : "") + (hasta ? "-" + hasta : "") + ".csv" });
    a.click();
    URL.revokeObjectURL(url);
  }
  const supervisa = tienePermiso(sesion, "jornadas.cerrar");
  const puede = (p: string) => tienePermiso(sesion, p);

  return (
    <div className="space-y-6">
      <div className="grid gap-4 md:grid-cols-2 xl:grid-cols-3">
        {cajas.isPending ? [0, 1, 2].map((i) => <Esqueleto key={i} className="h-40 rounded-xl" />) : cajas.error ? <MensajeError error={cajas.error} /> : cajas.data.data.map((c) => (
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
            <div className="mt-4 flex flex-wrap gap-2 border-t border-borde pt-3">
              {c.activo && !c.turno_abierto && puede("turnos.abrir") && <button className={botonChico} onClick={() => onDialogo({ tipo: "abrir-turno", caja: c })}><Unlock className="size-3.5" /> Abrir turno</button>}
              {c.turno_abierto && (puede("caja.ingreso") || puede("caja.egreso")) && <button className={botonChico} onClick={() => onDialogo({ tipo: "movimiento", turno: c.turno_abierto! })}><ArrowDownUp className="size-3.5" /> Ingreso / egreso</button>}
              {c.turno_abierto && puede("turnos.cerrar") && <button className={botonChico} onClick={() => onDialogo({ tipo: "cerrar-turno", turno: c.turno_abierto! })}><Lock className="size-3.5" /> Cerrar turno</button>}
              {puede("cajas.gestionar") && <button className={`${botonChico} ml-auto`} onClick={() => onDialogo({ tipo: "caja", caja: c })} aria-label={`Editar ${c.nombre}`}><Pencil className="size-3.5" /></button>}
            </div>
          </div>
        ))}
      </div>

      <Tarjeta titulo="Turnos y cierres de caja" acciones={
        <div className="flex flex-wrap items-center gap-2 text-sm">
          <select aria-label="Caja" value={cajaId} onChange={(e) => setCajaId(e.target.value)} className={estiloCampo}>
            <option value="">Todas las cajas</option>
            {(cajas.data?.data ?? []).map((c) => <option key={c.id} value={c.id}>{c.nombre}</option>)}
          </select>
          <select aria-label="Estado del turno" value={estado} onChange={(e) => setEstado(e.target.value as typeof estado)} className={estiloCampo}>
            <option value="">Todos</option><option value="ABIERTO">Abiertos</option><option value="CERRADO">Cerrados</option>
          </select>
          <input type="date" aria-label="Desde" value={desde} max={hasta || undefined} onChange={(e) => setDesde(e.target.value)} className={estiloCampo} />
          <input type="date" aria-label="Hasta" value={hasta} min={desde || undefined} onChange={(e) => setHasta(e.target.value)} className={estiloCampo} />
          <Boton variante="secundario" onClick={exportarCsv} disabled={turnos.filas.length === 0}><Download className="size-4" /> CSV</Boton>
        </div>
      }>
        {!supervisa && <p className="mb-4 text-xs text-tenue">Cierre ciego: el esperado de los turnos abiertos solo lo ven los supervisores.</p>}
        {turnos.isPending ? <EsqueletoTabla /> : turnos.error ? <MensajeError error={turnos.error} /> : turnos.filas.length === 0 ? <Vacio texto="Sin turnos" /> : (
          <div className={estiloTabla.contenedor}>
            <table className={estiloTabla.tabla}>
              <thead><tr>
                <th className={estiloTabla.th}>Caja</th><th className={estiloTabla.th}>Cajero</th><th className={estiloTabla.th}>Apertura</th><th className={estiloTabla.th}>Cierre</th>
                <th className={`${estiloTabla.th} text-right`}>Inicial</th><th className={`${estiloTabla.th} text-right`}>Esperado</th><th className={`${estiloTabla.th} text-right`}>Contado</th><th className={`${estiloTabla.th} text-right`}>Diferencia</th>
                <th className={estiloTabla.th}><span className="sr-only">Reporte</span></th>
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
                    <td className={estiloTabla.td}>
                      {(t.estado === "CERRADO" || supervisa) && (
                        <button className={botonChico} onClick={() => setReporte(t)}><FileText className="size-3.5" /> Reporte</button>
                      )}
                    </td>
                  </tr>
                ))}
              </tbody>
              {cerrados.length > 0 && (
                <tfoot>
                  <tr className="border-t-2 border-borde font-semibold">
                    <td className={estiloTabla.td} colSpan={4}>Total de {cerrados.length} {cerrados.length === 1 ? "cierre" : "cierres"}</td>
                    <td className={`${estiloTabla.td} text-right tabular-nums`}>{soles(total("monto_inicial"))}</td>
                    <td className={`${estiloTabla.td} text-right tabular-nums`}>{soles(total("monto_esperado"))}</td>
                    <td className={`${estiloTabla.td} text-right tabular-nums`}>{soles(total("monto_final"))}</td>
                    <td className={`${estiloTabla.td} text-right`}><Diferencia valor={total("diferencia").toFixed(2)} /></td>
                    <td />
                  </tr>
                </tfoot>
              )}
            </table>
            {turnos.hasNextPage && <div className="flex justify-center p-4"><Boton variante="secundario" onClick={() => turnos.fetchNextPage()}>Cargar más</Boton></div>}
          </div>
        )}
      </Tarjeta>
      {reporte && <ReporteCierre turno={reporte} onCerrar={() => setReporte(null)} />}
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
      {jornadas.isPending ? <EsqueletoTabla /> : jornadas.error ? <MensajeError error={jornadas.error} /> : jornadas.filas.length === 0 ? <Vacio texto="Sin jornadas" /> : (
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

function Movimientos({ onAnular }: { onAnular: (m: Movimiento) => void }) {
  const { id, cabecera, sesion } = useSucursal();
  const puedeAnular = tienePermiso(sesion, "caja.anular_movimiento");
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
      {movs.isPending ? <EsqueletoTabla /> : movs.error ? <MensajeError error={movs.error} /> : movs.filas.length === 0 ? <Vacio texto="Sin movimientos" /> : (
        <div className={estiloTabla.contenedor}>
          <table className={estiloTabla.tabla}>
            <thead><tr>
              <th className={estiloTabla.th}>Fecha</th><th className={estiloTabla.th}>Concepto</th><th className={estiloTabla.th}>Detalle</th><th className={estiloTabla.th}>Método</th>
              <th className={estiloTabla.th}>Usuario</th><th className={`${estiloTabla.th} text-right`}>Monto</th><th className={estiloTabla.th}>Estado</th>{puedeAnular && <th className={estiloTabla.th}><span className="sr-only">Acciones</span></th>}
            </tr></thead>
            <tbody>
              {movs.filas.map((m) => (
                <tr key={m.id} className={`${estiloTabla.fila} ${m.estado === "ANULADO" ? "opacity-60" : ""}`}>
                  <td className={estiloTabla.td}>{fechaHora(m.fecha)}</td>
                  <td className={estiloTabla.td}>{m.concepto.nombre}</td>
                  <td className={estiloTabla.td}>{m.descripcion ?? "—"}{m.documento_ref && <span className="text-xs text-tenue"> · {m.documento_ref}</span>}{m.venta_numero && <span className="ml-1 font-mono text-xs text-marca">· Ticket {m.venta_numero}</span>}</td>
                  <td className={estiloTabla.td}>{m.metodo_pago.nombre}</td>
                  <td className={estiloTabla.td}>{m.usuario.nombre}</td>
                  <td className={`${estiloTabla.td} text-right tabular-nums font-medium ${m.tipo === "EGRESO" ? "text-red-700 dark:text-red-400" : "text-emerald-700 dark:text-emerald-400"}`}>{m.tipo === "EGRESO" ? "− " : "+ "}{soles(m.monto)}</td>
                  <td className={estiloTabla.td} title={m.motivo_anulacion ?? undefined}>{m.estado === "ANULADO" ? <Insignia tono="rojo">Anulado</Insignia> : <Insignia tono="verde">Registrado</Insignia>}</td>
                  {puedeAnular && <td className={estiloTabla.td}>{m.estado === "REGISTRADO" && !m.concepto.nombre.startsWith("Devolución") && <button className="text-xs font-medium text-red-700 dark:text-red-400 hover:underline" onClick={() => onAnular(m)}>Anular</button>}</td>}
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
