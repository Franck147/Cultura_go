"use client";

import Link from "next/link";
import { useQuery } from "@tanstack/react-query";
import { ArrowRight, Banknote, CalendarClock, Package, Receipt, TrendingUp } from "lucide-react";
import { api, ok, ErrorApi } from "@/lib/api/cliente";
import { useSucursal } from "@/lib/hooks";
import { tienePermiso } from "@/lib/sesion";
import { cantidad, duracion, fechaHora, soles } from "@/lib/formato";
import { Cargando, Encabezado, Insignia, Kpi, MensajeError, Tarjeta, Vacio, estiloTabla } from "@/components/ui";
import { InsigniaVenta } from "../ventas/insignias";

export default function PaginaInicio() {
  const { id, cabecera, sesion } = useSucursal();
  const puede = (p: string) => tienePermiso(sesion, p);
  const sucursal = sesion?.perfil.sucursales.find((s) => s.id === id);

  const jornada = useQuery({
    queryKey: ["jornada-actual", id],
    enabled: puede("jornadas.ver"),
    queryFn: async () => {
      try {
        return await ok(api.GET("/jornadas/actual", { params: { header: cabecera } }));
      } catch (e) {
        if (e instanceof ErrorApi && e.status === 404) return null;
        throw e;
      }
    },
  });
  const ventas = useQuery({
    queryKey: ["ventas-resumen", id, "hoy"],
    enabled: puede("ventas.ver"),
    queryFn: () => ok(api.GET("/ventas/resumen", { params: { header: cabecera } })),
  });
  const cajas = useQuery({
    queryKey: ["cajas-kpis", id],
    enabled: puede("turnos.ver"),
    queryFn: () => ok(api.GET("/cajas/kpis", { params: { header: cabecera } })),
  });
  const productos = useQuery({
    queryKey: ["productos-kpis", id],
    enabled: puede("productos.ver"),
    queryFn: () => ok(api.GET("/productos/kpis", { params: { header: cabecera } })),
  });
  const ultimas = useQuery({
    queryKey: ["ventas-ultimas", id],
    enabled: puede("ventas.ver"),
    queryFn: () => ok(api.GET("/ventas", { params: { header: cabecera, query: { limit: 6 } } })),
  });
  const reposicion = useQuery({
    queryKey: ["reposicion", id],
    enabled: puede("inventario.ver"),
    queryFn: () => ok(api.GET("/inventario/reposicion", { params: { header: cabecera } })),
  });

  const j = jornada.data;
  return (
    <>
      <Encabezado titulo="Inicio" descripcion={`Resumen de hoy en ${sucursal?.nombre ?? "la sucursal"}`} />

      {puede("jornadas.ver") && (
        <div className={`mb-6 flex flex-wrap items-center gap-3 rounded-xl border px-5 py-4 text-sm ${j ? "border-emerald-200 bg-emerald-50" : "border-amber-200 bg-amber-50"}`}>
          <CalendarClock className={`size-5 ${j ? "text-emerald-700" : "text-amber-700"}`} aria-hidden />
          {jornada.isPending ? (
            <span className="text-tenue">Consultando jornada…</span>
          ) : j ? (
            <span>
              <strong>Jornada abierta</strong> desde {fechaHora(j.abierta_en)} por {j.abierta_por.nombre} ·{" "}
              {duracion(j.duracion_segundos)} · {j.cantidad_ventas} ventas por {soles(j.total_ventas)}
            </span>
          ) : (
            <span><strong>Sin jornada abierta.</strong> La caja se abre desde el POS o con <code className="text-xs">POST /jornadas</code>.</span>
          )}
        </div>
      )}

      <div className="grid gap-4 sm:grid-cols-2 xl:grid-cols-4">
        {puede("ventas.ver") && (
          <>
            <Kpi etiqueta="Ventas de hoy" icono={<Receipt className="size-4" />} valor={ventas.data ? ventas.data.cantidad_ventas : "…"}
              detalle={ventas.data ? `${ventas.data.anuladas ?? 0} anuladas · ${cantidad(ventas.data.productos_vendidos)} productos` : undefined} />
            <Kpi etiqueta="Ingresos de hoy" icono={<TrendingUp className="size-4" />} valor={ventas.data ? soles(ventas.data.ingresos) : "…"}
              detalle={ventas.data ? `Ticket promedio ${soles(ventas.data.ticket_promedio)} · netas ${soles(ventas.data.ventas_netas)}` : undefined} />
          </>
        )}
        {puede("turnos.ver") && (
          <Kpi etiqueta="Efectivo de hoy" icono={<Banknote className="size-4" />} valor={cajas.data ? soles(cajas.data.efectivo_hoy) : "…"}
            detalle={cajas.data ? `Mes ${soles(cajas.data.efectivo_mes)} · ${cajas.data.aperturas_hoy} aperturas hoy` : undefined} />
        )}
        {puede("productos.ver") && (
          <Kpi etiqueta="Productos activos" icono={<Package className="size-4" />} valor={productos.data ? productos.data.activos : "…"}
            detalle={productos.data ? `${productos.data.stock_bajo} con stock bajo · ${productos.data.sin_stock} sin stock` : undefined} />
        )}
      </div>
      {[ventas, cajas, productos].map((q, i) => q.error && <div key={i} className="mt-4"><MensajeError error={q.error} /></div>)}

      <div className="mt-6 grid gap-6 xl:grid-cols-3">
        {puede("ventas.ver") && (
          <Tarjeta titulo="Últimas ventas" className="xl:col-span-2"
            acciones={<Link href="/ventas" className="flex items-center gap-1 text-xs font-medium text-marca hover:underline">Ver todas <ArrowRight className="size-3" /></Link>}>
            {ultimas.isPending ? <Cargando /> : ultimas.error ? <MensajeError error={ultimas.error} /> : ultimas.data.data.length === 0 ? (
              <Vacio texto="Aún no hay ventas en esta sucursal" />
            ) : (
              <div className={estiloTabla.contenedor}>
                <table className={estiloTabla.tabla}>
                  <thead><tr><th className={estiloTabla.th}>Comprobante</th><th className={estiloTabla.th}>Fecha</th><th className={estiloTabla.th}>Cliente</th><th className={`${estiloTabla.th} text-right`}>Total</th><th className={estiloTabla.th}>Estado</th></tr></thead>
                  <tbody>
                    {ultimas.data.data.map((v) => (
                      <tr key={v.id} className={estiloTabla.fila}>
                        <td className={`${estiloTabla.td} font-mono text-xs`}>{v.numero_completo}</td>
                        <td className={estiloTabla.td}>{fechaHora(v.fecha_emision)}</td>
                        <td className={estiloTabla.td}>{v.cliente_nombre ?? <span className="text-tenue">Público general</span>}</td>
                        <td className={`${estiloTabla.td} text-right tabular-nums`}>{soles(v.total)}</td>
                        <td className={estiloTabla.td}><InsigniaVenta estado={v.estado} pago={v.estado_pago} /></td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            )}
          </Tarjeta>
        )}
        {puede("inventario.ver") && (
          <Tarjeta titulo="Reponer pronto">
            {reposicion.isPending ? <Cargando /> : reposicion.error ? <MensajeError error={reposicion.error} /> : reposicion.data.data.length === 0 ? (
              <Vacio texto="Nada por reponer" />
            ) : (
              <ul className="space-y-3">
                {reposicion.data.data.slice(0, 8).map((r) => (
                  <li key={r.sku_id} className="flex items-center justify-between gap-3 text-sm">
                    <div className="min-w-0">
                      <p className="truncate font-medium">{r.nombre}</p>
                      <p className="text-xs text-tenue">Hay {cantidad(r.cantidad)} · mínimo {cantidad(r.stock_minimo)}</p>
                    </div>
                    <Insignia tono={Number(r.cantidad) <= 0 ? "rojo" : "ambar"}>Pedir {cantidad(r.cantidad_sugerida)}</Insignia>
                  </li>
                ))}
              </ul>
            )}
          </Tarjeta>
        )}
      </div>
    </>
  );
}
