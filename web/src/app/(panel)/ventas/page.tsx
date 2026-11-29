"use client";

import { useState } from "react";
import Link from "next/link";
import { useQuery } from "@tanstack/react-query";
import { BadgePercent, Ban, Banknote, MessageCircle, Printer, Search, ShoppingBag, Undo2, X } from "lucide-react";
import { api, ok } from "@/lib/api/cliente";
import type { components } from "@/lib/api/esquema";
import { usePaginado, useSucursal } from "@/lib/hooks";
import { tienePermiso } from "@/lib/sesion";
import { cantidad, fecha, fechaHora, hoyLima, soles } from "@/lib/formato";
import { PaginaAnimada, PanelLateral } from "@/components/animacion";
import { TicketImpresion, enlaceWhatsAppTicket } from "@/components/ticket-impresion";
import { Boton, Cargando, EsqueletoTabla, Encabezado, Insignia, Kpi, MensajeError, PaginacionCargarMas, Tarjeta, Vacio, estiloCampo, estiloTabla } from "@/components/ui";
import { InsigniaVenta } from "./insignias";
import { AnularVenta, DevolverVenta, RegistrarAbono } from "./acciones";
import { DescuentoEnGastos } from "../caja/acciones";

type Estado = components["schemas"]["EstadoVenta"];

export default function PaginaVentas() {
  const { id, cabecera, sesion } = useSucursal();
  const [desde, setDesde] = useState(hoyLima());
  const [hasta, setHasta] = useState(hoyLima());
  const [estado, setEstado] = useState<Estado | "">("");
  const [texto, setTexto] = useState("");
  const [busqueda, setBusqueda] = useState("");
  const [seleccion, setSeleccion] = useState<string | null>(null);

  const filtros = { desde: desde || undefined, hasta: hasta || undefined, estado: estado || undefined, q: busqueda || undefined };

  const resumen = useQuery({
    queryKey: ["ventas-resumen", id, desde, hasta],
    queryFn: () => ok(api.GET("/ventas/resumen", { params: { header: cabecera, query: { desde: desde || undefined, hasta: hasta || undefined } } })),
  });
  const lista = usePaginado(["ventas", id, filtros], (cursor) =>
    ok(api.GET("/ventas", { params: { header: cabecera, query: { ...filtros, limit: 25, cursor } } })),
  );

  return (
    <PaginaAnimada>
      <Encabezado
        titulo="Ventas"
        descripcion="Historial de tickets, abonos y devoluciones de la sucursal activa"
        acciones={
          tienePermiso(sesion, "ventas.crear") && (
            <Link
              href="/vender"
              className="inline-flex items-center gap-2 rounded-lg bg-marca px-3.5 py-2 text-sm font-medium text-white transition-colors hover:bg-marca-oscuro"
            >
              <ShoppingBag className="size-4" /> Nueva venta
            </Link>
          )
        }
      />

      <div className="mb-6 grid gap-4 sm:grid-cols-2 xl:grid-cols-4">
        <Kpi etiqueta="Ventas" valor={resumen.data?.cantidad_ventas ?? "…"} detalle={resumen.data ? `${resumen.data.anuladas ?? 0} anuladas` : undefined} />
        <Kpi etiqueta="Ingresos" valor={resumen.data ? soles(resumen.data.ingresos) : "…"} />
        <Kpi etiqueta="Ticket promedio" valor={resumen.data ? soles(resumen.data.ticket_promedio) : "…"} detalle={resumen.data ? `${cantidad(resumen.data.productos_vendidos)} productos vendidos` : undefined} />
        <Kpi etiqueta="Ventas netas" valor={resumen.data ? soles(resumen.data.ventas_netas) : "…"} detalle={resumen.data ? `Devoluciones ${soles(resumen.data.devoluciones)}` : undefined} />
      </div>

      <Tarjeta>
        <form className="mb-5 flex flex-wrap items-end gap-3" onSubmit={(e) => { e.preventDefault(); setBusqueda(texto.trim()); }}>
          <label className="space-y-1 text-xs text-tenue">Desde<input type="date" value={desde} onChange={(e) => setDesde(e.target.value)} className={`${estiloCampo} block`} /></label>
          <label className="space-y-1 text-xs text-tenue">Hasta<input type="date" value={hasta} onChange={(e) => setHasta(e.target.value)} className={`${estiloCampo} block`} /></label>
          <label className="space-y-1 text-xs text-tenue">Estado
            <select value={estado} onChange={(e) => setEstado(e.target.value as Estado | "")} className={`${estiloCampo} block`}>
              <option value="">Todos</option><option value="COMPLETADA">Completadas</option><option value="ANULADA">Anuladas</option>
            </select>
          </label>
          <label className="min-w-56 flex-1 space-y-1 text-xs text-tenue">Buscar
            <div className="relative">
              <Search className="pointer-events-none absolute left-3 top-1/2 size-4 -translate-y-1/2 text-tenue" aria-hidden />
              <input value={texto} onChange={(e) => setTexto(e.target.value)} placeholder="N.º (T001-000012), cliente o documento" className={`${estiloCampo} block w-full pl-9`} />
            </div>
          </label>
          <Boton type="submit">Buscar</Boton>
        </form>

        {lista.isPending ? <EsqueletoTabla /> : lista.error ? <MensajeError error={lista.error} /> : lista.filas.length === 0 ? (
          <Vacio texto="No hay ventas con esos filtros" />
        ) : (
          <div className={estiloTabla.contenedor}>
            <table className={estiloTabla.tabla}>
              <thead>
                <tr>
                  <th className={estiloTabla.th}>Ticket</th><th className={estiloTabla.th}>Fecha</th><th className={estiloTabla.th}>Cliente</th>
                  <th className={estiloTabla.th}>Vendedor</th><th className={`${estiloTabla.th} text-right`}>Ítems</th>
                  <th className={`${estiloTabla.th} text-right`}>Total</th><th className={estiloTabla.th}>Estado</th>
                </tr>
              </thead>
              <tbody>
                {lista.filas.map((v) => (
                  <tr key={v.id} className={`${estiloTabla.fila} cursor-pointer`} onClick={() => setSeleccion(v.id)}>
                    <td className={estiloTabla.td}>
                      <span className="font-mono text-xs">{v.numero_completo}</span>
                      {v.es_offline && <span className="ml-2"><Insignia tono="azul">Offline</Insignia></span>}
                    </td>
                    <td className={estiloTabla.td}>{fechaHora(v.fecha_emision)}</td>
                    <td className={estiloTabla.td}>{v.cliente_nombre ?? <span className="text-tenue">Público general</span>}</td>
                    <td className={estiloTabla.td}>{v.usuario}</td>
                    <td className={`${estiloTabla.td} text-right tabular-nums`}>{v.cantidad_items}</td>
                    <td className={`${estiloTabla.td} text-right tabular-nums font-medium`}>{soles(v.total)}</td>
                    <td className={estiloTabla.td}><InsigniaVenta estado={v.estado} pago={v.estado_pago} /></td>
                  </tr>
                ))}
              </tbody>
            </table>
            <PaginacionCargarMas visible={lista.hasNextPage} cargando={lista.isFetchingNextPage} onClick={() => lista.fetchNextPage()} />
          </div>
        )}
      </Tarjeta>

      <DetalleVenta id={seleccion} onCerrar={() => setSeleccion(null)} />
    </PaginaAnimada>
  );
}

function DetalleVenta({ id, onCerrar }: { id: string | null; onCerrar: () => void }) {
  const { sesion } = useSucursal();
  const [accion, setAccion] = useState<"anular" | "devolver" | "abono" | "descuento" | null>(null);
  const empresa = useQuery({ queryKey: ["empresa"], enabled: !!id, queryFn: () => ok(api.GET("/empresa")) });
  const venta = useQuery({
    queryKey: ["venta", id],
    enabled: !!id,
    queryFn: () => ok(api.GET("/ventas/{id}", { params: { path: { id: id! } } })),
  });
  const v = venta.data;

  function cerrarTodo() {
    setAccion(null);
    onCerrar();
  }

  return (
    <>
      {v && <TicketImpresion venta={v} empresa={empresa.data} />}
      <PanelLateral abierto={!!id} onCerrar={cerrarTodo} titulo="Detalle de la venta">
        <header className="sticky top-0 flex items-center justify-between border-b border-borde bg-superficie px-6 py-4">
          <div>
            <p className="text-xs text-tenue">Ticket de venta</p>
            <h2 className="font-mono text-lg font-semibold">{v?.numero_completo ?? "…"}</h2>
          </div>
          <button onClick={cerrarTodo} className="rounded-md p-1.5 hover:bg-superficie-alt" aria-label="Cerrar"><X className="size-5" /></button>
        </header>
        <div className="space-y-6 p-6 text-sm">
          {venta.isPending ? <Cargando /> : venta.error ? <MensajeError error={venta.error} /> : v && (
            <>
              <div className="flex flex-wrap gap-2">
                <InsigniaVenta estado={v.estado} pago={v.estado_pago} />
                {v.es_offline && <Insignia tono="azul">Registrada offline</Insignia>}
              </div>

              <div className="flex flex-wrap gap-2">
                {tienePermiso(sesion, "ventas.reimprimir") && (
                  <Boton variante="secundario" onClick={() => window.print()}>
                    <Printer className="size-4" /> Imprimir ticket
                  </Boton>
                )}
                <a
                  href={enlaceWhatsAppTicket(v, empresa.data?.nombre_comercial ?? sesion?.perfil.empresa.nombre_comercial ?? "Cultura Fit")}
                  target="_blank"
                  rel="noreferrer"
                  className="inline-flex items-center gap-2 rounded-lg border border-borde bg-superficie px-3.5 py-2 text-sm font-medium text-tinta hover:bg-superficie-alt"
                >
                  <MessageCircle className="size-4 text-emerald-600" /> WhatsApp
                </a>
                {v.estado === "COMPLETADA" && Number(v.saldo_pendiente) > 0 && tienePermiso(sesion, "ventas.credito") && (
                  <Boton onClick={() => setAccion("abono")}>
                    <Banknote className="size-4" /> Registrar abono
                  </Boton>
                )}
                {v.estado === "COMPLETADA" && tienePermiso(sesion, "ventas.devolucion") && v.lineas.some((l) => Number(l.cantidad) > Number(l.cantidad_devuelta ?? 0)) && (
                  <Boton variante="secundario" onClick={() => setAccion("devolver")}><Undo2 className="size-4" /> Registrar devolución</Boton>
                )}
                {v.estado === "COMPLETADA" && tienePermiso(sesion, "caja.egreso") && (
                  <Boton variante="secundario" onClick={() => setAccion("descuento")}><BadgePercent className="size-4" /> Descuento en gastos</Boton>
                )}
                {v.estado === "COMPLETADA" && tienePermiso(sesion, "ventas.anular") && (
                  <Boton variante="secundario" className="text-red-600 dark:text-red-400" disabled={v.devoluciones.length > 0}
                    title={v.devoluciones.length > 0 ? "Tiene devoluciones: registre una devolución por el saldo" : undefined}
                    onClick={() => setAccion("anular")}><Ban className="size-4" /> Anular venta</Boton>
                )}
              </div>

              {accion === "abono" && <RegistrarAbono venta={v} onCerrar={() => setAccion(null)} />}
              {accion === "anular" && <AnularVenta venta={v} onCerrar={() => setAccion(null)} />}
              {accion === "devolver" && <DevolverVenta venta={v} onCerrar={() => setAccion(null)} />}
              {accion === "descuento" && <DescuentoEnGastos venta={v} onCerrar={() => setAccion(null)} />}

              <dl className="grid grid-cols-2 gap-x-6 gap-y-3">
                <Dato e="Emisión" v={fechaHora(v.fecha_emision)} />
                <Dato e="Día de negocio" v={fecha(v.fecha_negocio)} />
                <Dato e="Cajero" v={v.usuario.nombre} />
                <Dato e="Vendedor" v={v.vendedor?.nombre ?? "—"} />
                <Dato e="Cliente" v={v.cliente ? `${v.cliente.nombre ?? ""}${v.cliente.numero_documento ? ` · ${v.cliente.numero_documento}` : ""}` : "Público general"} />
                <Dato e="Sucursal" v={v.sucursal.nombre} />
                {v.motivo_anulacion && <Dato e="Motivo de anulación" v={v.motivo_anulacion} />}
              </dl>

              <section>
                <h3 className="mb-2 font-semibold">Productos</h3>
                <ul className="divide-y divide-borde rounded-lg border border-borde">
                  {v.lineas.map((l) => (
                    <li key={l.id} className="flex justify-between gap-4 px-4 py-3">
                      <div className="min-w-0">
                        <p className="font-medium">{l.descripcion}</p>
                        <p className="text-xs text-tenue">
                          {cantidad(l.cantidad)} × {soles(l.precio_unitario)}
                          {Number(l.descuento) > 0 && ` · desc. ${soles(l.descuento)}`}
                          {Number(l.cantidad_devuelta ?? 0) > 0 && ` · devuelto ${cantidad(l.cantidad_devuelta)}`}
                        </p>
                      </div>
                      <span className="tabular-nums">{soles(l.total)}</span>
                    </li>
                  ))}
                </ul>
              </section>

              <section className="space-y-1.5 rounded-lg bg-superficie-alt p-4 tabular-nums">
                <Linea e="Subtotal" v={soles(v.subtotal)} />
                {Number(v.descuento_items) > 0 && <Linea e="Descuento en productos" v={`− ${soles(v.descuento_items)}`} />}
                {Number(v.descuento_global) > 0 && <Linea e="Descuento global" v={`− ${soles(v.descuento_global)}`} />}
                <div className="flex justify-between border-t border-borde pt-2 text-base font-semibold"><span>Total</span><span>{soles(v.total)}</span></div>
                {Number(v.saldo_pendiente) > 0 && <Linea e="Saldo pendiente" v={soles(v.saldo_pendiente)} />}
              </section>

              <section>
                <h3 className="mb-2 font-semibold">Pagos</h3>
                {v.pagos.length === 0 ? <p className="text-tenue">Sin pagos (venta al crédito)</p> : (
                  <ul className="space-y-2">
                    {v.pagos.map((p) => (
                      <li key={p.id} className="flex justify-between">
                        <span>{p.metodo}{p.referencia && <span className="text-tenue"> · {p.referencia}</span>}{Number(p.vuelto) > 0 && <span className="text-tenue"> · vuelto {soles(p.vuelto)}</span>}</span>
                        <span className="tabular-nums">{soles(p.monto)}</span>
                      </li>
                    ))}
                  </ul>
                )}
              </section>

              {v.devoluciones.length > 0 && (
                <section>
                  <h3 className="mb-2 font-semibold">Devoluciones</h3>
                  <ul className="space-y-2">
                    {v.devoluciones.map((d) => (
                      <li key={d.id} className="rounded-lg border border-borde p-3">
                        <div className="flex justify-between"><span className="font-medium">{TIPOS_DEVOLUCION[d.tipo] ?? d.tipo}</span><span className="tabular-nums">{soles(d.total)}</span></div>
                        <p className="text-xs text-tenue">{fechaHora(d.fecha)} · {d.motivo} · reembolsado {soles(d.monto_reembolsado)}</p>
                      </li>
                    ))}
                  </ul>
                </section>
              )}
            </>
          )}
        </div>
      </PanelLateral>
    </>
  );
}

const TIPOS_DEVOLUCION: Record<string, string> = {
  ANULACION: "Anulación",
  DEVOLUCION_TOTAL: "Devolución total",
  DEVOLUCION_PARCIAL: "Devolución parcial",
  DESCUENTO: "Rebaja de precio",
};

function Dato({ e, v }: { e: string; v: string }) {
  return (
    <div>
      <dt className="text-xs text-tenue">{e}</dt>
      <dd className="mt-0.5">{v}</dd>
    </div>
  );
}

function Linea({ e, v }: { e: string; v: string }) {
  return <div className="flex justify-between"><span className="text-tenue">{e}</span><span>{v}</span></div>;
}
