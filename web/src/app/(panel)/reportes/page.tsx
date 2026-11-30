"use client";

import { useState } from "react";
import { useQuery } from "@tanstack/react-query";
import Link from "next/link";
import { Download, FileSpreadsheet, Printer, Search } from "lucide-react";
import { api, descargarArchivo, ok } from "@/lib/api/cliente";
import type { components } from "@/lib/api/esquema";
import { useSucursal } from "@/lib/hooks";
import { tienePermiso } from "@/lib/sesion";
import { hoyLima } from "@/lib/formato";
import { avisar } from "@/lib/avisos";
import { PaginaAnimada } from "@/components/animacion";
import { Boton, EsqueletoTabla, Encabezado, MensajeError, Tarjeta, Vacio, estiloCampo } from "@/components/ui";
import {
  VistaAjustesTransferencias,
  VistaBajoStock,
  VistaBitacoraMovimientos,
  VistaCompras,
  VistaCuentasPorPagar,
  VistaDevoluciones,
  VistaInventarioValorizado,
  VistaJornadas,
  VistaLotesPorVencer,
  VistaMovimientosCaja,
  VistaMovimientosInventario,
  VistaProducciones,
  VistaResumenFinanciero,
  VistaTurnosArqueos,
  VistaVentasDiarias,
  VistaVentasPorCliente,
  VistaVentasPorEmpleado,
  VistaVentasPorMetodo,
  VistaVentasPorProducto,
} from "./vistas";

type CategoriaReporte = "Movimientos" | "Ventas y Finanzas" | "Caja y Turnos" | "Inventario" | "Compras y CxP";

type TipoReporte =
  | "bitacora-movimientos"
  | "movimientos-inventario"
  | "movimientos-caja"
  | "devoluciones"
  | "ajustes-transferencias"
  | "producciones"
  | "resumen-financiero"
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
  | "compras"
  | "cuentas-por-pagar";

type DefReporte = {
  id: TipoReporte;
  titulo: string;
  categoria: CategoriaReporte;
  permiso: "reportes.financieros" | "reportes.operativos";
  usaFechas: boolean;
};

const CATEGORIAS_REPORTE: CategoriaReporte[] = [
  "Movimientos",
  "Ventas y Finanzas",
  "Caja y Turnos",
  "Inventario",
  "Compras y CxP",
];

const REPORTES: DefReporte[] = [
  // 1. Movimientos (6)
  { id: "bitacora-movimientos", titulo: "Bitácora general", categoria: "Movimientos", permiso: "reportes.operativos", usaFechas: true },
  { id: "movimientos-inventario", titulo: "Movimientos de inventario", categoria: "Movimientos", permiso: "reportes.operativos", usaFechas: true },
  { id: "movimientos-caja", titulo: "Movimientos de caja", categoria: "Movimientos", permiso: "reportes.financieros", usaFechas: true },
  { id: "devoluciones", titulo: "Devoluciones", categoria: "Movimientos", permiso: "reportes.financieros", usaFechas: true },
  { id: "ajustes-transferencias", titulo: "Ajustes y transferencias", categoria: "Movimientos", permiso: "reportes.operativos", usaFechas: true },
  { id: "producciones", titulo: "Producciones", categoria: "Movimientos", permiso: "reportes.operativos", usaFechas: true },
  // 2. Ventas y Finanzas (6)
  { id: "resumen-financiero", titulo: "Resumen financiero", categoria: "Ventas y Finanzas", permiso: "reportes.financieros", usaFechas: true },
  { id: "ventas-diarias", titulo: "Ventas diarias", categoria: "Ventas y Finanzas", permiso: "reportes.financieros", usaFechas: true },
  { id: "ventas-por-producto", titulo: "Ventas por producto", categoria: "Ventas y Finanzas", permiso: "reportes.financieros", usaFechas: true },
  { id: "ventas-por-metodo", titulo: "Ventas por método", categoria: "Ventas y Finanzas", permiso: "reportes.financieros", usaFechas: true },
  { id: "ventas-por-empleado", titulo: "Ventas por empleado", categoria: "Ventas y Finanzas", permiso: "reportes.financieros", usaFechas: true },
  { id: "ventas-por-cliente", titulo: "Ventas por cliente", categoria: "Ventas y Finanzas", permiso: "reportes.financieros", usaFechas: true },
  // 3. Caja y Turnos (2)
  { id: "jornadas", titulo: "Jornadas", categoria: "Caja y Turnos", permiso: "reportes.financieros", usaFechas: true },
  { id: "turnos-arqueos", titulo: "Turnos y arqueos", categoria: "Caja y Turnos", permiso: "reportes.financieros", usaFechas: true },
  // 4. Inventario (3)
  { id: "inventario-valorizado", titulo: "Inventario valorizado", categoria: "Inventario", permiso: "reportes.operativos", usaFechas: false },
  { id: "bajo-stock", titulo: "Bajo stock", categoria: "Inventario", permiso: "reportes.operativos", usaFechas: false },
  { id: "lotes-por-vencer", titulo: "Lotes por vencer", categoria: "Inventario", permiso: "reportes.operativos", usaFechas: false },
  // 5. Compras y CxP (2)
  { id: "compras", titulo: "Compras", categoria: "Compras y CxP", permiso: "reportes.operativos", usaFechas: true },
  { id: "cuentas-por-pagar", titulo: "Cuentas por pagar", categoria: "Compras y CxP", permiso: "reportes.financieros", usaFechas: true },
];

function fechaISO(d: Date) {
  return d.toLocaleDateString("en-CA", { timeZone: "America/Lima" });
}

function haceDias(dias: number) {
  const d = new Date();
  d.setDate(d.getDate() - dias);
  return fechaISO(d);
}

function presetsFechaLima(): { id: string; label: string; rango: () => [string, string] }[] {
  return [
    { id: "hoy", label: "Hoy", rango: () => [hoyLima(), hoyLima()] },
    { id: "ayer", label: "Ayer", rango: () => [haceDias(1), haceDias(1)] },
    {
      id: "semana",
      label: "Esta semana",
      rango: () => {
        const hoyStr = hoyLima();
        const f = new Date(`${hoyStr}T12:00:00`);
        const diff = (f.getDay() + 6) % 7;
        f.setDate(f.getDate() - diff);
        return [fechaISO(f), hoyStr];
      },
    },
    {
      id: "mes",
      label: "Este mes",
      rango: () => [`${hoyLima().slice(0, 8)}01`, hoyLima()],
    },
    {
      id: "mes_anterior",
      label: "Mes anterior",
      rango: () => {
        const [y, m] = hoyLima().split("-").map(Number);
        const ini = new Date(Date.UTC(y, m - 2, 1, 12));
        const fin = new Date(Date.UTC(y, m - 1, 0, 12));
        return [ini.toISOString().slice(0, 10), fin.toISOString().slice(0, 10)];
      },
    },
    { id: "anio", label: "Este año", rango: () => [`${hoyLima().slice(0, 4)}-01-01`, hoyLima()] },
  ];
}

export default function PaginaReportes() {
  const { id: sucursalId, cabecera, sesion } = useSucursal();
  const puede = (p: string) => tienePermiso(sesion, p);
  const visibles = REPORTES.filter((r) => puede(r.permiso));

  const [categoria, setCategoria] = useState<CategoriaReporte>(() => visibles[0]?.categoria ?? "Movimientos");
  const [tipo, setTipo] = useState<TipoReporte>(() => visibles[0]?.id ?? "bitacora-movimientos");
  const [consolidado, setConsolidado] = useState(false);
  const [desde, setDesde] = useState(() => `${hoyLima().slice(0, 8)}01`);
  const [hasta, setHasta] = useState(() => hoyLima());
  const [diasLotes, setDiasLotes] = useState("60");
  const [proveedorId, setProveedorId] = useState("");
  const [usuarioId, setUsuarioId] = useState("");
  const [metodoPagoId, setMetodoPagoId] = useState("");
  const [catMov, setCatMov] = useState<"TODOS" | "VENTAS" | "CAJA" | "INVENTARIO" | "COMPRAS" | "PRODUCCION">("TODOS");
  const [tipoInvMov, setTipoInvMov] = useState("");
  const [tipoCaja, setTipoCaja] = useState<"" | "INGRESO" | "EGRESO">("");
  const [estadoCaja, setEstadoCaja] = useState<"" | "REGISTRADO" | "ANULADO">("");
  const [claseAjTr, setClaseAjTr] = useState<"TODOS" | "AJUSTES" | "TRANSFERENCIAS">("TODOS");
  const [estadoCxp, setEstadoCxp] = useState<"" | "PENDIENTE" | "PARCIAL" | "PAGADA" | "ANULADA">("");
  const [qTexto, setQTexto] = useState("");
  const [exportando, setExportando] = useState(false);

  const catsVisibles = CATEGORIAS_REPORTE.filter((c) => visibles.some((r) => r.categoria === c));
  const catActiva = catsVisibles.includes(categoria) ? categoria : (catsVisibles[0] ?? "Movimientos");
  const enCategoria = visibles.filter((r) => r.categoria === catActiva);
  const actual = enCategoria.find((r) => r.id === tipo) ?? enCategoria[0] ?? visibles[0];
  const tipoActivo = actual?.id ?? tipo;
  const presets = presetsFechaLima();

  const proveedores = useQuery({
    queryKey: ["proveedores-filtro"],
    enabled: (tipoActivo === "compras" || tipoActivo === "cuentas-por-pagar") && puede("proveedores.gestionar"),
    queryFn: () => ok(api.GET("/proveedores", { params: { query: { limit: 100 } } })),
  });
  const empleados = useQuery({
    queryKey: ["empleados-filtro"],
    enabled:
      (tipoActivo === "resumen-financiero" ||
        tipoActivo === "bitacora-movimientos" ||
        tipoActivo === "movimientos-inventario" ||
        tipoActivo === "movimientos-caja" ||
        tipoActivo === "devoluciones" ||
        tipoActivo === "producciones") &&
      puede("empleados.gestionar"),
    queryFn: () => ok(api.GET("/empleados", { params: { query: { limit: 100 } } })),
  });
  const metodosPago = useQuery({
    queryKey: ["metodos-filtro", sucursalId],
    enabled: (tipoActivo === "resumen-financiero" || tipoActivo === "movimientos-caja") && !!sucursalId,
    queryFn: () => ok(api.GET("/metodos-pago", { params: { header: cabecera } })),
  });

  const headersExtra = consolidado ? { "X-Sin-Sucursal": "1" } : undefined;
  const query = useQuery({
    queryKey: [
      "reporte",
      tipoActivo,
      consolidado ? "TODAS" : sucursalId,
      desde,
      hasta,
      diasLotes,
      proveedorId,
      usuarioId,
      metodoPagoId,
      catMov,
      tipoInvMov,
      tipoCaja,
      estadoCaja,
      claseAjTr,
      estadoCxp,
      qTexto,
    ],
    enabled: visibles.length > 0 && !!sucursalId,
    queryFn: async () => {
      const qFecha = { desde: desde || undefined, hasta: hasta || undefined };
      switch (tipoActivo) {
        case "bitacora-movimientos":
          return ok(
            api.GET("/reportes/bitacora-movimientos", {
              params: { query: { ...qFecha, categoria: catMov, usuario_id: usuarioId || undefined, q: qTexto.trim() || undefined } },
              headers: headersExtra,
            }),
          );
        case "movimientos-inventario":
          return ok(
            api.GET("/reportes/movimientos-inventario", {
              params: { query: { ...qFecha, tipo: tipoInvMov || undefined, usuario_id: usuarioId || undefined, q: qTexto.trim() || undefined } },
              headers: headersExtra,
            }),
          );
        case "movimientos-caja":
          return ok(
            api.GET("/reportes/movimientos-caja", {
              params: {
                query: {
                  ...qFecha,
                  tipo: tipoCaja || undefined,
                  estado: estadoCaja || undefined,
                  metodo_pago_id: metodoPagoId || undefined,
                  usuario_id: usuarioId || undefined,
                },
              },
              headers: headersExtra,
            }),
          );
        case "devoluciones":
          return ok(
            api.GET("/reportes/devoluciones", {
              params: { query: { ...qFecha, usuario_id: usuarioId || undefined } },
              headers: headersExtra,
            }),
          );
        case "ajustes-transferencias":
          return ok(
            api.GET("/reportes/ajustes-transferencias", {
              params: { query: { ...qFecha, clase: claseAjTr } },
              headers: headersExtra,
            }),
          );
        case "producciones":
          return ok(
            api.GET("/reportes/producciones", {
              params: { query: { ...qFecha, usuario_id: usuarioId || undefined } },
              headers: headersExtra,
            }),
          );
        case "resumen-financiero":
          return ok(
            api.GET("/reportes/resumen-financiero", {
              params: { query: { ...qFecha, usuario_id: usuarioId || undefined, metodo_pago_id: metodoPagoId || undefined } },
              headers: headersExtra,
            }),
          );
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
        case "cuentas-por-pagar":
          return ok(
            api.GET("/reportes/cuentas-por-pagar", {
              params: { query: { ...qFecha, proveedor_id: proveedorId || undefined, estado: estadoCxp || undefined } },
              headers: headersExtra,
            }),
          );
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
      if ((tipoActivo === "compras" || tipoActivo === "cuentas-por-pagar") && proveedorId) qs.set("proveedor_id", proveedorId);
      if (tipoActivo === "cuentas-por-pagar" && estadoCxp) qs.set("estado", estadoCxp);
      if (usuarioId) qs.set("usuario_id", usuarioId);
      if (metodoPagoId) qs.set("metodo_pago_id", metodoPagoId);
      if (tipoActivo === "bitacora-movimientos") qs.set("categoria", catMov);
      if (tipoActivo === "movimientos-inventario" && tipoInvMov) qs.set("tipo", tipoInvMov);
      if (tipoActivo === "movimientos-caja") {
        if (tipoCaja) qs.set("tipo", tipoCaja);
        if (estadoCaja) qs.set("estado", estadoCaja);
      }
      if (tipoActivo === "ajustes-transferencias") qs.set("clase", claseAjTr);
      if ((tipoActivo === "bitacora-movimientos" || tipoActivo === "movimientos-inventario") && qTexto.trim()) {
        qs.set("q", qTexto.trim());
      }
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
        titulo="Centro de reportes y movimientos"
        descripcion={`${visibles.length} reportes clasificados por categoría (sucursal o consolidado)`}
        acciones={
          <div className="ocultar-impresion flex items-center gap-2">
            <Boton variante="secundario" onClick={() => window.print()} disabled={query.isPending || !query.data}>
              <Printer className="size-4" /> Imprimir / PDF
            </Boton>
            <Boton onClick={exportarCSV} disabled={exportando || query.isPending}>
              <Download className="size-4" /> {exportando ? "Exportando…" : "Exportar CSV"}
            </Boton>
          </div>
        }
      />

      <Tarjeta className="ocultar-impresion mb-6">
        <div className="space-y-4">
          <div className="flex flex-wrap gap-2">
            {catsVisibles.map((cat) => (
              <button
                key={cat}
                type="button"
                onClick={() => {
                  const primero = visibles.find((r) => r.categoria === cat);
                  setCategoria(cat);
                  if (primero) setTipo(primero.id);
                }}
                className={`rounded-lg px-3.5 py-2 text-xs font-semibold transition-colors ${
                  catActiva === cat ? "bg-marca text-white shadow-sm" : "bg-superficie-alt text-tenue hover:text-tinta"
                }`}
              >
                {cat}
              </button>
            ))}
          </div>

          <div className="flex flex-wrap gap-1.5 border-t border-borde pt-3">
            {enCategoria.map((r) => (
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
            {catActiva === "Inventario" && puede("inventario.ver") && (
              <Link
                href="/reportes/productos-sucursales"
                className="inline-flex items-center gap-1.5 rounded-lg border border-marca/50 bg-superficie px-3 py-1.5 text-xs font-medium text-marca hover:bg-marca-suave"
              >
                <FileSpreadsheet className="size-3.5" /> Productos por sucursal (Excel / PDF)
              </Link>
            )}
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
                  {presets.map((p) => (
                    <button
                      key={p.id}
                      type="button"
                      onClick={() => {
                        const [d, h] = p.rango();
                        setDesde(d);
                        setHasta(h);
                      }}
                      className="rounded-md border border-borde bg-superficie-alt px-2.5 py-1.5 text-xs font-medium text-tinta hover:border-marca"
                    >
                      {p.label}
                    </button>
                  ))}
                </div>
              </>
            )}

            {tipoActivo === "bitacora-movimientos" && (
              <label className="space-y-1 text-xs text-tenue">
                Módulo
                <select value={catMov} onChange={(e) => setCatMov(e.target.value as typeof catMov)} className={`${estiloCampo} block`}>
                  <option value="TODOS">Todos</option>
                  <option value="VENTAS">Ventas</option>
                  <option value="CAJA">Caja</option>
                  <option value="INVENTARIO">Inventario</option>
                  <option value="COMPRAS">Compras</option>
                  <option value="PRODUCCION">Producción</option>
                </select>
              </label>
            )}

            {tipoActivo === "movimientos-inventario" && (
              <label className="space-y-1 text-xs text-tenue">
                Tipo mov.
                <select value={tipoInvMov} onChange={(e) => setTipoInvMov(e.target.value)} className={`${estiloCampo} block`}>
                  <option value="">Todos</option>
                  {/* Mismos tipos que movimientos_stock.tipo en la base de datos */}
                  <optgroup label="Entradas">
                    <option value="STOCK_INICIAL">Stock inicial</option>
                    <option value="COMPRA">Compra</option>
                    <option value="DEVOLUCION_VENTA">Devolución de venta</option>
                    <option value="TRANSFERENCIA_ENTRADA">Transferencia recibida</option>
                    <option value="AJUSTE_ENTRADA">Ajuste (entrada)</option>
                    <option value="PRODUCCION">Producción</option>
                  </optgroup>
                  <optgroup label="Salidas">
                    <option value="VENTA">Venta</option>
                    <option value="DEVOLUCION_COMPRA">Devolución a proveedor</option>
                    <option value="TRANSFERENCIA_SALIDA">Transferencia enviada</option>
                    <option value="AJUSTE_SALIDA">Ajuste (salida)</option>
                    <option value="MERMA">Merma</option>
                    <option value="VENCIMIENTO">Vencimiento</option>
                    <option value="CONSUMO_INTERNO">Consumo interno</option>
                    <option value="CONSUMO_PRODUCCION">Consumo en producción</option>
                    <option value="ANULACION_COMPRA">Anulación de compra</option>
                  </optgroup>
                </select>
              </label>
            )}

            {tipoActivo === "movimientos-caja" && (
              <>
                <label className="space-y-1 text-xs text-tenue">
                  Tipo
                  <select value={tipoCaja} onChange={(e) => setTipoCaja(e.target.value as typeof tipoCaja)} className={`${estiloCampo} block`}>
                    <option value="">Todos</option>
                    <option value="INGRESO">Ingresos</option>
                    <option value="EGRESO">Egresos</option>
                  </select>
                </label>
                <label className="space-y-1 text-xs text-tenue">
                  Estado
                  <select value={estadoCaja} onChange={(e) => setEstadoCaja(e.target.value as typeof estadoCaja)} className={`${estiloCampo} block`}>
                    <option value="">Todos</option>
                    <option value="REGISTRADO">Registrados</option>
                    <option value="ANULADO">Anulados</option>
                  </select>
                </label>
              </>
            )}

            {tipoActivo === "ajustes-transferencias" && (
              <label className="space-y-1 text-xs text-tenue">
                Clase
                <select value={claseAjTr} onChange={(e) => setClaseAjTr(e.target.value as typeof claseAjTr)} className={`${estiloCampo} block`}>
                  <option value="TODOS">Ajustes y transferencias</option>
                  <option value="AJUSTES">Solo ajustes</option>
                  <option value="TRANSFERENCIAS">Solo transferencias</option>
                </select>
              </label>
            )}

            {tipoActivo === "cuentas-por-pagar" && (
              <label className="space-y-1 text-xs text-tenue">
                Estado CxP
                <select value={estadoCxp} onChange={(e) => setEstadoCxp(e.target.value as typeof estadoCxp)} className={`${estiloCampo} block`}>
                  <option value="">Todos</option>
                  <option value="PENDIENTE">Pendiente</option>
                  <option value="PARCIAL">Parcial</option>
                  <option value="PAGADA">Pagada</option>
                </select>
              </label>
            )}

            {(tipoActivo === "bitacora-movimientos" || tipoActivo === "movimientos-inventario") && (
              <label className="min-w-48 space-y-1 text-xs text-tenue">
                Buscar
                <div className="relative">
                  <Search className="pointer-events-none absolute left-3 top-1/2 size-3.5 -translate-y-1/2 text-tenue" aria-hidden />
                  <input value={qTexto} onChange={(e) => setQTexto(e.target.value)} placeholder="Referencia, SKU o producto" className={`${estiloCampo} block w-full pl-8`} />
                </div>
              </label>
            )}

            {(tipoActivo === "resumen-financiero" ||
              tipoActivo === "bitacora-movimientos" ||
              tipoActivo === "movimientos-inventario" ||
              tipoActivo === "movimientos-caja" ||
              tipoActivo === "devoluciones" ||
              tipoActivo === "producciones") &&
              puede("empleados.gestionar") && (
                <label className="space-y-1 text-xs text-tenue">
                  Usuario / cajero
                  <select value={usuarioId} onChange={(e) => setUsuarioId(e.target.value)} className={`${estiloCampo} block`}>
                    <option value="">Todos</option>
                    {(empleados.data?.data ?? []).map((emp) => (
                      <option key={emp.usuario.id} value={emp.usuario.id}>
                        {[emp.usuario.nombres, emp.usuario.apellidos].filter(Boolean).join(" ")}
                      </option>
                    ))}
                  </select>
                </label>
              )}

            {(tipoActivo === "resumen-financiero" || tipoActivo === "movimientos-caja") && (
              <label className="space-y-1 text-xs text-tenue">
                Método de pago
                <select value={metodoPagoId} onChange={(e) => setMetodoPagoId(e.target.value)} className={`${estiloCampo} block`}>
                  <option value="">Todos</option>
                  {(metodosPago.data?.data ?? []).map((m) => (
                    <option key={m.id} value={m.id}>{m.nombre}</option>
                  ))}
                </select>
              </label>
            )}

            {tipoActivo === "lotes-por-vencer" && (
              <label className="space-y-1 text-xs text-tenue">
                Ventana (días)
                <input type="number" min={1} max={365} value={diasLotes} onChange={(e) => setDiasLotes(e.target.value)} className={`${estiloCampo} block w-28`} />
              </label>
            )}

            {(tipoActivo === "compras" || tipoActivo === "cuentas-por-pagar") && puede("proveedores.gestionar") && (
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
          {tipoActivo === "bitacora-movimientos" && <VistaBitacoraMovimientos d={query.data as components["schemas"]["ReporteBitacoraMovimientos"]} />}
          {tipoActivo === "movimientos-inventario" && <VistaMovimientosInventario d={query.data as components["schemas"]["ReporteMovimientosInventario"]} />}
          {tipoActivo === "movimientos-caja" && <VistaMovimientosCaja d={query.data as components["schemas"]["ReporteMovimientosCaja"]} />}
          {tipoActivo === "devoluciones" && <VistaDevoluciones d={query.data as components["schemas"]["ReporteDevoluciones"]} />}
          {tipoActivo === "ajustes-transferencias" && <VistaAjustesTransferencias d={query.data as components["schemas"]["ReporteAjustesTransferencias"]} />}
          {tipoActivo === "producciones" && <VistaProducciones d={query.data as components["schemas"]["ReporteProducciones"]} />}
          {tipoActivo === "resumen-financiero" && <VistaResumenFinanciero d={query.data as components["schemas"]["ReporteResumenFinanciero"]} />}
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
          {tipoActivo === "cuentas-por-pagar" && <VistaCuentasPorPagar d={query.data as components["schemas"]["ReporteCuentasPorPagar"]} />}
        </>
      ) : null}
    </PaginaAnimada>
  );
}
