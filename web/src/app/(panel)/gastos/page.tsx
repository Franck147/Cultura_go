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
import { Modal } from "@/components/formulario";
import { AnularMovimiento, DescuentoEnGastos, NuevoMovimiento } from "../caja/acciones";

type Movimiento = components["schemas"]["MovimientoCaja"];
type Venta = components["schemas"]["Venta"];

/** Día de negocio en Lima (YYYY-MM-DD), sin depender de la zona horaria del navegador. */
function hoyISO() {
  return new Intl.DateTimeFormat("en-CA", { timeZone: "America/Lima" }).format(new Date());
}

function inicioDeMes() {
  return `${hoyISO().slice(0, 8)}01`;
}

/**
 * Gastos y salidas de caja de la sucursal: egresos manuales, pagos y los
 * descuentos a cliente (se elige su ticket con "Registrar descuento"). Se registran sobre el turno abierto.
 */
export default function PaginaGastos() {
  const { id, cabecera, sesion } = useSucursal();
  const puede = (p: string) => tienePermiso(sesion, p);
  const [desde, setDesde] = useState(inicioDeMes);
  const [hasta, setHasta] = useState(hoyISO);
  const [nuevo, setNuevo] = useState(false);
  const [anular, setAnular] = useState<Movimiento | null>(null);
  const [elegirVenta, setElegirVenta] = useState(false);
  const [ventaDescuento, setVentaDescuento] = useState<Venta | null>(null);

  const cajas = useQuery({ queryKey: ["cajas", id], enabled: !!id, queryFn: () => ok(api.GET("/cajas", { params: { header: cabecera } })) });
  const turno = cajas.data?.data.find((c) => c.turno_abierto)?.turno_abierto ?? null;
  const lista = usePaginado(["movimientos", id, "EGRESO", desde, hasta], (cursor) =>
    ok(api.GET("/movimientos-caja", {
      params: { header: cabecera, query: { tipo: "EGRESO", desde: desde || undefined, hasta: hasta || undefined, limit: 50, cursor } },
    })),
  );
  // Los KPIs suman todo el período, no solo las filas ya cargadas en la tabla
  const resumen = useQuery({
    queryKey: ["movimientos", id, "EGRESO", "resumen", desde, hasta],
    enabled: !!id,
    queryFn: async () => {
      let total = 0;
      let descuentos = 0;
      let registros = 0;
      let cursor: string | undefined;
      for (let i = 0; i < 50; i++) {
        const pag = await ok(api.GET("/movimientos-caja", {
          params: { header: cabecera, query: { tipo: "EGRESO", desde: desde || undefined, hasta: hasta || undefined, limit: 200, cursor } },
        }));
        for (const m of pag.data) {
          if (m.estado !== "REGISTRADO") continue;
          registros++;
          total += Number(m.monto);
          if (m.venta_id) descuentos += Number(m.monto);
        }
        cursor = pag.next_cursor ?? undefined;
        if (!cursor) break;
      }
      return { total, descuentos, registros };
    },
  });

  if (!puede("turnos.ver")) {
    return (
      <PaginaAnimada>
        <Encabezado titulo="Gastos y salidas" />
        <Vacio texto="Tu rol no tiene acceso a los movimientos de caja" />
      </PaginaAnimada>
    );
  }

  const total = resumen.data?.total ?? 0;
  const descuentos = resumen.data?.descuentos ?? 0;
  const registros = resumen.data?.registros ?? 0;
  const puedeAnular = puede("caja.anular_movimiento");

  return (
    <PaginaAnimada>
      <Encabezado
        titulo="Gastos y salidas"
        descripcion="Pagos operativos, retiros y descuentos a clientes enlazados a su ticket"
        acciones={
          puede("caja.egreso") && (
            <>
              <Boton variante="secundario" onClick={() => setElegirVenta(true)}>
                <BadgePercent className="size-4" /> Registrar descuento
              </Boton>
              <Boton onClick={() => setNuevo(true)} disabled={!turno} title={turno ? undefined : "Abre la caja para registrar gastos"}>
                <Plus className="size-4" /> Registrar gasto
              </Boton>
            </>
          )
        }
      />

      {!turno && cajas.data && puede("caja.egreso") && (
        <div className="mb-4 flex flex-wrap items-center justify-between gap-3 rounded-xl border border-amber-300 bg-amber-50 px-4 py-3 text-sm text-amber-900 dark:border-amber-800 dark:bg-amber-950/50 dark:text-amber-200">
          <span>Los gastos salen de una caja abierta.</span>
          <Link href={puede("jornadas.cerrar") ? "/caja" : "/inicio"} className="font-semibold underline">Abrir caja</Link>
        </div>
      )}

      <div className="mb-6 grid gap-4 sm:grid-cols-3">
        <Kpi etiqueta="Total de salidas" icono={<Wallet className="size-4" />} valor={soles(total)} detalle={resumen.isPending ? "Calculando…" : `${registros} ${registros === 1 ? "registro" : "registros"} en el período`} />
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
      {elegirVenta && (
        <SelectorVenta
          onElegir={(v) => {
            setElegirVenta(false);
            setVentaDescuento(v);
          }}
          onCerrar={() => setElegirVenta(false)}
        />
      )}
      {ventaDescuento && <DescuentoEnGastos venta={ventaDescuento} onCerrar={() => setVentaDescuento(null)} />}
    </PaginaAnimada>
  );
}

/** Resta días a una fecha YYYY-MM-DD sin depender de la zona horaria del navegador. */
function restarDias(iso: string, dias: number) {
  const d = new Date(`${iso}T12:00:00Z`);
  d.setUTCDate(d.getUTCDate() - dias);
  return d.toISOString().slice(0, 10);
}

/** Busca la venta (ticket o cliente, últimos 7 días) a la que se asigna un descuento. */
function SelectorVenta({ onElegir, onCerrar }: { onElegir: (v: Venta) => void; onCerrar: () => void }) {
  const { id, cabecera } = useSucursal();
  const [texto, setTexto] = useState("");
  const [busqueda, setBusqueda] = useState("");
  const [abriendo, setAbriendo] = useState<string | null>(null);
  const [error, setError] = useState<unknown>(null);
  const hasta = hoyISO();
  const desde = restarDias(hasta, 6);
  const ventas = useQuery({
    queryKey: ["ventas", id, "para-descuento", desde, hasta, busqueda],
    enabled: !!id,
    queryFn: () => ok(api.GET("/ventas", {
      params: { header: cabecera, query: { desde, hasta, estado: "COMPLETADA", q: busqueda || undefined, limit: 30 } },
    })),
  });

  async function elegir(ventaId: string) {
    setAbriendo(ventaId);
    setError(null);
    try {
      onElegir(await ok(api.GET("/ventas/{id}", { params: { path: { id: ventaId }, header: cabecera } })));
    } catch (e) {
      setError(e);
      setAbriendo(null);
    }
  }

  return (
    <Modal titulo="¿A qué venta corresponde el descuento?" descripcion="Ventas completadas de los últimos 7 días" onCerrar={onCerrar}>
      <form
        className="mb-3 flex gap-2"
        onSubmit={(e) => {
          e.preventDefault();
          setBusqueda(texto.trim());
        }}
      >
        <input value={texto} onChange={(e) => setTexto(e.target.value)} placeholder="N.º de ticket o cliente" className={`${estiloCampo} flex-1`} />
        <Boton type="submit" variante="secundario">Buscar</Boton>
      </form>
      {error != null && <MensajeError error={error} />}
      {ventas.isPending ? (
        <EsqueletoTabla />
      ) : ventas.error ? (
        <MensajeError error={ventas.error} />
      ) : ventas.data.data.length === 0 ? (
        <Vacio icono={Receipt} texto="Sin ventas con esa búsqueda" />
      ) : (
        <ul className="max-h-80 divide-y divide-borde overflow-y-auto rounded-lg border border-borde">
          {ventas.data.data.map((v) => (
            <li key={v.id}>
              <button
                type="button"
                disabled={abriendo != null}
                onClick={() => elegir(v.id)}
                className="flex w-full items-center justify-between gap-3 px-3 py-2.5 text-left text-sm hover:bg-black/5 disabled:opacity-60 dark:hover:bg-white/5"
              >
                <span className="min-w-0">
                  <span className="block font-mono font-semibold">{v.numero_completo}</span>
                  <span className="block truncate text-xs text-tenue">{fechaHora(v.fecha_emision)} · {v.cliente_nombre ?? "Público general"}</span>
                </span>
                <span className="shrink-0 font-semibold tabular-nums">{abriendo === v.id ? "Abriendo…" : soles(v.total)}</span>
              </button>
            </li>
          ))}
        </ul>
      )}
    </Modal>
  );
}
