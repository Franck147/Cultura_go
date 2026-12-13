"use client";

import { useEffect, useState } from "react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { useQuery } from "@tanstack/react-query";
import {
  ArrowDownLeft,
  ArrowRight,
  ArrowUpRight,
  Building2,
  CalendarClock,
  Lock,
  Unlock,
  Globe2,
  PackageX,
  Receipt,
  ShoppingBag,
  TrendingUp,
  UserPlus,
  Users,
  Wallet,
} from "lucide-react";
import { api, ok } from "@/lib/api/cliente";
import type { components } from "@/lib/api/esquema";
import { useSucursal } from "@/lib/hooks";
import { tienePermiso } from "@/lib/sesion";
import { cantidad, fechaHora, soles } from "@/lib/formato";
import { ContenedorLista, ItemLista, PaginaAnimada } from "@/components/animacion";
import { Barras, Columnas } from "@/components/graficos";
import {
  Boton,
  Encabezado,
  EsqueletoDashboard,
  EsqueletoTabla,
  ImagenSegura,
  IndicadorActualizado,
  Insignia,
  Kpi,
  MensajeError,
  Tarjeta,
  Vacio,
  estiloTabla,
  type Variacion,
} from "@/components/ui";
import { AbrirTurno, CerrarTurno, NuevoMovimiento } from "../caja/acciones";
import { TODOS_LOS_ITEMS } from "@/lib/navegacion";
import { InsigniaVenta } from "../ventas/insignias";

type Turno = components["schemas"]["Turno"];

const DIAS = ["dom", "lun", "mar", "mié", "jue", "vie", "sáb"];
/** El resumen se refresca solo mientras la pestaña está visible. */
const REFRESCO_MS = 60_000;

/**
 * Compara lo vendido hoy con ayer. Como el día de hoy aún no termina, si va por debajo
 * se muestra en tono neutro («62% de lo vendido ayer») en vez de marcarlo como caída.
 */
function variacionVsAyer(hoy: number, ayer: number): Variacion | undefined {
  if (ayer <= 0) return undefined;
  if (hoy >= ayer) {
    const pct = Math.round(((hoy - ayer) / ayer) * 100);
    return pct === 0 ? { texto: "Igual que ayer", tono: "neutro" } : { texto: `${pct}% sobre ayer`, tono: "sube" };
  }
  return { texto: `${Math.round((hoy / ayer) * 100)}% de lo vendido ayer`, tono: "neutro" };
}

export default function PaginaInicio() {
  const { id, cabecera, sesion } = useSucursal();
  const router = useRouter();
  const puede = (p: string) => tienePermiso(sesion, p);
  const sucursal = sesion?.perfil.sucursales.find((s) => s.id === id);
  // El cajero (sin supervisar caja) solo ve lo que vendió en su caja abierta
  const soloSuCaja = !puede("jornadas.cerrar");
  const multiSucursal = !soloSuCaja && (sesion?.perfil.sucursales.length ?? 0) > 1;
  const [consolidado, setConsolidado] = useState(false);
  const [vistaTendencia, setVistaTendencia] = useState<"7d" | "6m">("7d");
  const [modalMovimiento, setModalMovimiento] = useState<"INGRESO" | "EGRESO" | null>(null);
  const [dialogoCaja, setDialogoCaja] = useState<"abrir" | "cerrar" | null>(null);

  const empresa = useQuery({
    queryKey: ["empresa"],
    enabled: !!sesion,
    queryFn: () => ok(api.GET("/empresa")),
  });
  const dash = useQuery({
    queryKey: ["dashboard", consolidado && multiSucursal ? "TODAS" : id],
    enabled: puede("dashboard.ver"),
    queryFn: () =>
      ok(
        api.GET(
          "/dashboard",
          consolidado && multiSucursal ? { headers: { "X-Sin-Sucursal": "1" } } : { params: { header: cabecera } },
        ),
      ),
    refetchInterval: REFRESCO_MS,
  });
  const cajas = useQuery({
    queryKey: ["cajas", id],
    enabled: puede("caja.ingreso") || puede("caja.egreso"),
    queryFn: () => ok(api.GET("/cajas", { params: { header: cabecera } })),
  });
  const ultimas = useQuery({
    queryKey: ["ventas-ultimas", id],
    enabled: puede("ventas.ver"),
    queryFn: () => ok(api.GET("/ventas", { params: { header: cabecera, query: { limit: 6 } } })),
    refetchInterval: REFRESCO_MS,
  });

  // Sin dashboard (p. ej. almacenero): se entra directo a su primera pantalla.
  const sinDashboard = !!sesion && !puede("dashboard.ver");
  const destino = sinDashboard ? TODOS_LOS_ITEMS.find((i) => i.href !== "/inicio" && i.visible(puede))?.href : undefined;
  useEffect(() => {
    if (destino) router.replace(destino);
  }, [destino, router]);

  if (!puede("dashboard.ver")) {
    if (destino) return null;
    return (
      <PaginaAnimada>
        <Encabezado titulo="Inicio" />
        <Vacio texto="Tu rol no tiene acceso al panel de inicio" />
      </PaginaAnimada>
    );
  }
  if (dash.isPending) return <PaginaAnimada><Encabezado titulo="Inicio" /><EsqueletoDashboard /></PaginaAnimada>;
  if (dash.error) return <PaginaAnimada><Encabezado titulo="Inicio" /><MensajeError error={dash.error} /></PaginaAnimada>;

  const d = dash.data;
  const j = d.jornada;
  const emp = empresa.data;
  const turnoActivo: Turno | undefined = cajas.data?.data.find((c) => c.turno_abierto)?.turno_abierto;

  const tendencia = d.tendencia.map((p) => {
    const f = new Date(`${String(p.fecha).slice(0, 10)}T12:00:00`);
    return {
      etiqueta: `${DIAS[f.getDay()]} ${f.getDate()}`,
      detalle: f.toLocaleDateString("es-PE", { weekday: "long", day: "numeric", month: "short" }),
      valor: Number(p.total),
    };
  });
  const tendenciaMensual = d.tendencia_mensual.map((p) => ({
    etiqueta: p.etiqueta.split(" ")[0] ?? p.mes,
    detalle: p.etiqueta,
    valor: Number(p.total),
  }));
  const semana = tendencia.reduce((s, p) => s + p.valor, 0);
  // `tendencia` trae exactamente 7 días terminando hoy (el backend completa los días sin ventas con 0).
  const vsAyer = variacionVsAyer(tendencia.at(-1)?.valor ?? 0, tendencia.at(-2)?.valor ?? 0);
  const logoUrl = emp?.logo_url ?? sesion?.perfil.empresa.logo_url;
  const nombreEmpresa = emp?.nombre_comercial ?? sesion?.perfil.empresa.nombre_comercial ?? "Cultura Fit";

  return (
    <PaginaAnimada>
      <Encabezado
        titulo="Inicio"
        descripcion={
          d.consolidado
            ? `Visión global consolidada (${sesion?.perfil.sucursales.length ?? 1} sedes)`
            : soloSuCaja
              ? `Lo que vendiste en tu caja abierta · ${sucursal?.nombre ?? "la sucursal"}`
              : `Resumen operativo en ${sucursal?.nombre ?? "la sucursal"}`
        }
        acciones={
          <div className="flex flex-wrap items-center gap-2">
            {multiSucursal && (
              <div className="inline-flex rounded-lg border border-borde bg-superficie p-0.5 text-xs">
                <button
                  type="button"
                  onClick={() => setConsolidado(false)}
                  className={`rounded-md px-2.5 py-1.5 font-medium transition-colors ${!consolidado ? "bg-marca text-white" : "text-tenue hover:text-tinta"}`}
                >
                  Sucursal activa
                </button>
                <button
                  type="button"
                  onClick={() => setConsolidado(true)}
                  className={`rounded-md px-2.5 py-1.5 font-medium transition-colors ${consolidado ? "bg-marca text-white" : "text-tenue hover:text-tinta"}`}
                >
                  Todas las sucursales
                </button>
              </div>
            )}
            <IndicadorActualizado
              actualizadoEn={dash.dataUpdatedAt}
              actualizando={dash.isFetching}
              onActualizar={() => {
                void dash.refetch();
                void ultimas.refetch();
              }}
            />
            {!d.consolidado && puede("caja.ingreso") && turnoActivo && (
              <Boton variante="secundario" onClick={() => setModalMovimiento("INGRESO")}>
                <ArrowDownLeft className="size-4 text-emerald-600 dark:text-emerald-400" /> Ingreso
              </Boton>
            )}
            {!d.consolidado && puede("caja.egreso") && turnoActivo && (
              <Boton variante="secundario" onClick={() => setModalMovimiento("EGRESO")}>
                <ArrowUpRight className="size-4 text-red-600 dark:text-red-400" /> Egreso
              </Boton>
            )}
            {puede("ventas.crear") && (
              <Link
                href="/vender"
                className="inline-flex items-center gap-2 rounded-lg bg-marca px-3.5 py-2 text-sm font-medium text-white transition-colors hover:bg-marca-oscuro"
              >
                <ShoppingBag className="size-4" /> Nueva venta
              </Link>
            )}
          </div>
        }
      />

      <div className="mb-6 grid gap-4 lg:grid-cols-12">
        <div className="flex items-center gap-4 rounded-xl border border-borde bg-superficie p-4 shadow-sm lg:col-span-5">
          {logoUrl ? (
            <ImagenSegura url={logoUrl} alt={nombreEmpresa} className="size-12 rounded-xl" />
          ) : (
            <div className="grid size-12 shrink-0 place-items-center rounded-xl bg-marca-suave text-base font-semibold text-marca">
              {nombreEmpresa.slice(0, 2).toUpperCase()}
            </div>
          )}
          <div className="min-w-0 flex-1">
            <div className="flex flex-wrap items-center gap-2">
              <p className="truncate font-semibold text-tinta">{nombreEmpresa}</p>
              <Insignia tono="verde">PEN · S/</Insignia>
            </div>
            <p className="truncate text-xs text-tenue">
              {emp?.rubro ?? "Suplementos deportivos"} · {d.consolidado ? "Todas las sedes" : sucursal?.nombre ?? "Sucursal"}
            </p>
            <p className="mt-1 flex items-center gap-1.5 text-xs text-tenue">
              <Building2 className="size-3.5" aria-hidden />
              {sesion?.perfil.sucursales.length ?? 1}{" "}
              {(sesion?.perfil.sucursales.length ?? 1) === 1 ? "sede activa" : "sedes disponibles"}
            </p>
          </div>
        </div>

        {d.consolidado ? (
          <div className="flex flex-wrap items-center justify-between gap-3 rounded-xl border border-marca/30 bg-marca-suave/60 px-5 py-4 text-sm text-tinta lg:col-span-7">
            <div className="flex items-start gap-3">
              <Globe2 className="mt-0.5 size-5 shrink-0 text-marca" aria-hidden />
              <div>
                <p className="font-semibold">Visión Global Consolidada</p>
                <p className="text-xs text-tenue">
                  Sumando ventas, ingresos del mes, cobros y alertas de reposición de todas tus sucursales permitidas.
                </p>
              </div>
            </div>
            <Link href="/reportes" className="text-xs font-semibold text-marca underline">
              Ver reportes financieros
            </Link>
          </div>
        ) : (
          <div
            className={`flex flex-wrap items-center justify-between gap-3 rounded-xl border px-5 py-4 text-sm lg:col-span-7 ${
              turnoActivo
                ? "border-emerald-200 bg-emerald-50/90 text-emerald-950 dark:border-emerald-800/70 dark:bg-emerald-950/35 dark:text-emerald-100"
                : "border-amber-200 bg-amber-50/90 text-amber-950 dark:border-amber-800/70 dark:bg-amber-950/35 dark:text-amber-100"
            }`}
          >
            <div className="flex items-start gap-3">
              <CalendarClock
                className={`mt-0.5 size-5 shrink-0 ${
                  turnoActivo ? "text-emerald-700 dark:text-emerald-400" : "text-amber-700 dark:text-amber-400"
                }`}
                aria-hidden
              />
              <div>
                {turnoActivo ? (
                  <>
                    <p className="font-semibold">Caja abierta · {sucursal?.nombre}</p>
                    <p className="text-xs opacity-85">
                      Desde {fechaHora(turnoActivo.abierto_en)} por {turnoActivo.abierto_por.nombre} · Inicial {soles(turnoActivo.monto_inicial)}
                    </p>
                  </>
                ) : (
                  <>
                    <p className="font-semibold">Caja cerrada · {sucursal?.nombre}</p>
                    <p className="text-xs opacity-85">
                      {!soloSuCaja && j && j.cantidad_ventas > 0 ? <>Hoy: {j.cantidad_ventas} ventas por {soles(j.total_ventas)}</> : "Ábrela para empezar a vender."}
                    </p>
                  </>
                )}
              </div>
            </div>
            <div className="flex items-center gap-2">
              {!turnoActivo && puede("turnos.abrir") && (soloSuCaja ? (
                <button onClick={() => setDialogoCaja("abrir")} disabled={!cajas.data?.data.length} className="inline-flex items-center gap-1.5 rounded-lg bg-marca px-3.5 py-2 text-sm font-medium text-white hover:bg-marca-oscuro disabled:opacity-50">
                  <Unlock className="size-4" /> Abrir caja
                </button>
              ) : (
                <Link href="/caja" className="inline-flex items-center gap-1.5 rounded-lg bg-marca px-3.5 py-2 text-sm font-medium text-white hover:bg-marca-oscuro">
                  <Unlock className="size-4" /> Abrir caja
                </Link>
              ))}
              {turnoActivo && soloSuCaja && puede("turnos.cerrar") && (
                <button onClick={() => setDialogoCaja("cerrar")} className="inline-flex items-center gap-1.5 rounded-lg border border-current/30 bg-white/70 px-3.5 py-2 text-sm font-medium hover:bg-white dark:bg-black/20">
                  <Lock className="size-4" /> Cerrar caja
                </button>
              )}
              {!turnoActivo && !soloSuCaja && !puede("turnos.abrir") && (puede("caja.ingreso") || puede("caja.egreso")) && (
                <Link href="/caja" className="text-xs font-medium underline">
                  Ir a Caja
                </Link>
              )}
            </div>
          </div>
        )}
      </div>

      {soloSuCaja ? (
        <ContenedorLista className="grid gap-4 sm:grid-cols-3">
          <ItemLista>
            <Kpi
              etiqueta="Vendido en tu caja"
              icono={<TrendingUp className="size-4" />}
              valor={soles(d.total_vendido)}
              detalle={turnoActivo ? `${d.cantidad_ventas} ${d.cantidad_ventas === 1 ? "venta" : "ventas"} desde que abriste` : "Abre la caja para empezar"}
            />
          </ItemLista>
          <ItemLista>
            <Kpi etiqueta="Ticket promedio" icono={<Receipt className="size-4" />} valor={soles(d.ticket_promedio)} detalle="De tus ventas en esta caja" />
          </ItemLista>
          <ItemLista>
            <Kpi etiqueta="Sin stock" icono={<PackageX className="size-4" />} valor={d.sin_stock} detalle={`${d.reponer_pronto.length} por reponer`} />
          </ItemLista>
        </ContenedorLista>
      ) : (<>
      <ContenedorLista className="grid gap-4 sm:grid-cols-2 xl:grid-cols-4">
        <ItemLista>
          <Kpi
            etiqueta="Vendido hoy"
            icono={<TrendingUp className="size-4" />}
            valor={soles(d.total_vendido)}
            variacion={vsAyer}
            serie={tendencia.map((p) => p.valor)}
            detalle={`${d.cantidad_ventas} ${d.cantidad_ventas === 1 ? "venta" : "ventas"}`}
          />
        </ItemLista>
        <ItemLista>
          <Kpi etiqueta="Ticket promedio" icono={<Receipt className="size-4" />} valor={soles(d.ticket_promedio)} detalle={`Semana: ${soles(semana)}`} />
        </ItemLista>
        <ItemLista>
          <Kpi etiqueta="Clientes nuevos" icono={<UserPlus className="size-4" />} valor={d.clientes_nuevos} detalle="Registrados hoy" />
        </ItemLista>
        <ItemLista>
          <Kpi etiqueta="Sin stock" icono={<PackageX className="size-4" />} valor={d.sin_stock} detalle={`${d.reponer_pronto.length} por reponer`} />
        </ItemLista>
      </ContenedorLista>

      <div className="mt-4 grid gap-4 sm:grid-cols-2 xl:grid-cols-4">
        <Kpi
          etiqueta="Ingresos del mes"
          icono={<TrendingUp className="size-4" />}
          valor={soles(d.resumen_mes.ingresos)}
          serie={tendenciaMensual.map((p) => p.valor)}
          detalle={d.consolidado ? "Consolidado del mes" : "Neto de descuentos en gastos"}
        />
        <Kpi
          etiqueta="Gastos operativos (mes)"
          icono={<Wallet className="size-4" />}
          valor={soles(d.resumen_mes.gastos_operativos)}
          detalle={`Descuentos: ${soles(d.resumen_mes.descuentos)}`}
        />
        <Kpi
          etiqueta="Utilidad del mes"
          icono={<Receipt className="size-4" />}
          valor={soles(d.resumen_mes.utilidad)}
          detalle="Ingresos − costo de lo vendido − gastos"
        />
        <Kpi
          etiqueta="Clientes activos"
          icono={<Users className="size-4" />}
          valor={d.resumen_mes.clientes_activos}
          detalle="Cartera activa de la empresa"
        />
      </div>

      <div className="mt-6 grid gap-6 xl:grid-cols-3">
        <Tarjeta
          titulo={vistaTendencia === "7d" ? "Tendencia de ventas (7 días)" : "Tendencia de ventas (6 meses)"}
          className="xl:col-span-2"
          acciones={
            <div className="inline-flex rounded-lg border border-borde bg-superficie-alt p-0.5 text-xs">
              <button
                type="button"
                onClick={() => setVistaTendencia("7d")}
                className={`rounded-md px-2.5 py-1 font-medium transition-colors ${vistaTendencia === "7d" ? "bg-superficie text-tinta shadow-xs" : "text-tenue hover:text-tinta"}`}
              >
                7 días
              </button>
              <button
                type="button"
                onClick={() => setVistaTendencia("6m")}
                className={`rounded-md px-2.5 py-1 font-medium transition-colors ${vistaTendencia === "6m" ? "bg-superficie text-tinta shadow-xs" : "text-tenue hover:text-tinta"}`}
              >
                6 meses
              </button>
            </div>
          }
        >
          <Columnas
            datos={vistaTendencia === "7d" ? tendencia : tendenciaMensual}
            titulo={vistaTendencia === "7d" ? "Total vendido por día, últimos 7 días" : "Total vendido por mes, últimos 6 meses"}
          />
        </Tarjeta>
        <Tarjeta titulo="Cómo te pagan hoy">
          {d.cobros_por_metodo.length === 0 ? (
            <Vacio texto="Aún no hay cobros hoy" />
          ) : (
            <Barras
              datos={d.cobros_por_metodo.map((c) => ({
                etiqueta: c.metodo,
                valor: Number(c.total),
                nota: `${c.operaciones} ${c.operaciones === 1 ? "operación" : "operaciones"}`,
              }))}
            />
          )}
        </Tarjeta>
      </div>
      </>)}

      <div className="mt-6 grid gap-6 xl:grid-cols-3">
        {!soloSuCaja && <Tarjeta titulo="Top productos hoy">
          {d.top_productos.length === 0 ? (
            <Vacio texto="Sin ventas hoy" />
          ) : (
            <ol className="space-y-3 text-sm">
              {d.top_productos.map((t, i) => (
                <li key={t.variante_id} className="flex items-center justify-between gap-3">
                  <span className="flex min-w-0 items-center gap-2">
                    <span className="grid size-6 shrink-0 place-items-center rounded-full bg-superficie-alt text-xs font-medium text-tenue">
                      {i + 1}
                    </span>
                    <span className="truncate">{t.descripcion}</span>
                  </span>
                  <span className="shrink-0 text-right tabular-nums">
                    <span className="font-medium">{soles(t.total)}</span>
                    <span className="block text-xs text-tenue">{cantidad(t.cantidad)} und.</span>
                  </span>
                </li>
              ))}
            </ol>
          )}
        </Tarjeta>}
        <Tarjeta titulo="Reponer pronto">
          {d.reponer_pronto.length === 0 ? (
            <Vacio texto="Nada por reponer" />
          ) : (
            <ul className="space-y-3">
              {d.reponer_pronto.map((r) => (
                <li key={r.sku_id} className="flex items-center justify-between gap-3 text-sm">
                  <div className="min-w-0">
                    <p className="truncate font-medium">{r.nombre}</p>
                    <p className="text-xs text-tenue">
                      Hay {cantidad(r.cantidad)} · mínimo {cantidad(r.stock_minimo)}
                    </p>
                  </div>
                  <Insignia tono={Number(r.cantidad) <= 0 ? "rojo" : "ambar"}>Pedir {cantidad(r.cantidad_sugerida)}</Insignia>
                </li>
              ))}
            </ul>
          )}
        </Tarjeta>
        {puede("ventas.ver") && (
          <Tarjeta
            titulo={soloSuCaja ? "Tus ventas en esta caja" : "Últimas ventas"}
            acciones={
              <Link href="/ventas" className="flex items-center gap-1 text-xs font-medium text-marca hover:underline">
                Ver todas <ArrowRight className="size-3" />
              </Link>
            }
          >
            {ultimas.isPending ? (
              <EsqueletoTabla filas={4} columnas={3} />
            ) : ultimas.error ? (
              <MensajeError error={ultimas.error} />
            ) : ultimas.data.data.length === 0 ? (
              <Vacio
                icono={ShoppingBag}
                texto="Aún no hay ventas"
                accion={
                  puede("ventas.crear") && (
                    <Link href="/vender" className="text-sm font-medium text-marca hover:underline">
                      Registrar la primera venta
                    </Link>
                  )
                }
              />
            ) : (
              <div className={estiloTabla.contenedor}>
                <table className="w-full text-left text-sm">
                  <tbody>
                    {ultimas.data.data.map((v) => (
                      <tr key={v.id} className={estiloTabla.fila}>
                        <td className={`${estiloTabla.td} font-mono text-xs`}>{v.numero_completo}</td>
                        <td className={`${estiloTabla.td} text-right tabular-nums`}>{soles(v.total)}</td>
                        <td className={estiloTabla.td}>
                          <InsigniaVenta estado={v.estado} pago={v.estado_pago} />
                        </td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            )}
          </Tarjeta>
        )}
      </div>

      {dialogoCaja === "abrir" && cajas.data?.data[0] && <AbrirTurno caja={cajas.data.data[0]} onCerrar={() => setDialogoCaja(null)} />}
      {dialogoCaja === "cerrar" && turnoActivo && <CerrarTurno turno={turnoActivo} onCerrar={() => setDialogoCaja(null)} />}
      {modalMovimiento && turnoActivo && (
        <NuevoMovimiento turno={turnoActivo} tipoInicial={modalMovimiento} onCerrar={() => setModalMovimiento(null)} />
      )}
    </PaginaAnimada>
  );
}
