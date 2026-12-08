"use client";

import { useEffect, useState } from "react";
import { useQuery } from "@tanstack/react-query";
import Link from "next/link";
import { Download, FileSpreadsheet, FileText, Search, X } from "lucide-react";
import { api, descargarArchivo, obtenerTexto, ok, urlAsset } from "@/lib/api/cliente";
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
import {
  compararKpis,
  exportarExcel,
  exportarPdf,
  kpisDe,
  opcionesAgrupar,
  prepararExport,
  tendencia,
  textoCelda,
  textoPeriodo,
  textoVariacion,
  type Agrupacion,
} from "./exportar";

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

function rangoPreset(id?: string): [string, string] | undefined {
  return presetsFechaLima()
    .find((p) => p.id === id)
    ?.rango();
}

// Qué reportes aceptan cada filtro (los mismos que envía la consulta)
const CON_USUARIO: TipoReporte[] = ["resumen-financiero", "bitacora-movimientos", "movimientos-inventario", "movimientos-caja", "devoluciones", "producciones"];
const CON_METODO: TipoReporte[] = ["resumen-financiero", "movimientos-caja"];
const CON_PROVEEDOR: TipoReporte[] = ["compras", "cuentas-por-pagar"];
const CON_BUSQUEDA: TipoReporte[] = ["bitacora-movimientos", "movimientos-inventario"];
// Reportes por producto/SKU: aceptan categoría y producto
const CON_CATALOGO: TipoReporte[] = ["ventas-por-producto", "inventario-valorizado", "bajo-stock", "lotes-por-vencer", "movimientos-inventario", "producciones"];

const isoUTC = (d: Date) => d.toISOString().slice(0, 10);
const fechaUTC = (iso: string) => new Date(`${iso}T12:00:00Z`);

/** Mismo día del mes, n meses atrás (ajustado al último día si no existe). */
function mesesAtras(iso: string, n: number) {
  const [y, m, d] = iso.split("-").map(Number);
  const ultimo = new Date(Date.UTC(y, m - 1 - n + 1, 0, 12)).getUTCDate();
  return isoUTC(new Date(Date.UTC(y, m - 1 - n, Math.min(d, ultimo), 12)));
}

/**
 * Periodo anterior para comparar: con "Este mes"/"Mes anterior" los mismos días del
 * mes previo, con "Este año" el mismo tramo del año pasado; si no, el mismo número
 * de días inmediatamente antes.
 */
function periodoAnterior(desde: string, hasta: string, preset: string): { desde: string; hasta: string } | null {
  if (!desde || !hasta || desde > hasta) return null;
  if (preset === "mes" || preset === "mes_anterior") return { desde: mesesAtras(desde, 1), hasta: mesesAtras(hasta, 1) };
  if (preset === "anio") return { desde: mesesAtras(desde, 12), hasta: mesesAtras(hasta, 12) };
  const dias = Math.round((fechaUTC(hasta).getTime() - fechaUTC(desde).getTime()) / 86400000) + 1;
  const fin = fechaUTC(desde);
  fin.setUTCDate(fin.getUTCDate() - 1);
  const ini = new Date(fin);
  ini.setUTCDate(ini.getUTCDate() - (dias - 1));
  return { desde: isoUTC(ini), hasta: isoUTC(fin) };
}

const MODULOS = { TODOS: "Todos", VENTAS: "Ventas", CAJA: "Caja", INVENTARIO: "Inventario", COMPRAS: "Compras", PRODUCCION: "Producción" } as const;
const CLASES_AJTR = { TODOS: "Ajustes y transferencias", AJUSTES: "Solo ajustes", TRANSFERENCIAS: "Solo transferencias" } as const;
const TIPOS_CAJA = { "": "Todos", INGRESO: "Ingresos", EGRESO: "Egresos" } as const;
const ESTADOS_CAJA = { "": "Todos", REGISTRADO: "Registrados", ANULADO: "Anulados" } as const;
const ESTADOS_CXP = { "": "Todos", PENDIENTE: "Pendiente", PARCIAL: "Parcial", PAGADA: "Pagada", ANULADA: "Anulada" } as const;
const TIPOS_MOV_INV: Record<string, string> = {
  STOCK_INICIAL: "Stock inicial",
  COMPRA: "Compra",
  DEVOLUCION_VENTA: "Devolución de venta",
  TRANSFERENCIA_ENTRADA: "Transferencia recibida",
  AJUSTE_ENTRADA: "Ajuste (entrada)",
  PRODUCCION: "Producción",
  VENTA: "Venta",
  DEVOLUCION_COMPRA: "Devolución a proveedor",
  TRANSFERENCIA_SALIDA: "Transferencia enviada",
  AJUSTE_SALIDA: "Ajuste (salida)",
  MERMA: "Merma",
  VENCIMIENTO: "Vencimiento",
  CONSUMO_INTERNO: "Consumo interno",
  CONSUMO_PRODUCCION: "Consumo en producción",
  ANULACION_COMPRA: "Anulación de compra",
};

/** Devuelve v si es una de las claves permitidas; si no, el valor por defecto. */
function elegir<K extends string>(v: string | undefined, opciones: Record<K, string>, defecto: K): K {
  return v !== undefined && Object.prototype.hasOwnProperty.call(opciones, v) ? (v as K) : defecto;
}

// ---- Filtros recordados (localStorage) y compartibles (URL)
const CLAVE_FILTROS = "culturafit:reportes:filtros:v1";

type FiltrosGuardados = {
  tipo?: string;
  consolidado?: boolean;
  preset?: string;
  desde?: string;
  hasta?: string;
  diasLotes?: string;
  proveedorId?: string;
  usuarioId?: string;
  metodoPagoId?: string;
  catMov?: string;
  tipoInvMov?: string;
  tipoCaja?: string;
  estadoCaja?: string;
  claseAjTr?: string;
  estadoCxp?: string;
  qTexto?: string;
  sedes?: string;
  categoriaId?: string;
  productoId?: string;
  productoNombre?: string;
  comparar?: string;
  agrupar?: string;
};

const PARAMS_URL: Record<keyof FiltrosGuardados, string> = {
  tipo: "r",
  consolidado: "alcance",
  preset: "periodo",
  desde: "desde",
  hasta: "hasta",
  diasLotes: "dias",
  proveedorId: "proveedor",
  usuarioId: "usuario",
  metodoPagoId: "metodo",
  catMov: "modulo",
  tipoInvMov: "tipo_mov",
  tipoCaja: "tipo_caja",
  estadoCaja: "estado_caja",
  claseAjTr: "clase",
  estadoCxp: "estado_cxp",
  qTexto: "q",
  sedes: "sedes",
  categoriaId: "categoria",
  productoId: "producto",
  productoNombre: "producto_nombre",
  comparar: "comparar",
  agrupar: "subtotales",
};
const POR_DEFECTO: Partial<Record<keyof FiltrosGuardados, string>> = { diasLotes: "60", catMov: "TODOS", claseAjTr: "TODOS" };

/** Un enlace compartido (?r=…) manda; si no, los últimos filtros usados en este navegador. */
function leerFiltrosGuardados(): FiltrosGuardados {
  if (typeof window === "undefined") return {};
  const url = new URLSearchParams(window.location.search);
  if (url.has("r")) {
    const f: FiltrosGuardados = {};
    for (const [k, p] of Object.entries(PARAMS_URL) as [keyof FiltrosGuardados, string][]) {
      const v = url.get(p);
      if (v === null) continue;
      if (k === "consolidado") f.consolidado = v === "todas";
      else f[k] = v;
    }
    return f;
  }
  try {
    return JSON.parse(localStorage.getItem(CLAVE_FILTROS) ?? "{}") as FiltrosGuardados;
  } catch {
    return {};
  }
}

function guardarFiltros(f: FiltrosGuardados) {
  try {
    localStorage.setItem(CLAVE_FILTROS, JSON.stringify(f));
  } catch {
    // Sin almacenamiento (modo privado): solo se pierde el recordatorio
  }
  const url = new URLSearchParams();
  for (const [k, p] of Object.entries(PARAMS_URL) as [keyof FiltrosGuardados, string][]) {
    const v = f[k];
    if (k === "consolidado") {
      if (v) url.set(p, "todas");
      continue;
    }
    // Con un periodo relativo (Este mes…) no se fijan las fechas: el enlace sigue vigente
    if ((k === "desde" || k === "hasta") && f.preset) continue;
    if (typeof v === "string" && v !== "" && v !== POR_DEFECTO[k]) url.set(p, v);
  }
  const nueva = `${window.location.pathname}?${url.toString()}`;
  if (nueva !== `${window.location.pathname}${window.location.search}`) window.history.replaceState(window.history.state, "", nueva);
}

type ChipFiltro = { clave: string; etiqueta: string; valor: string; quitar?: () => void };

export default function PaginaReportes() {
  const { id: sucursalId, cabecera, sesion } = useSucursal();
  const puede = (p: string) => tienePermiso(sesion, p);
  const visibles = REPORTES.filter((r) => puede(r.permiso));

  // Últimos filtros usados (o los del enlace compartido)
  const [inicial] = useState(leerFiltrosGuardados);
  const defInicial = REPORTES.find((r) => r.id === inicial.tipo);
  const rangoInicial = rangoPreset(inicial.preset);
  const [categoria, setCategoria] = useState<CategoriaReporte>(() => defInicial?.categoria ?? visibles[0]?.categoria ?? "Movimientos");
  const [tipo, setTipo] = useState<TipoReporte>(() => defInicial?.id ?? visibles[0]?.id ?? "bitacora-movimientos");
  const [consolidado, setConsolidado] = useState(() => inicial.consolidado ?? false);
  const [preset, setPreset] = useState(() => (rangoInicial ? inicial.preset! : inicial.desde || inicial.hasta ? "" : "mes"));
  const [desde, setDesde] = useState(() => rangoInicial?.[0] ?? inicial.desde ?? `${hoyLima().slice(0, 8)}01`);
  const [hasta, setHasta] = useState(() => rangoInicial?.[1] ?? inicial.hasta ?? hoyLima());
  const [diasLotes, setDiasLotes] = useState(() => inicial.diasLotes ?? "60");
  const [proveedorId, setProveedorId] = useState(() => inicial.proveedorId ?? "");
  const [usuarioId, setUsuarioId] = useState(() => inicial.usuarioId ?? "");
  const [metodoPagoId, setMetodoPagoId] = useState(() => inicial.metodoPagoId ?? "");
  const [catMov, setCatMov] = useState(() => elegir(inicial.catMov, MODULOS, "TODOS"));
  const [tipoInvMov, setTipoInvMov] = useState(() => (inicial.tipoInvMov && TIPOS_MOV_INV[inicial.tipoInvMov] ? inicial.tipoInvMov : ""));
  const [tipoCaja, setTipoCaja] = useState(() => elegir(inicial.tipoCaja, TIPOS_CAJA, ""));
  const [estadoCaja, setEstadoCaja] = useState(() => elegir(inicial.estadoCaja, ESTADOS_CAJA, ""));
  const [claseAjTr, setClaseAjTr] = useState(() => elegir(inicial.claseAjTr, CLASES_AJTR, "TODOS"));
  const [estadoCxp, setEstadoCxp] = useState(() => elegir(inicial.estadoCxp, ESTADOS_CXP, ""));
  const [qTexto, setQTexto] = useState(() => inicial.qTexto ?? "");
  const [sedesSel, setSedesSel] = useState<string[]>(() => (inicial.sedes ? inicial.sedes.split(",").filter(Boolean) : []));
  const [categoriaId, setCategoriaId] = useState(() => inicial.categoriaId ?? "");
  const [productoId, setProductoId] = useState(() => inicial.productoId ?? "");
  const [productoNombre, setProductoNombre] = useState(() => inicial.productoNombre ?? "");
  const [busquedaProducto, setBusquedaProducto] = useState("");
  const [comparar, setComparar] = useState(() => inicial.comparar === "1");
  const [agrupar, setAgrupar] = useState<Agrupacion | "">(() => (inicial.agrupar === "sucursal" || inicial.agrupar === "dia" ? inicial.agrupar : ""));
  const [exportando, setExportando] = useState<"xlsx" | "pdf" | "csv" | null>(null);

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

  const conCatalogo = CON_CATALOGO.includes(tipoActivo);
  const categorias = useQuery({
    queryKey: ["categorias", "filtro-reportes"],
    enabled: conCatalogo && puede("productos.ver"),
    queryFn: () => ok(api.GET("/categorias")),
  });
  const productosBuscados = useQuery({
    queryKey: ["productos-filtro-reportes", sucursalId, categoriaId, busquedaProducto.trim()],
    enabled: conCatalogo && puede("productos.ver") && !!sucursalId && busquedaProducto.trim().length >= 2,
    queryFn: () =>
      ok(api.GET("/productos", { params: { header: cabecera, query: { q: busquedaProducto.trim(), categoria_id: categoriaId || undefined, limit: 20 } } })),
  });

  // Sedes elegidas del consolidado (solo las que siguen asignadas al usuario)
  const sedesPerfil = sesion?.perfil.sucursales ?? [];
  const sedesValidas = consolidado ? sedesSel.filter((id) => sedesPerfil.some((s) => s.id === id)) : [];
  const qComunes = sedesValidas.length ? { sucursal_ids: sedesValidas } : {};
  const qCatalogo = conCatalogo ? { categoria_id: categoriaId || undefined, producto_id: productoId || undefined } : {};
  const usaFechas = !!actual?.usaFechas;
  const anterior = usaFechas && comparar ? periodoAnterior(desde, hasta, preset) : null;
  const opcionesSubtotal = opcionesAgrupar(tipoActivo);
  const agruparActivo = agrupar && opcionesSubtotal.includes(agrupar) ? agrupar : null;

  function alternarSede(id: string) {
    const todas = sedesPerfil.map((s) => s.id);
    const actuales = sedesValidas.length ? sedesValidas : todas;
    const nuevas = actuales.includes(id) ? actuales.filter((x) => x !== id) : [...actuales, id];
    if (!nuevas.length) return; // al menos una sede
    setSedesSel(nuevas.length === todas.length ? [] : nuevas);
  }

  const headersExtra = consolidado ? { "X-Sin-Sucursal": "1" } : undefined;
  const claveReporte = [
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
      sedesValidas.join(","),
      conCatalogo ? categoriaId : "",
      conCatalogo ? productoId : "",
  ];
  const query = useQuery({
    queryKey: claveReporte,
    enabled: visibles.length > 0 && !!sucursalId,
    queryFn: () => cargarReporte(desde, hasta),
  });

  /** Consulta el reporte activo con los filtros actuales para un rango (el elegido o el anterior). */
  async function cargarReporte(rDesde: string, rHasta: string) {
      const qFecha = { desde: rDesde || undefined, hasta: rHasta || undefined, ...qComunes, ...qCatalogo };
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
          return ok(api.GET("/reportes/inventario-valorizado", { params: { query: { ...qComunes, ...qCatalogo } }, headers: headersExtra }));
        case "bajo-stock":
          return ok(api.GET("/reportes/bajo-stock", { params: { query: { ...qComunes, ...qCatalogo } }, headers: headersExtra }));
        case "lotes-por-vencer":
          return ok(api.GET("/reportes/lotes-por-vencer", { params: { query: { dias: Number(diasLotes) || 60, ...qComunes, ...qCatalogo } }, headers: headersExtra }));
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
  }

  // Mismo reporte en el periodo anterior, para comparar indicadores
  const queryAnterior = useQuery({
    queryKey: [...claveReporte, "anterior", anterior?.desde, anterior?.hasta],
    enabled: visibles.length > 0 && !!sucursalId && !!anterior,
    queryFn: () => cargarReporte(anterior!.desde, anterior!.hasta),
  });

  useEffect(() => {
    if (!sesion) return; // aún sin sesión: no pisar lo guardado
    guardarFiltros({
      tipo: tipoActivo,
      consolidado,
      preset,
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
      sedes: sedesSel.join(","),
      categoriaId,
      productoId,
      productoNombre: productoId ? productoNombre : "",
      comparar: comparar ? "1" : "",
      agrupar,
    });
  }, [
    sesion, tipoActivo, consolidado, preset, desde, hasta, diasLotes, proveedorId, usuarioId, metodoPagoId, catMov, tipoInvMov,
    tipoCaja, estadoCaja, claseAjTr, estadoCxp, qTexto, sedesSel, categoriaId, productoId, productoNombre, comparar, agrupar,
  ]);

  // Filtros que de verdad aplican al reporte activo (para los chips y para el encabezado de Excel/PDF)
  const chips: ChipFiltro[] = [];
  if (tipoActivo === "bitacora-movimientos" && catMov !== "TODOS") chips.push({ clave: "modulo", etiqueta: "Módulo", valor: MODULOS[catMov], quitar: () => setCatMov("TODOS") });
  if (tipoActivo === "movimientos-inventario" && tipoInvMov)
    chips.push({ clave: "tipo_mov", etiqueta: "Tipo mov.", valor: TIPOS_MOV_INV[tipoInvMov] ?? tipoInvMov, quitar: () => setTipoInvMov("") });
  if (tipoActivo === "movimientos-caja" && tipoCaja) chips.push({ clave: "tipo_caja", etiqueta: "Tipo", valor: TIPOS_CAJA[tipoCaja], quitar: () => setTipoCaja("") });
  if (tipoActivo === "movimientos-caja" && estadoCaja) chips.push({ clave: "estado_caja", etiqueta: "Estado", valor: ESTADOS_CAJA[estadoCaja], quitar: () => setEstadoCaja("") });
  if (tipoActivo === "ajustes-transferencias" && claseAjTr !== "TODOS")
    chips.push({ clave: "clase", etiqueta: "Clase", valor: CLASES_AJTR[claseAjTr], quitar: () => setClaseAjTr("TODOS") });
  if (tipoActivo === "cuentas-por-pagar" && estadoCxp) chips.push({ clave: "estado_cxp", etiqueta: "Estado CxP", valor: ESTADOS_CXP[estadoCxp], quitar: () => setEstadoCxp("") });
  if (CON_BUSQUEDA.includes(tipoActivo) && qTexto.trim()) chips.push({ clave: "q", etiqueta: "Búsqueda", valor: `“${qTexto.trim()}”`, quitar: () => setQTexto("") });
  if (CON_USUARIO.includes(tipoActivo) && usuarioId) {
    const emp = empleados.data?.data.find((e) => e.usuario.id === usuarioId);
    const nombre = emp ? [emp.usuario.nombres, emp.usuario.apellidos].filter(Boolean).join(" ") : "Seleccionado";
    chips.push({ clave: "usuario", etiqueta: "Usuario", valor: nombre, quitar: () => setUsuarioId("") });
  }
  if (CON_METODO.includes(tipoActivo) && metodoPagoId)
    chips.push({
      clave: "metodo",
      etiqueta: "Método de pago",
      valor: metodosPago.data?.data.find((m) => m.id === metodoPagoId)?.nombre ?? "Seleccionado",
      quitar: () => setMetodoPagoId(""),
    });
  if (CON_PROVEEDOR.includes(tipoActivo) && proveedorId)
    chips.push({
      clave: "proveedor",
      etiqueta: "Proveedor",
      valor: proveedores.data?.data.find((p) => p.id === proveedorId)?.razon_social ?? "Seleccionado",
      quitar: () => setProveedorId(""),
    });
  if (sedesValidas.length)
    chips.push({
      clave: "sedes",
      etiqueta: sedesValidas.length === 1 ? "Sede" : "Sedes",
      valor: sedesValidas.map((id) => sedesPerfil.find((s) => s.id === id)?.nombre ?? "?").join(", "),
      quitar: () => setSedesSel([]),
    });
  if (conCatalogo && categoriaId)
    chips.push({
      clave: "categoria",
      etiqueta: "Categoría",
      valor: categorias.data?.data.find((c) => c.id === categoriaId)?.nombre ?? "Seleccionada",
      quitar: () => setCategoriaId(""),
    });
  if (conCatalogo && productoId)
    chips.push({
      clave: "producto",
      etiqueta: "Producto",
      valor: productoNombre || "Seleccionado",
      quitar: () => {
        setProductoId("");
        setProductoNombre("");
      },
    });
  if (tipoActivo === "lotes-por-vencer")
    chips.push({ clave: "dias", etiqueta: "Vencen en", valor: `${Number(diasLotes) || 60} días o menos`, quitar: diasLotes !== "60" ? () => setDiasLotes("60") : undefined });

  function limpiarFiltros() {
    setCatMov("TODOS");
    setTipoInvMov("");
    setTipoCaja("");
    setEstadoCaja("");
    setClaseAjTr("TODOS");
    setEstadoCxp("");
    setQTexto("");
    setUsuarioId("");
    setMetodoPagoId("");
    setProveedorId("");
    setDiasLotes("60");
    setSedesSel([]);
    setCategoriaId("");
    setProductoId("");
    setProductoNombre("");
    setBusquedaProducto("");
  }

  const kpisComparados = anterior && query.data && queryAnterior.data ? compararKpis(kpisDe(query.data), queryAnterior.data) : [];

  const nombreSucursal = sesion?.perfil.sucursales.find((s) => s.id === sucursalId)?.nombre;
  const textoAlcance = consolidado
    ? sedesValidas.length
      ? `Consolidado: ${sedesValidas.map((id) => sedesPerfil.find((s) => s.id === id)?.nombre ?? "?").join(", ")}`
      : "Consolidado (todas las sedes)"
    : (nombreSucursal ?? "Sucursal activa");
  const periodoVisible = actual?.usaFechas ? textoPeriodo({ desde: desde || null, hasta: hasta || null }) : "Situación actual";

  if (visibles.length === 0) {
    return <PaginaAnimada><Encabezado titulo="Reportes" /><Vacio texto="Tu rol no tiene permiso para ver reportes" /></PaginaAnimada>;
  }

  /** Mismos filtros que la consulta en pantalla, para pedir el CSV completo al backend. */
  function parametrosExport() {
      const qs = new URLSearchParams({ formato: "csv" });
      if (actual?.usaFechas) {
        if (desde) qs.set("desde", desde);
        if (hasta) qs.set("hasta", hasta);
      }
      if (tipoActivo === "lotes-por-vencer" && diasLotes) qs.set("dias", diasLotes);
      if ((tipoActivo === "compras" || tipoActivo === "cuentas-por-pagar") && proveedorId) qs.set("proveedor_id", proveedorId);
      if (tipoActivo === "cuentas-por-pagar" && estadoCxp) qs.set("estado", estadoCxp);
      if (usuarioId && CON_USUARIO.includes(tipoActivo)) qs.set("usuario_id", usuarioId);
      if (metodoPagoId && CON_METODO.includes(tipoActivo)) qs.set("metodo_pago_id", metodoPagoId);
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
      if (sedesValidas.length) qs.set("sucursal_ids", sedesValidas.join(","));
      if (conCatalogo && categoriaId) qs.set("categoria_id", categoriaId);
      if (conCatalogo && productoId) qs.set("producto_id", productoId);
      return qs;
  }

  async function exportar(formato: "xlsx" | "pdf" | "csv") {
    setExportando(formato);
    try {
      const ruta = `/reportes/${tipoActivo}?${parametrosExport().toString()}`;
      if (formato === "csv") {
        await descargarArchivo(ruta, `${tipoActivo}.csv`, { sinSucursal: consolidado });
        avisar("CSV descargado");
        return;
      }
      const csv = await obtenerTexto(ruta, { sinSucursal: consolidado });
      const dataAnterior = anterior ? (queryAnterior.data ?? (await cargarReporte(anterior.desde, anterior.hasta))) : undefined;
      const perfil = sesion?.perfil;
      const datos = prepararExport({
        tipo: tipoActivo,
        titulo: actual?.titulo ?? "Reporte",
        csv,
        data: query.data,
        empresa: perfil?.empresa.nombre_comercial ?? "Cultura Fit",
        logoUrl: urlAsset(perfil?.empresa.logo_url),
        alcance: textoAlcance,
        desde: actual?.usaFechas ? desde || null : null,
        hasta: actual?.usaFechas ? hasta || null : null,
        filtros: chips.map((c) => ({ etiqueta: c.etiqueta, valor: c.valor })),
        usuario: perfil ? [perfil.usuario.nombres, perfil.usuario.apellidos].filter(Boolean).join(" ") : "",
        dataAnterior,
        periodoAnterior: anterior,
        agrupar: agruparActivo,
      });
      if (formato === "xlsx") exportarExcel(datos);
      else await exportarPdf(datos);
      avisar(formato === "xlsx" ? "Excel descargado" : "PDF descargado");
    } catch (e) {
      avisar(e instanceof Error ? e.message : "No se pudo exportar el reporte", "error");
    } finally {
      setExportando(null);
    }
  }

  return (
    <PaginaAnimada>
      <Encabezado
        titulo="Centro de reportes y movimientos"
        descripcion={`${visibles.length} reportes clasificados por categoría (sucursal o consolidado)`}
        acciones={
          <div className="ocultar-impresion flex items-center gap-2">
            <Boton variante="fantasma" onClick={() => exportar("csv")} disabled={!!exportando || query.isPending} title="Datos sin formato, para otros sistemas">
              <Download className="size-4" /> {exportando === "csv" ? "Exportando…" : "CSV"}
            </Boton>
            <Boton variante="secundario" onClick={() => exportar("pdf")} disabled={!!exportando || !query.data} title="PDF con encabezado, indicadores y totales">
              <FileText className="size-4" /> {exportando === "pdf" ? "Generando…" : "PDF"}
            </Boton>
            <Boton onClick={() => exportar("xlsx")} disabled={!!exportando || !query.data} title="Excel con hoja de resumen, detalle y totales">
              <FileSpreadsheet className="size-4" /> {exportando === "xlsx" ? "Generando…" : "Excel"}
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

            {consolidado && sedesPerfil.length > 1 && (
              <div className="space-y-1 text-xs text-tenue">
                Sedes
                <details className="relative">
                  <summary className={`${estiloCampo} block min-w-40 cursor-pointer list-none text-tinta`}>
                    {sedesValidas.length ? `${sedesValidas.length} de ${sedesPerfil.length} sedes` : `Todas (${sedesPerfil.length})`}
                  </summary>
                  <div className="absolute left-0 z-20 mt-1 w-64 rounded-lg border border-borde bg-superficie p-1.5 shadow-lg">
                    {sedesPerfil.map((s) => (
                      <label key={s.id} className="flex cursor-pointer items-center gap-2 rounded-md px-2 py-1.5 text-sm text-tinta hover:bg-superficie-alt">
                        <input
                          type="checkbox"
                          className="accent-marca"
                          checked={!sedesValidas.length || sedesValidas.includes(s.id)}
                          onChange={() => alternarSede(s.id)}
                        />
                        {s.nombre}
                      </label>
                    ))}
                    {sedesValidas.length > 0 && (
                      <button type="button" onClick={() => setSedesSel([])} className="mt-1 w-full rounded-md px-2 py-1.5 text-left text-xs font-medium text-marca hover:bg-marca-suave">
                        Marcar todas
                      </button>
                    )}
                  </div>
                </details>
              </div>
            )}

            {actual?.usaFechas && (
              <>
                <label className="space-y-1 text-xs text-tenue">Desde<input type="date" value={desde} onChange={(e) => { setDesde(e.target.value); setPreset(""); }} className={`${estiloCampo} block`} /></label>
                <label className="space-y-1 text-xs text-tenue">Hasta<input type="date" value={hasta} onChange={(e) => { setHasta(e.target.value); setPreset(""); }} className={`${estiloCampo} block`} /></label>
                <div className="flex flex-wrap gap-1.5 pb-1">
                  {presets.map((p) => (
                    <button
                      key={p.id}
                      type="button"
                      onClick={() => {
                        const [d, h] = p.rango();
                        setDesde(d);
                        setHasta(h);
                        setPreset(p.id);
                      }}
                      aria-pressed={preset === p.id}
                      className={`rounded-md border px-2.5 py-1.5 text-xs font-medium hover:border-marca ${
                        preset === p.id ? "border-marca bg-marca-suave text-marca" : "border-borde bg-superficie-alt text-tinta"
                      }`}
                    >
                      {p.label}
                    </button>
                  ))}
                </div>
                <label className="flex items-center gap-2 pb-2 text-xs font-medium text-tinta" title={anterior ? `Periodo anterior: ${textoPeriodo(anterior)}` : undefined}>
                  <input type="checkbox" className="accent-marca" checked={comparar} onChange={(e) => setComparar(e.target.checked)} />
                  Comparar con periodo anterior
                </label>
              </>
            )}

            {conCatalogo && puede("productos.ver") && (
              <>
                <label className="space-y-1 text-xs text-tenue">
                  Categoría
                  <select value={categoriaId} onChange={(e) => setCategoriaId(e.target.value)} className={`${estiloCampo} block`}>
                    <option value="">Todas</option>
                    {(categorias.data?.data ?? []).map((c) => (
                      <option key={c.id} value={c.id}>
                        {c.nombre}
                      </option>
                    ))}
                  </select>
                </label>
                <label className="min-w-52 space-y-1 text-xs text-tenue">
                  Producto
                  <input
                    list="productos-reporte"
                    value={productoId ? productoNombre : busquedaProducto}
                    onChange={(e) => {
                      const v = e.target.value;
                      const elegido = productosBuscados.data?.data.find((x) => x.nombre === v);
                      if (elegido) {
                        setProductoId(elegido.id);
                        setProductoNombre(elegido.nombre);
                        setBusquedaProducto("");
                      } else {
                        setProductoId("");
                        setProductoNombre("");
                        setBusquedaProducto(v);
                      }
                    }}
                    placeholder="Escribe al menos 2 letras"
                    className={`${estiloCampo} block w-full`}
                  />
                  <datalist id="productos-reporte">
                    {(productosBuscados.data?.data ?? []).map((x) => (
                      <option key={x.id} value={x.nombre} />
                    ))}
                  </datalist>
                </label>
              </>
            )}

            {opcionesSubtotal.length > 0 && (
              <label className="space-y-1 text-xs text-tenue" title="Agrupa el detalle del PDF y agrega una hoja de subtotales al Excel">
                Subtotales al exportar
                <select value={agrupar} onChange={(e) => setAgrupar(e.target.value === "sucursal" || e.target.value === "dia" ? e.target.value : "")} className={`${estiloCampo} block`}>
                  <option value="">Sin subtotales</option>
                  {opcionesSubtotal.includes("sucursal") && <option value="sucursal">Por sede</option>}
                  {opcionesSubtotal.includes("dia") && <option value="dia">Por día</option>}
                </select>
              </label>
            )}

            {tipoActivo === "bitacora-movimientos" && (
              <label className="space-y-1 text-xs text-tenue">
                Módulo
                <select value={catMov} onChange={(e) => setCatMov(elegir(e.target.value, MODULOS, "TODOS"))} className={`${estiloCampo} block`}>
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
                  <select value={tipoCaja} onChange={(e) => setTipoCaja(elegir(e.target.value, TIPOS_CAJA, ""))} className={`${estiloCampo} block`}>
                    <option value="">Todos</option>
                    <option value="INGRESO">Ingresos</option>
                    <option value="EGRESO">Egresos</option>
                  </select>
                </label>
                <label className="space-y-1 text-xs text-tenue">
                  Estado
                  <select value={estadoCaja} onChange={(e) => setEstadoCaja(elegir(e.target.value, ESTADOS_CAJA, ""))} className={`${estiloCampo} block`}>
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
                <select value={claseAjTr} onChange={(e) => setClaseAjTr(elegir(e.target.value, CLASES_AJTR, "TODOS"))} className={`${estiloCampo} block`}>
                  <option value="TODOS">Ajustes y transferencias</option>
                  <option value="AJUSTES">Solo ajustes</option>
                  <option value="TRANSFERENCIAS">Solo transferencias</option>
                </select>
              </label>
            )}

            {tipoActivo === "cuentas-por-pagar" && (
              <label className="space-y-1 text-xs text-tenue">
                Estado CxP
                <select value={estadoCxp} onChange={(e) => setEstadoCxp(elegir(e.target.value, ESTADOS_CXP, ""))} className={`${estiloCampo} block`}>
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

          <div className="flex flex-wrap items-center gap-2 border-t border-borde pt-3 text-xs">
            <span className="text-tenue">
              <span className="font-semibold text-tinta">{actual?.titulo}</span> · {textoAlcance} · {periodoVisible}
            </span>
            {chips.map((c) =>
              c.quitar ? (
                <button
                  key={c.clave}
                  type="button"
                  onClick={c.quitar}
                  title={`Quitar filtro: ${c.etiqueta}`}
                  className="inline-flex items-center gap-1 rounded-full border border-marca/30 bg-marca-suave px-2.5 py-1 font-medium text-marca hover:border-marca"
                >
                  {c.etiqueta}: {c.valor}
                  <X className="size-3" aria-hidden />
                </button>
              ) : (
                <span key={c.clave} className="inline-flex items-center rounded-full border border-borde bg-superficie-alt px-2.5 py-1 font-medium text-tinta">
                  {c.etiqueta}: {c.valor}
                </span>
              ),
            )}
            {chips.some((c) => c.quitar) && (
              <button type="button" onClick={limpiarFiltros} className="font-medium text-tenue underline-offset-2 hover:text-tinta hover:underline">
                Limpiar filtros
              </button>
            )}
          </div>
        </div>
      </Tarjeta>

      {anterior && query.data && (
        <Tarjeta className="mb-6" titulo={`Comparación con el periodo anterior · ${textoPeriodo(anterior)}`}>
          {queryAnterior.isPending ? (
            <p className="p-5 text-sm text-tenue">Calculando el periodo anterior…</p>
          ) : queryAnterior.error ? (
            <p className="p-5 text-sm text-red-600">No se pudo cargar el periodo anterior.</p>
          ) : kpisComparados.length ? (
            <div className="grid grid-cols-2 gap-3 p-5 sm:grid-cols-3 xl:grid-cols-6">
              {kpisComparados.map((k) => {
                const tnd = tendencia(k);
                return (
                  <div key={k.clave ?? k.etiqueta} className="rounded-lg border border-borde p-3">
                    <p className="truncate text-[11px] font-medium uppercase tracking-wide text-tenue">{k.etiqueta}</p>
                    <p className="mt-1 text-base font-semibold text-tinta">{textoCelda(k.valor, k.formato)}</p>
                    <p className={`mt-0.5 text-xs font-semibold ${tnd === "mejor" ? "text-emerald-600" : tnd === "peor" ? "text-red-600" : "text-tenue"}`}>
                      {textoVariacion(k) || "–"}
                      <span className="ml-1 font-normal text-tenue">
                        antes {k.anterior === null || k.anterior === undefined ? "sin dato" : textoCelda(k.anterior, k.formato)}
                      </span>
                    </p>
                  </div>
                );
              })}
            </div>
          ) : (
            <p className="p-5 text-sm text-tenue">Este reporte no tiene indicadores para comparar.</p>
          )}
        </Tarjeta>
      )}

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
