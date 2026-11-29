"use client";

import { useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { ArrowDownUp, CalendarCheck, CalendarX, EyeOff, Lock, Pencil, Plus, Unlock } from "lucide-react";
import { api, ok, ErrorApi } from "@/lib/api/cliente";
import type { components } from "@/lib/api/esquema";
import { AbrirJornada, AbrirTurno, AnularMovimiento, CerrarJornada, CerrarTurno, FormCaja, NuevoMovimiento } from "./acciones";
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

  return (
    <PaginaAnimada>
      <Encabezado titulo="Caja" descripcion="Cajas registradoras, jornadas, turnos con arqueo y movimientos de efectivo" acciones={<>
        {puede("cajas.gestionar") && <Boton variante="secundario" onClick={() => setDialogo({ tipo: "caja" })}><Plus className="size-4" /> Nueva caja</Boton>}
        {jornada.data === null && puede("jornadas.abrir") && <Boton onClick={() => setDialogo({ tipo: "abrir-jornada" })}><CalendarCheck className="size-4" /> Abrir jornada</Boton>}
        {jornada.data && puede("jornadas.cerrar") && <Boton variante="secundario" onClick={() => setDialogo({ tipo: "cerrar-jornada" })}><CalendarX className="size-4" /> Cerrar jornada</Boton>}
      </>} />
      {jornada.data !== undefined && (
        <p className={`mb-4 rounded-lg px-4 py-2.5 text-sm ${jornada.data ? "bg-emerald-50 text-emerald-900 dark:bg-emerald-950/50 dark:text-emerald-200" : "bg-amber-50 text-amber-900 dark:bg-amber-950/50 dark:text-amber-200"}`}>
          {jornada.data ? <>Jornada del {fecha(jornada.data.fecha_operacion)} abierta por {jornada.data.abierta_por.nombre} desde {fechaHora(jornada.data.abierta_en)}</> : "No hay jornada abierta: ábrela para poder abrir turnos y vender."}
        </p>
      )}
      <div className="mb-6 grid gap-4 sm:grid-cols-2 xl:grid-cols-4">
        <Kpi etiqueta="Cajas activas" valor={kpis.data?.cajas_totales ?? "…"} />
        <Kpi etiqueta="Aperturas de hoy" valor={kpis.data?.aperturas_hoy ?? "…"} />
        <Kpi etiqueta="Efectivo de hoy" valor={kpis.data ? soles(kpis.data.efectivo_hoy) : "…"} detalle="Cobros en efectivo + ingresos − egresos" />
        <Kpi etiqueta="Efectivo del mes" valor={kpis.data ? soles(kpis.data.efectivo_mes) : "…"} />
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
  const cajas = useQuery({
    queryKey: ["cajas", id],
    queryFn: () => ok(api.GET("/cajas", { params: { header: cabecera } })),
  });
  const turnos = usePaginado(["turnos", id, estado], (cursor) =>
    ok(api.GET("/turnos", { params: { header: cabecera, query: { estado: estado || undefined, limit: 20, cursor } } })),
  );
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
              {c.turno_abierto && puede("caja.ingreso") && <button className={botonChico} onClick={() => onDialogo({ tipo: "movimiento", turno: c.turno_abierto! })}><ArrowDownUp className="size-3.5" /> Ingreso / egreso</button>}
              {c.turno_abierto && puede("turnos.cerrar") && <button className={botonChico} onClick={() => onDialogo({ tipo: "cerrar-turno", turno: c.turno_abierto! })}><Lock className="size-3.5" /> Cerrar turno</button>}
              {puede("cajas.gestionar") && <button className={`${botonChico} ml-auto`} onClick={() => onDialogo({ tipo: "caja", caja: c })} aria-label={`Editar ${c.nombre}`}><Pencil className="size-3.5" /></button>}
            </div>
          </div>
        ))}
      </div>

      <Tarjeta titulo="Turnos" acciones={
        <select aria-label="Estado del turno" value={estado} onChange={(e) => setEstado(e.target.value as typeof estado)} className={estiloCampo}>
          <option value="">Todos</option><option value="ABIERTO">Abiertos</option><option value="CERRADO">Cerrados</option>
        </select>
      }>
        {!supervisa && <p className="mb-4 text-xs text-tenue">Cierre ciego: el esperado de los turnos abiertos solo lo ven los supervisores.</p>}
        {turnos.isPending ? <EsqueletoTabla /> : turnos.error ? <MensajeError error={turnos.error} /> : turnos.filas.length === 0 ? <Vacio texto="Sin turnos" /> : (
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
                  <td className={estiloTabla.td}>{m.descripcion ?? "—"}{m.documento_ref && <span className="text-xs text-tenue"> · {m.documento_ref}</span>}</td>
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
