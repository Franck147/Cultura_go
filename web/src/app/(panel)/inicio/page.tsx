"use client";

import Link from "next/link";
import { useQuery } from "@tanstack/react-query";
import { ArrowRight, CalendarClock, PackageX, Receipt, TrendingUp, UserPlus } from "lucide-react";
import { api, ok } from "@/lib/api/cliente";
import { useSucursal } from "@/lib/hooks";
import { tienePermiso } from "@/lib/sesion";
import { cantidad, duracion, fechaHora, soles } from "@/lib/formato";
import { Barras, Columnas } from "@/components/graficos";
import { Cargando, Encabezado, Insignia, Kpi, MensajeError, Tarjeta, Vacio, estiloTabla } from "@/components/ui";
import { InsigniaVenta } from "../ventas/insignias";

const DIAS = ["dom", "lun", "mar", "mié", "jue", "vie", "sáb"];

export default function PaginaInicio() {
  const { id, cabecera, sesion } = useSucursal();
  const puede = (p: string) => tienePermiso(sesion, p);
  const sucursal = sesion?.perfil.sucursales.find((s) => s.id === id);

  const dash = useQuery({
    queryKey: ["dashboard", id],
    enabled: puede("dashboard.ver"),
    queryFn: () => ok(api.GET("/dashboard", { params: { header: cabecera } })),
  });
  const ultimas = useQuery({
    queryKey: ["ventas-ultimas", id],
    enabled: puede("ventas.ver"),
    queryFn: () => ok(api.GET("/ventas", { params: { header: cabecera, query: { limit: 6 } } })),
  });

  if (!puede("dashboard.ver")) {
    return <><Encabezado titulo="Inicio" /><Vacio texto="Tu rol no tiene acceso al panel de inicio" /></>;
  }
  if (dash.isPending) return <><Encabezado titulo="Inicio" /><Cargando /></>;
  if (dash.error) return <><Encabezado titulo="Inicio" /><MensajeError error={dash.error} /></>;

  const d = dash.data;
  const j = d.jornada;
  const tendencia = d.tendencia.map((p) => {
    const f = new Date(`${String(p.fecha).slice(0, 10)}T12:00:00`);
    return { etiqueta: `${DIAS[f.getDay()]} ${f.getDate()}`, detalle: f.toLocaleDateString("es-PE", { weekday: "long", day: "numeric", month: "short" }), valor: Number(p.total) };
  });
  const semana = tendencia.reduce((s, p) => s + p.valor, 0);

  return (
    <>
      <Encabezado titulo="Inicio" descripcion={`Resumen de hoy en ${sucursal?.nombre ?? "la sucursal"}`} />

      <div className={`mb-6 flex flex-wrap items-center gap-3 rounded-xl border px-5 py-4 text-sm ${j?.estado === "ABIERTA" ? "border-emerald-200 bg-emerald-50" : "border-amber-200 bg-amber-50"}`}>
        <CalendarClock className={`size-5 ${j?.estado === "ABIERTA" ? "text-emerald-700" : "text-amber-700"}`} aria-hidden />
        {j?.estado === "ABIERTA" ? (
          <span><strong>Jornada abierta</strong> desde {fechaHora(j.abierta_en)} por {j.abierta_por.nombre} · {duracion(j.duracion_segundos)}</span>
        ) : j ? (
          <span><strong>Jornada cerrada</strong> a las {fechaHora(j.cerrada_en)} · {j.cantidad_ventas} ventas por {soles(j.total_ventas)}</span>
        ) : (
          <span><strong>Sin jornada hoy.</strong> Ábrela desde <Link href="/caja" className="font-medium underline">Caja</Link> o desde el POS.</span>
        )}
      </div>

      <div className="grid gap-4 sm:grid-cols-2 xl:grid-cols-4">
        <Kpi etiqueta="Vendido hoy" icono={<TrendingUp className="size-4" />} valor={soles(d.total_vendido)} detalle={`${d.cantidad_ventas} ventas`} />
        <Kpi etiqueta="Ticket promedio" icono={<Receipt className="size-4" />} valor={soles(d.ticket_promedio)} detalle={`Semana: ${soles(semana)}`} />
        <Kpi etiqueta="Clientes nuevos" icono={<UserPlus className="size-4" />} valor={d.clientes_nuevos} detalle="Registrados hoy en la sucursal" />
        <Kpi etiqueta="Sin stock" icono={<PackageX className="size-4" />} valor={d.sin_stock} detalle={`${d.reponer_pronto.length} por reponer`} />
      </div>

      <div className="mt-6 grid gap-6 xl:grid-cols-3">
        <Tarjeta titulo="Ventas de los últimos 7 días" className="xl:col-span-2">
          <Columnas datos={tendencia} titulo="Total vendido por día, últimos 7 días" />
        </Tarjeta>
        <Tarjeta titulo="Cómo te pagan hoy">
          {d.cobros_por_metodo.length === 0 ? <Vacio texto="Aún no hay cobros hoy" /> : (
            <Barras datos={d.cobros_por_metodo.map((c) => ({ etiqueta: c.metodo, valor: Number(c.total), nota: `${c.operaciones} ${c.operaciones === 1 ? "operación" : "operaciones"}` }))} />
          )}
        </Tarjeta>
      </div>

      <div className="mt-6 grid gap-6 xl:grid-cols-3">
        <Tarjeta titulo="Más vendidos hoy">
          {d.top_productos.length === 0 ? <Vacio texto="Sin ventas hoy" /> : (
            <ol className="space-y-3 text-sm">
              {d.top_productos.map((t, i) => (
                <li key={t.variante_id} className="flex items-center justify-between gap-3">
                  <span className="flex min-w-0 items-center gap-2">
                    <span className="grid size-6 shrink-0 place-items-center rounded-full bg-fondo text-xs font-medium text-tenue">{i + 1}</span>
                    <span className="truncate">{t.descripcion}</span>
                  </span>
                  <span className="shrink-0 text-right tabular-nums"><span className="font-medium">{soles(t.total)}</span><span className="block text-xs text-tenue">{cantidad(t.cantidad)} und.</span></span>
                </li>
              ))}
            </ol>
          )}
        </Tarjeta>
        <Tarjeta titulo="Reponer pronto">
          {d.reponer_pronto.length === 0 ? <Vacio texto="Nada por reponer" /> : (
            <ul className="space-y-3">
              {d.reponer_pronto.map((r) => (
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
        {puede("ventas.ver") && (
          <Tarjeta titulo="Últimas ventas" acciones={<Link href="/ventas" className="flex items-center gap-1 text-xs font-medium text-marca hover:underline">Ver todas <ArrowRight className="size-3" /></Link>}>
            {ultimas.isPending ? <Cargando /> : ultimas.error ? <MensajeError error={ultimas.error} /> : ultimas.data.data.length === 0 ? <Vacio texto="Aún no hay ventas" /> : (
              <div className={estiloTabla.contenedor}>
                <table className="w-full text-left text-sm">
                  <tbody>
                    {ultimas.data.data.map((v) => (
                      <tr key={v.id} className={estiloTabla.fila}>
                        <td className={`${estiloTabla.td} font-mono text-xs`}>{v.numero_completo}</td>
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
      </div>
    </>
  );
}
