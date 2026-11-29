"use client";

import { useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { Download } from "lucide-react";
import { api, descargarArchivo, ok } from "@/lib/api/cliente";
import type { components } from "@/lib/api/esquema";
import { useSucursal } from "@/lib/hooks";
import { tienePermiso } from "@/lib/sesion";
import { hoyLima } from "@/lib/formato";
import { avisar } from "@/lib/avisos";
import { PaginaAnimada } from "@/components/animacion";
import { Boton, EsqueletoTabla, Encabezado, MensajeError, Tarjeta, Vacio, estiloCampo } from "@/components/ui";
import {
  VistaBajoStock,
  VistaCompras,
  VistaInventarioValorizado,
  VistaJornadas,
  VistaLotesPorVencer,
  VistaTurnosArqueos,
  VistaVentasDiarias,
  VistaVentasPorCliente,
  VistaVentasPorEmpleado,
  VistaVentasPorMetodo,
  VistaVentasPorProducto,
} from "./vistas";

type TipoReporte =
  | "ventas-diarias"
  | "ventas-por-producto"
  | "ventas-por-metodo"
  | "ventas-por-empleado"
  | "ventas-por-cliente"
  | "jornadas"
  | "turnos-arqueos"
  | "inventario-valorizado"
  | "bajo-stock"
  | "lotes-por-vencer"
  | "compras";

type DefReporte = {
  id: TipoReporte;
  titulo: string;
  grupo: "Financieros" | "Operativos";
  permiso: "reportes.financieros" | "reportes.operativos";
  usaFechas: boolean;
};

const REPORTES: DefReporte[] = [
  { id: "ventas-diarias", titulo: "Ventas diarias", grupo: "Financieros", permiso: "reportes.financieros", usaFechas: true },
  { id: "ventas-por-producto", titulo: "Ventas por producto", grupo: "Financieros", permiso: "reportes.financieros", usaFechas: true },
  { id: "ventas-por-metodo", titulo: "Ventas por método", grupo: "Financieros", permiso: "reportes.financieros", usaFechas: true },
  { id: "ventas-por-empleado", titulo: "Ventas por empleado", grupo: "Financieros", permiso: "reportes.financieros", usaFechas: true },
  { id: "ventas-por-cliente", titulo: "Ventas por cliente", grupo: "Financieros", permiso: "reportes.financieros", usaFechas: true },
  { id: "jornadas", titulo: "Jornadas", grupo: "Financieros", permiso: "reportes.financieros", usaFechas: true },
  { id: "turnos-arqueos", titulo: "Turnos y arqueos", grupo: "Financieros", permiso: "reportes.financieros", usaFechas: true },
  { id: "inventario-valorizado", titulo: "Inventario valorizado", grupo: "Operativos", permiso: "reportes.operativos", usaFechas: false },
  { id: "bajo-stock", titulo: "Bajo stock", grupo: "Operativos", permiso: "reportes.operativos", usaFechas: false },
  { id: "lotes-por-vencer", titulo: "Lotes por vencer", grupo: "Operativos", permiso: "reportes.operativos", usaFechas: false },
  { id: "compras", titulo: "Compras", grupo: "Operativos", permiso: "reportes.operativos", usaFechas: true },
];

function haceDias(dias: number) {
  const d = new Date();
  d.setDate(d.getDate() - dias);
  return d.toLocaleDateString("en-CA", { timeZone: "America/Lima" });
}

export default function PaginaReportes() {
  const { id: sucursalId, sesion } = useSucursal();
  const puede = (p: string) => tienePermiso(sesion, p);
  const visibles = REPORTES.filter((r) => puede(r.permiso));

  const [tipo, setTipo] = useState<TipoReporte>(() => visibles[0]?.id ?? "ventas-diarias");
  const [consolidado, setConsolidado] = useState(false);
  const [desde, setDesde] = useState(() => haceDias(29));
  const [hasta, setHasta] = useState(() => hoyLima());
  const [diasLotes, setDiasLotes] = useState("60");
  const [proveedorId, setProveedorId] = useState("");
  const [exportando, setExportando] = useState(false);

  const actual = visibles.find((r) => r.id === tipo) ?? visibles[0];
  const tipoActivo = actual?.id ?? tipo;

  const proveedores = useQuery({
    queryKey: ["proveedores-filtro"],
    enabled: tipoActivo === "compras" && puede("proveedores.gestionar"),
    queryFn: () => ok(api.GET("/proveedores", { params: { query: { limit: 100 } } })),
  });

  const headersExtra = consolidado ? { "X-Sin-Sucursal": "1" } : undefined;
  const query = useQuery({
    queryKey: ["reporte", tipoActivo, consolidado ? "TODAS" : sucursalId, desde, hasta, diasLotes, proveedorId],
    enabled: visibles.length > 0 && !!sucursalId,
    queryFn: async () => {
      const qFecha = { desde: desde || undefined, hasta: hasta || undefined };
      switch (tipoActivo) {
        case "ventas-diarias":
          return ok(api.GET("/reportes/ventas-diarias", { params: { query: qFecha }, headers: headersExtra }));
        case "ventas-por-producto":
          return ok(api.GET("/reportes/ventas-por-producto", { params: { query: { ...qFecha, limit: 100 } }, headers: headersExtra }));
        case "ventas-por-metodo":
          return ok(api.GET("/reportes/ventas-por-metodo", { params: { query: qFecha }, headers: headersExtra }));
        case "ventas-por-empleado":
          return ok(api.GET("/reportes/ventas-por-empleado", { params: { query: qFecha }, headers: headersExtra }));
        case "ventas-por-cliente":
          return ok(api.GET("/reportes/ventas-por-cliente", { params: { query: { ...qFecha, limit: 100 } }, headers: headersExtra }));
        case "jornadas":
          return ok(api.GET("/reportes/jornadas", { params: { query: qFecha }, headers: headersExtra }));
        case "turnos-arqueos":
          return ok(api.GET("/reportes/turnos-arqueos", { params: { query: qFecha }, headers: headersExtra }));
        case "inventario-valorizado":
          return ok(api.GET("/reportes/inventario-valorizado", { headers: headersExtra }));
        case "bajo-stock":
          return ok(api.GET("/reportes/bajo-stock", { headers: headersExtra }));
        case "lotes-por-vencer":
          return ok(api.GET("/reportes/lotes-por-vencer", { params: { query: { dias: Number(diasLotes) || 60 } }, headers: headersExtra }));
        case "compras":
          return ok(api.GET("/reportes/compras", { params: { query: { ...qFecha, proveedor_id: proveedorId || undefined } }, headers: headersExtra }));
      }
    },
  });

  if (visibles.length === 0) {
    return <PaginaAnimada><Encabezado titulo="Reportes" /><Vacio texto="Tu rol no tiene permiso para ver reportes" /></PaginaAnimada>;
  }

  async function exportarCSV() {
    setExportando(true);
    try {
      const qs = new URLSearchParams({ formato: "csv" });
      if (actual?.usaFechas) {
        if (desde) qs.set("desde", desde);
        if (hasta) qs.set("hasta", hasta);
      }
      if (tipoActivo === "lotes-por-vencer" && diasLotes) qs.set("dias", diasLotes);
      if (tipoActivo === "compras" && proveedorId) qs.set("proveedor_id", proveedorId);
      await descargarArchivo(`/reportes/${tipoActivo}?${qs.toString()}`, `${tipoActivo}.csv`, { sinSucursal: consolidado });
      avisar("CSV descargado");
    } catch (e) {
      avisar(e instanceof Error ? e.message : "No se pudo exportar CSV", "error");
    } finally {
      setExportando(false);
    }
  }

  return (
    <PaginaAnimada>
      <Encabezado
        titulo="Reportes"
        descripcion="Analítica financiera y operativa por sucursal o consolidada en CSV/JSON"
        acciones={
          <Boton onClick={exportarCSV} disabled={exportando || query.isPending}>
            <Download className="size-4" /> {exportando ? "Exportando…" : "Exportar CSV"}
          </Boton>
        }
      />

      <Tarjeta className="mb-6">
        <div className="space-y-4">
          <div className="flex flex-wrap gap-1.5">
            {visibles.map((r) => (
              <button
                key={r.id}
                type="button"
                onClick={() => setTipo(r.id)}
                className={`rounded-lg border px-3 py-1.5 text-xs font-medium transition-colors ${
                  tipoActivo === r.id
                    ? "border-marca bg-marca-suave text-marca"
                    : "border-borde bg-superficie text-tinta hover:bg-superficie-alt"
                }`}
              >
                {r.titulo}
              </button>
            ))}
          </div>

          <div className="flex flex-wrap items-end gap-3 border-t border-borde pt-4">
            <label className="space-y-1 text-xs text-tenue">
              Alcance
              <select value={consolidado ? "TODAS" : "ACTUAL"} onChange={(e) => setConsolidado(e.target.value === "TODAS")} className={`${estiloCampo} block`}>
                <option value="ACTUAL">Sucursal activa</option>
                <option value="TODAS">Consolidado (todas mis sedes)</option>
              </select>
            </label>

            {actual?.usaFechas && (
              <>
                <label className="space-y-1 text-xs text-tenue">Desde<input type="date" value={desde} onChange={(e) => setDesde(e.target.value)} className={`${estiloCampo} block`} /></label>
                <label className="space-y-1 text-xs text-tenue">Hasta<input type="date" value={hasta} onChange={(e) => setHasta(e.target.value)} className={`${estiloCampo} block`} /></label>
                <div className="flex flex-wrap gap-1.5 pb-1">
                  {[
                    { l: "Hoy", d: 0 },
                    { l: "7 días", d: 6 },
                    { l: "30 días", d: 29 },
                  ].map((p) => (
                    <button
                      key={p.l}
                      type="button"
                      onClick={() => { setDesde(haceDias(p.d)); setHasta(hoyLima()); }}
                      className="rounded-md border border-borde bg-superficie-alt px-2.5 py-1.5 text-xs font-medium text-tinta hover:border-marca"
                    >
                      {p.l}
                    </button>
                  ))}
                </div>
              </>
            )}

            {tipoActivo === "lotes-por-vencer" && (
              <label className="space-y-1 text-xs text-tenue">
                Ventana (días)
                <input type="number" min={1} max={365} value={diasLotes} onChange={(e) => setDiasLotes(e.target.value)} className={`${estiloCampo} block w-28`} />
              </label>
            )}

            {tipoActivo === "compras" && puede("proveedores.gestionar") && (
              <label className="space-y-1 text-xs text-tenue">
                Proveedor
                <select value={proveedorId} onChange={(e) => setProveedorId(e.target.value)} className={`${estiloCampo} block`}>
                  <option value="">Todos</option>
                  {(proveedores.data?.data ?? []).map((p) => <option key={p.id} value={p.id}>{p.razon_social}</option>)}
                </select>
              </label>
            )}
          </div>
        </div>
      </Tarjeta>

      {query.isPending ? (
        <EsqueletoTabla />
      ) : query.error ? (
        <MensajeError error={query.error} />
      ) : query.data ? (
        <>
          {tipoActivo === "ventas-diarias" && <VistaVentasDiarias d={query.data as components["schemas"]["ReporteVentasDiarias"]} />}
          {tipoActivo === "ventas-por-producto" && <VistaVentasPorProducto d={query.data as components["schemas"]["ReporteVentasPorProducto"]} />}
          {tipoActivo === "ventas-por-metodo" && <VistaVentasPorMetodo d={query.data as components["schemas"]["ReporteVentasPorMetodo"]} />}
          {tipoActivo === "ventas-por-empleado" && <VistaVentasPorEmpleado d={query.data as components["schemas"]["ReporteVentasPorEmpleado"]} />}
          {tipoActivo === "ventas-por-cliente" && <VistaVentasPorCliente d={query.data as components["schemas"]["ReporteVentasPorCliente"]} />}
          {tipoActivo === "jornadas" && <VistaJornadas d={query.data as components["schemas"]["ReporteJornadas"]} />}
          {tipoActivo === "turnos-arqueos" && <VistaTurnosArqueos d={query.data as components["schemas"]["ReporteTurnosArqueos"]} />}
          {tipoActivo === "inventario-valorizado" && <VistaInventarioValorizado d={query.data as components["schemas"]["ReporteInventarioValorizado"]} />}
          {tipoActivo === "bajo-stock" && <VistaBajoStock d={query.data as components["schemas"]["ReporteBajoStock"]} />}
          {tipoActivo === "lotes-por-vencer" && <VistaLotesPorVencer d={query.data as components["schemas"]["ReporteLotesPorVencer"]} />}
          {tipoActivo === "compras" && <VistaCompras d={query.data as components["schemas"]["ReporteCompras"]} />}
        </>
      ) : null}
    </PaginaAnimada>
  );
}
