import { columnaExcel, crearXlsx, descargarBlob, serialExcel, TIPO_XLSX, type Celda, type Formato, type Hoja } from "@/lib/exportar-xlsx";

/**
 * Exportación de los reportes a Excel (.xlsx) y PDF con el mismo contenido:
 * encabezado (empresa, alcance, periodo, filtros), indicadores del reporte,
 * tablas de resumen y el detalle completo con su fila de totales.
 *
 * El detalle sale del CSV del backend (trae todas las filas del periodo, sin el
 * límite de la vista en pantalla); los indicadores y resúmenes, de la respuesta
 * JSON que ya está cargada en pantalla.
 */

type ColDef = {
  titulo: string;
  formato?: Formato;
  /** Suma la columna en la fila de totales. */
  sumar?: boolean;
  /** Texto largo: en el PDF se reparte en varias líneas. */
  largo?: boolean;
  ancho?: number; // ancho en Excel (caracteres)
};

const T = (titulo: string, ancho?: number, largo?: boolean): ColDef => ({ titulo, formato: "texto", ancho, largo });
const S = (titulo: string, sumar = true): ColDef => ({ titulo, formato: "soles", sumar, ancho: 14 });
const C = (titulo: string, sumar = true): ColDef => ({ titulo, formato: "cantidad", sumar, ancho: 11 });
const E = (titulo: string, sumar = true): ColDef => ({ titulo, formato: "entero", sumar, ancho: 11 });
const F = (titulo: string): ColDef => ({ titulo, formato: "fecha", ancho: 12 });
const FH = (titulo: string): ColDef => ({ titulo, formato: "fechahora", ancho: 17 });

/** Columnas del CSV de cada reporte, en el mismo orden que las escribe el backend. */
const COLUMNAS: Record<string, ColDef[]> = {
  "ventas-diarias": [F("Fecha"), T("Sucursal", 18), E("N° ventas"), S("Total"), S("Devoluciones"), S("Neto"), S("Ticket prom.", false), E("Anuladas"), S("Crédito")],
  "ventas-por-producto": [T("Producto", 36), C("Cantidad"), S("Total"), S("Costo"), S("Utilidad bruta")],
  "ventas-por-metodo": [T("Método", 20), T("Tipo", 14), E("Operaciones"), S("Total")],
  "ventas-por-empleado": [T("Colaborador", 28), E("N° ventas"), S("Total"), S("Ticket prom.", false)],
  "ventas-por-cliente": [T("Cliente", 30), T("Tipo doc.", 9), T("N° documento", 13), E("Compras"), S("Total"), S("Saldo"), FH("Última compra")],
  jornadas: [F("Fecha"), T("Sucursal", 18), T("Estado", 11), T("Abierta por", 20), T("Cerrada por", 20), S("Monto inicial"), E("N° ventas"), S("Total")],
  "turnos-arqueos": [T("Sucursal", 18), T("Caja", 14), T("Cajero", 20), T("Estado", 11), FH("Apertura"), S("Inicial", false), S("Esperado"), S("Declarado"), S("Diferencia"), S("Ingresos"), S("Egresos")],
  "inventario-valorizado": [T("Sucursal", 18), T("SKU", 14), T("Producto", 34), T("Unidad", 9), C("Cantidad"), S("Costo prom.", false), S("Valor total")],
  "bajo-stock": [T("Sucursal", 18), T("SKU", 14), T("Producto", 34), T("Unidad", 9), C("Actual", false), C("Mínimo", false), C("Máximo", false), C("Sugerido")],
  "lotes-por-vencer": [T("Sucursal", 18), T("Lote", 14), F("Vencimiento"), E("Días rest.", false), T("SKU", 14), T("Producto", 32), C("Cantidad"), T("Estado", 12)],
  compras: [T("Sucursal", 18), F("Fecha"), T("Documento", 12), T("Serie", 8), T("Número", 10), T("Proveedor", 28), T("Estado", 11), T("Condición", 11), S("Total")],
  "resumen-financiero": [
    T("N° ticket", 14), F("Fecha"), T("Hora", 9), T("Sucursal", 16), T("Cajero", 20), T("Rol", 12), T("Cliente", 22), T("DNI/RUC", 12),
    T("Método de pago", 16), S("Subtotal"), S("Descuento"), S("Total neto"), C("Artículos"), T("Detalle de productos", 60, true),
  ],
  "bitacora-movimientos": [FH("Fecha"), T("Sucursal", 16), T("Módulo", 12), T("Subtipo", 16), T("Referencia", 16), T("Descripción", 40, true), T("Usuario", 18), S("Monto", false), C("Cantidad", false), T("Estado", 11)],
  "movimientos-inventario": [
    FH("Fecha"), T("Sucursal", 16), T("SKU", 12), T("Producto", 28), T("Lote", 10), T("Tipo", 18), C("Entrada"), C("Salida"), C("Saldo", false),
    S("Costo unit.", false), S("Costo total"), T("Doc. tipo", 10), T("Documento", 14), T("Usuario", 18), T("Observación", 30, true),
  ],
  "movimientos-caja": [FH("Fecha"), T("Sucursal", 16), T("Tipo", 10), T("Concepto", 20), T("Método de pago", 16), S("Monto", false), T("Estado", 11), T("Descripción", 32, true), T("Doc. ref.", 14), T("Usuario", 18)],
  devoluciones: [FH("Fecha"), T("Sucursal", 16), T("Tipo", 12), T("Ticket", 14), T("Cliente", 22), T("Motivo", 28, true), T("Reintegra stock", 9), S("Total"), S("Reembolsado"), T("Usuario", 18)],
  "ajustes-transferencias": [FH("Fecha"), T("Clase", 14), T("Número", 12), T("Subtipo", 14), T("Origen", 16), T("Destino", 16), T("Estado", 12), E("Líneas"), T("Usuario", 18), T("Motivo", 30, true)],
  producciones: [FH("Fecha"), T("Sucursal", 16), T("Producto", 28), C("Cantidad"), S("Costo unit.", false), S("Costo total"), T("Usuario", 18), T("Observación", 30, true)],
  "cuentas-por-pagar": [T("Sucursal", 16), T("Proveedor", 28), T("Documento", 16), F("Emisión"), F("Vencimiento"), T("Estado", 11), S("Monto total"), S("Pagado"), S("Saldo")],
};

/** Indicadores que pueden venir en la respuesta JSON de un reporte. */
const KPIS: Record<string, { etiqueta: string; formato: Formato }> = {
  ventas_brutas: { etiqueta: "Ventas brutas", formato: "soles" },
  total_descuentos: { etiqueta: "Descuentos", formato: "soles" },
  ventas_netas: { etiqueta: "Ventas netas", formato: "soles" },
  total_ventas: { etiqueta: "Total ventas", formato: "soles" },
  cantidad_ventas: { etiqueta: "N° de ventas", formato: "entero" },
  ticket_promedio: { etiqueta: "Ticket promedio", formato: "soles" },
  devoluciones: { etiqueta: "Devoluciones", formato: "soles" },
  anuladas: { etiqueta: "Ventas anuladas", formato: "entero" },
  gastos_operativos: { etiqueta: "Gastos operativos", formato: "soles" },
  gastos_descuentos: { etiqueta: "Gastos por descuentos", formato: "soles" },
  total_gastos: { etiqueta: "Total gastos", formato: "soles" },
  utilidad_neta: { etiqueta: "Utilidad neta", formato: "soles" },
  margen_rentabilidad: { etiqueta: "Margen", formato: "porcentaje" },
  clientes_activos: { etiqueta: "Clientes activos", formato: "entero" },
  total_vendido: { etiqueta: "Total vendido", formato: "soles" },
  total_cobrado: { etiqueta: "Total cobrado", formato: "soles" },
  total_unidades: { etiqueta: "Unidades", formato: "cantidad" },
  total_valorizado: { etiqueta: "Valor total", formato: "soles" },
  total_compras: { etiqueta: "Total compras", formato: "soles" },
  total_facturado: { etiqueta: "Total facturado", formato: "soles" },
  total_pagado: { etiqueta: "Total pagado", formato: "soles" },
  saldo_pendiente: { etiqueta: "Saldo pendiente", formato: "soles" },
  total_registros: { etiqueta: "Registros", formato: "entero" },
  total_entradas: { etiqueta: "Unidades de entrada", formato: "cantidad" },
  total_salidas: { etiqueta: "Unidades de salida", formato: "cantidad" },
  total_ingresos: { etiqueta: "Ingresos", formato: "soles" },
  total_egresos: { etiqueta: "Egresos", formato: "soles" },
  neto: { etiqueta: "Neto", formato: "soles" },
  total_devuelto: { etiqueta: "Total devuelto", formato: "soles" },
  total_reembolsado: { etiqueta: "Total reembolsado", formato: "soles" },
  cantidad: { etiqueta: "N° de devoluciones", formato: "entero" },
  total_ajustes: { etiqueta: "Ajustes", formato: "entero" },
  total_transferencias: { etiqueta: "Transferencias", formato: "entero" },
  total_tandas: { etiqueta: "Tandas", formato: "entero" },
  costo_total: { etiqueta: "Costo total", formato: "soles" },
};

/** Indicadores donde subir es malo (gastos, devoluciones…): la variación se colorea al revés. */
const MENOS_ES_MEJOR = new Set([
  "total_descuentos",
  "devoluciones",
  "anuladas",
  "gastos_operativos",
  "gastos_descuentos",
  "total_gastos",
  "total_egresos",
  "saldo_pendiente",
  "total_devuelto",
  "total_reembolsado",
  "cantidad",
]);

export type Kpi = {
  clave?: string;
  etiqueta: string;
  valor: number;
  formato: Formato;
  /** Valor del periodo anterior (comparación); undefined si no se comparó. */
  anterior?: number | null;
  menosEsMejor?: boolean;
};

/** Indicadores de la respuesta JSON de un reporte, en el orden en que vienen. */
export function kpisDe(data: unknown): Kpi[] {
  const kpis: Kpi[] = [];
  for (const [k, v] of Object.entries((data ?? {}) as Record<string, unknown>)) {
    const def = KPIS[k];
    if (!def || Array.isArray(v) || (typeof v !== "number" && typeof v !== "string")) continue;
    let n = Number(v);
    if (!Number.isFinite(n)) continue;
    if (def.formato === "porcentaje") n /= 100;
    kpis.push({ clave: k, etiqueta: def.etiqueta, valor: n, formato: def.formato, menosEsMejor: MENOS_ES_MEJOR.has(k) });
  }
  return kpis;
}

/** Agrega a cada indicador su valor del periodo anterior. */
export function compararKpis(actuales: Kpi[], dataAnterior: unknown): Kpi[] {
  const previos = new Map(kpisDe(dataAnterior).map((k) => [k.clave, k.valor]));
  return actuales.map((k) => ({ ...k, anterior: k.clave ? (previos.get(k.clave) ?? null) : null }));
}

/** Variación legible: % relativo, o puntos porcentuales si el indicador ya es un %. */
export function textoVariacion(k: Kpi): string {
  if (k.anterior === null || k.anterior === undefined) return "";
  const dif = k.valor - k.anterior;
  const signo = dif > 0 ? "+" : dif < 0 ? "-" : "";
  if (k.formato === "porcentaje") return `${signo}${Math.abs(dif * 100).toLocaleString("es-PE", { maximumFractionDigits: 1 })} pp`;
  if (k.anterior === 0) return k.valor === 0 ? "sin cambio" : "nuevo";
  const pct = (dif / Math.abs(k.anterior)) * 100;
  if (Math.abs(pct) < 0.05) return "sin cambio";
  return `${signo}${Math.abs(pct).toLocaleString("es-PE", { maximumFractionDigits: 1 })}%`;
}

/** Variación relativa como fracción (para Excel); null si no aplica. */
function variacionRelativa(k: Kpi): number | null {
  if (k.anterior === null || k.anterior === undefined || k.anterior === 0 || k.formato === "porcentaje") return null;
  return (k.valor - k.anterior) / Math.abs(k.anterior);
}

/** "mejor" / "peor" según el sentido del indicador; null si no hay cambio o comparación. */
export function tendencia(k: Kpi): "mejor" | "peor" | null {
  if (k.anterior === null || k.anterior === undefined || k.valor === k.anterior) return null;
  const sube = k.valor > k.anterior;
  return sube !== !!k.menosEsMejor ? "mejor" : "peor";
}

/** Agrupación de subtotales del detalle. */
export type Agrupacion = "sucursal" | "dia";

/** Agrupaciones posibles según las columnas del reporte. */
export function opcionesAgrupar(tipo: string): Agrupacion[] {
  const cols = COLUMNAS[tipo] ?? [];
  const res: Agrupacion[] = [];
  if (cols.some((c) => c.titulo === "Sucursal")) res.push("sucursal");
  if (cols.some((c) => c.formato === "fecha" || c.formato === "fechahora")) res.push("dia");
  return res;
}
export type Tabla = { titulo: string; columnas: ColDef[]; filas: Celda[][] };

export type DatosExport = {
  tipo: string;
  titulo: string;
  empresa: string;
  logoUrl?: string | null;
  alcance: string;
  /** null en reportes sin rango de fechas (inventario, bajo stock…). */
  desde: string | null;
  hasta: string | null;
  filtros: { etiqueta: string; valor: string }[];
  usuario: string;
  kpis: Kpi[];
  resumenes: Tabla[];
  detalle: Tabla;
  /** Columna "Estado": los totales no suman las filas anuladas. */
  colEstado: number;
  /** Hay filas anuladas en el detalle (se avisa junto a los totales). */
  hayAnulados: boolean;
  totales: (number | null)[];
  /** Periodo con el que se compararon los indicadores. */
  periodoAnterior: { desde: string; hasta: string } | null;
  /** Subtotales del detalle por sede o por día. */
  agrupar: Agrupacion | null;
  generado: Date;
};

// ---------------------------------------------------------------- utilidades

/** Parser CSV (RFC 4180) para la salida del backend. */
export function parsearCsv(texto: string): string[][] {
  const t = texto.replace(/^\uFEFF/, "");
  const filas: string[][] = [];
  let fila: string[] = [];
  let campo = "";
  let comillas = false;
  for (let i = 0; i < t.length; i++) {
    const ch = t[i];
    if (comillas) {
      if (ch === '"') {
        if (t[i + 1] === '"') {
          campo += '"';
          i++;
        } else comillas = false;
      } else campo += ch;
    } else if (ch === '"') comillas = true;
    else if (ch === ",") {
      fila.push(campo);
      campo = "";
    } else if (ch === "\n" || ch === "\r") {
      if (ch === "\r" && t[i + 1] === "\n") i++;
      fila.push(campo);
      filas.push(fila);
      fila = [];
      campo = "";
    } else campo += ch;
  }
  if (campo !== "" || fila.length) {
    fila.push(campo);
    filas.push(fila);
  }
  return filas.filter((f) => f.some((c) => c !== ""));
}

/** El backend antepone ' a los textos que Excel podría tomar como fórmula; aquí no hace falta. */
function limpiar(v: string) {
  return /^'[=+\-@\t\r\n]/.test(v) ? v.slice(1) : v;
}

const RE_ISO = /^(\d{4})-(\d{2})-(\d{2})(?:[ T](\d{2}):(\d{2})(?::(\d{2}))?)?/;
const RE_DMY = /^(\d{2})\/(\d{2})\/(\d{4})(?: (\d{2}):(\d{2})(?::(\d{2}))?)?$/;

function partesFecha(v: string): number[] | null {
  let m = RE_ISO.exec(v);
  if (m) return [+m[1], +m[2], +m[3], +(m[4] ?? 0), +(m[5] ?? 0), +(m[6] ?? 0)];
  m = RE_DMY.exec(v);
  if (m) return [+m[3], +m[2], +m[1], +(m[4] ?? 0), +(m[5] ?? 0), +(m[6] ?? 0)];
  return null;
}

/** Convierte el texto del CSV al tipo de la columna (número o fecha de Excel). */
function convertir(v: string, formato: Formato | undefined): Celda {
  const s = limpiar(v.trim());
  if (s === "") return null;
  if (formato === "fecha" || formato === "fechahora") {
    const p = partesFecha(s);
    return p ? serialExcel(p[0], p[1], p[2], p[3], p[4], p[5]) : s;
  }
  if (formato && formato !== "texto" && /^-?\d+(\.\d+)?$/.test(s)) return Number(s);
  return s;
}

const num = (v: unknown) => (v === null || v === undefined || v === "" ? NaN : Number(v));

const pad = (n: number) => String(n).padStart(2, "0");

/** dd/mm/aaaa desde aaaa-mm-dd. */
export function fechaCorta(iso: string) {
  const p = partesFecha(iso);
  return p ? `${pad(p[2])}/${pad(p[1])}/${p[0]}` : iso;
}

function desdeSerial(n: number, conHora: boolean) {
  const d = new Date(Math.round(n * 86400000) + Date.UTC(1899, 11, 30));
  const f = `${pad(d.getUTCDate())}/${pad(d.getUTCMonth() + 1)}/${d.getUTCFullYear()}`;
  return conHora ? `${f} ${pad(d.getUTCHours())}:${pad(d.getUTCMinutes())}` : f;
}

/** Texto de una celda tal como se ve en el PDF. */
export function textoCelda(v: Celda, formato: Formato = "texto"): string {
  if (v === null || v === undefined || v === "") return "";
  if (typeof v === "object") return textoCelda(v.valor, v.formato ?? formato);
  if (typeof v === "string") return v;
  switch (formato) {
    case "soles":
      return `S/ ${v.toLocaleString("es-PE", { minimumFractionDigits: 2, maximumFractionDigits: 2 })}`;
    case "entero":
      return v.toLocaleString("es-PE", { maximumFractionDigits: 0 });
    case "cantidad":
      return v.toLocaleString("es-PE", { maximumFractionDigits: 3 });
    case "porcentaje":
      return `${(v * 100).toLocaleString("es-PE", { minimumFractionDigits: 1, maximumFractionDigits: 1 })}%`;
    case "fecha":
      return desdeSerial(v, false);
    case "fechahora":
      return desdeSerial(v, true);
    default:
      return String(v);
  }
}

function slug(s: string) {
  return s
    .normalize("NFD")
    .replace(/[\u0300-\u036f]/g, "")
    .replace(/[^A-Za-z0-9]+/g, "-")
    .replace(/^-|-$/g, "")
    .slice(0, 40);
}

export function nombreArchivo(d: DatosExport, ext: string) {
  const partes = [slug(d.titulo), slug(d.alcance)];
  if (d.desde || d.hasta) partes.push(d.desde === d.hasta ? `${d.desde}` : `${d.desde ?? "inicio"}_a_${d.hasta ?? "hoy"}`);
  else partes.push(d.generado.toLocaleDateString("en-CA", { timeZone: "America/Lima" }));
  return `${partes.filter(Boolean).join("_")}.${ext}`;
}

export function textoPeriodo(d: Pick<DatosExport, "desde" | "hasta">) {
  if (!d.desde && !d.hasta) return "Situación actual";
  if (d.desde && d.desde === d.hasta) return fechaCorta(d.desde);
  return `${d.desde ? fechaCorta(d.desde) : "inicio"} al ${d.hasta ? fechaCorta(d.hasta) : "hoy"}`;
}

function textoGenerado(d: DatosExport) {
  const f = d.generado.toLocaleString("es-PE", {
    timeZone: "America/Lima",
    day: "2-digit",
    month: "2-digit",
    year: "numeric",
    hour: "2-digit",
    minute: "2-digit",
  });
  return `Generado el ${f}${d.usuario ? ` por ${d.usuario}` : ""}`;
}

const esAnulado = (v: Celda) => typeof v === "string" && /^ANULAD/i.test(v);

// ---------------------------------------------------------------- armado

type Fuente = Record<string, unknown>;

function resumenesDe(tipo: string, data: Fuente): Tabla[] {
  const lista = (k: string) => (Array.isArray(data[k]) ? (data[k] as Fuente[]) : []);
  switch (tipo) {
    case "resumen-financiero":
      return [
        {
          titulo: "Ventas por método de pago",
          columnas: [T("Método", 22), T("Tipo", 14), E("Operaciones"), S("Total")],
          filas: lista("por_metodo").map((x) => [String(x.metodo ?? ""), String(x.tipo ?? ""), num(x.operaciones), num(x.total)]),
        },
        {
          titulo: "Rendimiento por cajero",
          columnas: [T("Cajero", 26), T("Rol", 14), E("N° ventas"), S("Recaudado"), S("Ticket prom.", false), S("Efectivo"), S("Tarjeta"), S("Yape / Plin")],
          filas: lista("por_cajero").map((x) => [
            String(x.nombre ?? ""),
            String(x.rol ?? ""),
            num(x.cantidad_ventas),
            num(x.total_recaudado),
            num(x.ticket_promedio),
            num(x.efectivo),
            num(x.tarjeta),
            num(x.yape_plin),
          ]),
        },
      ];
    case "movimientos-caja":
      return [
        {
          titulo: "Resumen por concepto",
          columnas: [T("Concepto", 26), T("Tipo", 12), E("Operaciones"), S("Total", false)],
          filas: lista("por_concepto").map((x) => [String(x.concepto ?? ""), String(x.tipo ?? ""), num(x.operaciones), num(x.total)]),
        },
      ];
    case "bitacora-movimientos":
      return [
        {
          titulo: "Resumen por módulo",
          columnas: [T("Módulo", 20), E("Registros"), S("Monto", false)],
          filas: lista("resumen_categorias").map((x) => [String(x.categoria ?? ""), num(x.cantidad), num(x.monto_total)]),
        },
      ];
    default:
      return [];
  }
}

function sumar(columnas: ColDef[], filas: Celda[][], colEstado: number) {
  return columnas.map((c, ci) => {
    if (!c.sumar) return null;
    let t = 0;
    for (const f of filas) {
      if (colEstado >= 0 && esAnulado(f[colEstado])) continue;
      const v = f[ci];
      if (typeof v === "number" && Number.isFinite(v)) t += v;
    }
    return Math.round(t * 1000) / 1000;
  });
}

type Grupo = { clave: string; filas: Celda[][]; subtotales: (number | null)[] };

/** Reparte el detalle en grupos (sede o día) con sus subtotales; null sin agrupación. */
function gruposDe(d: DatosExport): Grupo[] | null {
  if (!d.agrupar || !d.detalle.filas.length) return null;
  const cols = d.detalle.columnas;
  const ci = d.agrupar === "sucursal" ? cols.findIndex((c) => c.titulo === "Sucursal") : cols.findIndex((c) => c.formato === "fecha" || c.formato === "fechahora");
  if (ci < 0) return null;
  const mapa = new Map<string, { orden: number | string; filas: Celda[][] }>();
  for (const f of d.detalle.filas) {
    const v = f[ci];
    let clave: string;
    let orden: number | string;
    if (d.agrupar === "dia" && typeof v === "number") {
      orden = Math.floor(v);
      clave = textoCelda(orden, "fecha");
    } else {
      clave = textoCelda(v) || "(sin dato)";
      orden = clave;
    }
    const g = mapa.get(clave) ?? { orden, filas: [] };
    g.filas.push(f);
    mapa.set(clave, g);
  }
  return [...mapa.entries()]
    .sort((a, b) => (a[1].orden < b[1].orden ? -1 : a[1].orden > b[1].orden ? 1 : 0))
    .map(([clave, g]) => ({ clave, filas: g.filas, subtotales: sumar(cols, g.filas, d.colEstado) }));
}

const NOMBRE_GRUPO: Record<Agrupacion, string> = { sucursal: "Sede", dia: "Día" };

/** Reportes de stock que se resumen como matriz producto × sucursal. */
const PIVOTE_STOCK: Record<string, string> = { "inventario-valorizado": "Cantidad", "bajo-stock": "Actual" };

/**
 * Matriz de stock: una fila por producto y una columna de cantidad por
 * sucursal (p. ej. Creatina | Sucursal 1 | Sucursal 2 | Total), armada desde
 * el detalle del CSV para que el PDF y el Excel se lean de un vistazo.
 */
function pivoteStock(tipo: string, columnas: ColDef[], filas: Celda[][]): Tabla[] {
  const colCantidad = PIVOTE_STOCK[tipo];
  if (!colCantidad) return [];
  const iSuc = columnas.findIndex((c) => c.titulo === "Sucursal");
  const iSku = columnas.findIndex((c) => c.titulo === "SKU");
  const iProd = columnas.findIndex((c) => c.titulo === "Producto");
  const iCant = columnas.findIndex((c) => c.titulo === colCantidad);
  if (iSuc < 0 || iProd < 0 || iCant < 0) return [];

  const sedes: string[] = [];
  const productos = new Map<string, { producto: string; sku: string; porSede: Map<string, number> }>();
  for (const f of filas) {
    const sede = textoCelda(f[iSuc]) || "(sin sucursal)";
    if (!sedes.includes(sede)) sedes.push(sede);
    const sku = iSku >= 0 ? textoCelda(f[iSku]) : "";
    const producto = textoCelda(f[iProd]);
    const clave = sku || producto;
    const p = productos.get(clave) ?? { producto, sku, porSede: new Map<string, number>() };
    const cant = typeof f[iCant] === "number" ? (f[iCant] as number) : 0;
    p.porSede.set(sede, (p.porSede.get(sede) ?? 0) + cant);
    productos.set(clave, p);
  }
  sedes.sort((a, b) => a.localeCompare(b));
  const filasPivote: Celda[][] = [...productos.values()]
    .sort((a, b) => a.producto.localeCompare(b.producto))
    .map((p) => {
      const cantidades = sedes.map((s) => p.porSede.get(s) ?? 0);
      return [p.producto, p.sku, ...cantidades, Math.round(cantidades.reduce((t, n) => t + n, 0) * 1000) / 1000];
    });
  return [{
    titulo: "Stock por producto y sucursal",
    columnas: [T("Producto", 34, true), T("SKU", 14), ...sedes.map((s) => C(s)), C("Total")],
    filas: filasPivote,
  }];
}

export function prepararExport(o: {
  tipo: string;
  titulo: string;
  csv: string;
  data: unknown;
  empresa: string;
  logoUrl?: string | null;
  alcance: string;
  desde: string | null;
  hasta: string | null;
  filtros: { etiqueta: string; valor: string }[];
  usuario: string;
  /** Respuesta JSON del periodo anterior, para comparar indicadores. */
  dataAnterior?: unknown;
  periodoAnterior?: { desde: string; hasta: string } | null;
  agrupar?: Agrupacion | null;
}): DatosExport {
  const matriz = parsearCsv(o.csv);
  const cabeceras = matriz[0] ?? [];
  const config = COLUMNAS[o.tipo];
  // Si el backend cambió las columnas, se exporta igual con sus cabeceras y como texto/número
  const columnas: ColDef[] =
    config && config.length === cabeceras.length ? config : cabeceras.map((h) => ({ titulo: h, ancho: Math.max(10, h.length + 4) }));
  const filas: Celda[][] = matriz.slice(1).map((f) => columnas.map((c, i) => convertir(f[i] ?? "", c.formato)));
  const colEstado = columnas.findIndex((c) => c.titulo === "Estado");

  const data = (o.data ?? {}) as Fuente;
  const comparar = o.dataAnterior !== undefined && !!o.periodoAnterior;
  const kpis: Kpi[] = comparar ? compararKpis(kpisDe(data), o.dataAnterior) : kpisDe(data);
  if (!kpis.some((k) => k.formato === "entero" && /N°|Registros/.test(k.etiqueta))) {
    kpis.push({ etiqueta: "Registros", valor: filas.length, formato: "entero" });
  }

  return {
    tipo: o.tipo,
    titulo: o.titulo,
    empresa: o.empresa,
    logoUrl: o.logoUrl,
    alcance: o.alcance,
    desde: o.desde,
    hasta: o.hasta,
    filtros: o.filtros,
    usuario: o.usuario,
    kpis,
    resumenes: [...pivoteStock(o.tipo, columnas, filas), ...resumenesDe(o.tipo, data)].filter((t) => t.filas.length > 0),
    detalle: { titulo: "Detalle", columnas, filas },
    colEstado,
    hayAnulados: colEstado >= 0 && filas.some((f) => esAnulado(f[colEstado])),
    // Sin filas no hay nada que totalizar
    totales: filas.length ? sumar(columnas, filas, colEstado) : columnas.map(() => null),
    periodoAnterior: comparar ? (o.periodoAnterior ?? null) : null,
    agrupar: o.agrupar && opcionesAgrupar(o.tipo).includes(o.agrupar) && config === columnas ? o.agrupar : null,
    generado: new Date(),
  };
}

// ---------------------------------------------------------------- Excel

function filaTotales(columnas: ColDef[], totales: (number | null)[]): Celda[] {
  return columnas.map((_, i) => (i === 0 ? "TOTAL" : totales[i]));
}

export function exportarExcel(d: DatosExport) {
  const periodo = textoPeriodo(d);
  const meta = [
    `${d.empresa} · ${d.alcance} · Periodo: ${periodo}`,
    `Filtros: ${d.filtros.length ? d.filtros.map((f) => `${f.etiqueta}: ${f.valor}`).join(" · ") : "ninguno"}`,
    ...(d.periodoAnterior ? [`Comparado con el periodo anterior: ${textoPeriodo(d.periodoAnterior)}`] : []),
    textoGenerado(d),
  ];
  const conComparacion = !!d.periodoAnterior;

  const hojaResumen: Hoja = {
    nombre: "Resumen",
    encabezado: [d.titulo, ...meta],
    columnas: [
      { titulo: "Indicador", ancho: 30 },
      { titulo: "Valor", ancho: 20 },
      ...(conComparacion ? [{ titulo: "Periodo anterior", ancho: 20 }, { titulo: "Variación", ancho: 14 }] : []),
    ],
    filas: [
      ...d.kpis.map((k): Celda[] => {
        const fila: Celda[] = [{ valor: k.etiqueta, negrita: true }, { valor: k.valor, formato: k.formato }];
        if (conComparacion && k.anterior !== undefined) {
          const rel = variacionRelativa(k);
          fila.push(
            k.anterior === null ? "-" : { valor: k.anterior, formato: k.formato },
            rel !== null ? { valor: Math.round(rel * 10000) / 10000, formato: "porcentaje" } : textoVariacion(k) || "-",
          );
        }
        return fila;
      }),
      [],
      [{ valor: "Registros en el detalle", negrita: true }, { valor: d.detalle.filas.length, formato: "entero" }],
      ...(d.hayAnulados
        ? [[{ valor: "Nota", negrita: true }, "Los totales del detalle no suman los registros anulados."] as Celda[]]
        : []),
    ],
  };

  const hojasResumen: Hoja[] = d.resumenes.map((t) => ({
    nombre: t.titulo,
    encabezado: [`${d.titulo} – ${t.titulo}`, meta[0]],
    columnas: t.columnas.map((c) => ({ titulo: c.titulo, ancho: c.ancho, formato: c.formato })),
    filas: t.filas,
    totales: t.columnas.some((c) => c.sumar) ? filaTotales(t.columnas, sumar(t.columnas, t.filas, -1)) : undefined,
  }));

  const ce = d.colEstado;
  const hojaDetalle: Hoja = {
    nombre: "Detalle",
    encabezado: [`${d.titulo} – Detalle`, ...meta],
    columnas: d.detalle.columnas.map((c) => ({ titulo: c.titulo, ancho: c.ancho, formato: c.formato })),
    filas: d.detalle.filas,
    totales: d.totales.some((t) => t !== null) ? filaTotales(d.detalle.columnas, d.totales) : undefined,
    formulaTotales:
      d.hayAnulados
        ? (_col, rango) => {
            // Mismas filas, en la columna Estado: los anulados no se suman
            const [ini, fin] = rango.match(/[0-9]+/g) ?? [];
            const L = columnaExcel(ce);
            return `SUMIFS(${rango},${L}${ini}:${L}${fin},"<>ANULAD*")`;
          }
        : undefined,
  };

  const grupos = gruposDe(d);
  const hojasGrupo: Hoja[] = [];
  if (grupos && d.agrupar) {
    const sumables = d.detalle.columnas.map((c, i) => ({ c, i })).filter(({ c }) => c.sumar);
    const filas: Celda[][] = grupos.map((g) => [g.clave, g.filas.length, ...sumables.map(({ i }) => g.subtotales[i])]);
    hojasGrupo.push({
      nombre: `Subtotales por ${NOMBRE_GRUPO[d.agrupar].toLowerCase()}`,
      encabezado: [`${d.titulo} – Subtotales por ${NOMBRE_GRUPO[d.agrupar].toLowerCase()}`, meta[0]],
      columnas: [
        { titulo: NOMBRE_GRUPO[d.agrupar], ancho: 22, formato: "texto" },
        { titulo: "Registros", ancho: 11, formato: "entero" },
        ...sumables.map(({ c }) => ({ titulo: c.titulo, ancho: c.ancho, formato: c.formato })),
      ],
      filas,
      totales: ["TOTAL", d.detalle.filas.length, ...sumables.map(({ i }) => d.totales[i])],
    });
  }

  const libro = crearXlsx([hojaResumen, ...hojasResumen, ...hojasGrupo, hojaDetalle]);
  descargarBlob(libro as BlobPart, nombreArchivo(d, "xlsx"), TIPO_XLSX);
}

// ---------------------------------------------------------------- PDF

const VERDE: [number, number, number] = [15, 123, 86];
const VERDE_OSCURO: [number, number, number] = [11, 59, 44];
const VERDE_CLARO: [number, number, number] = [230, 242, 236];
const GRIS: [number, number, number] = [95, 107, 102];
const TINTA: [number, number, number] = [30, 30, 30];

/** Carga una imagen y la pasa a PNG (jsPDF no lee webp en todos los navegadores). */
async function imagenPng(url: string): Promise<{ data: string; w: number; h: number } | null> {
  try {
    const img = new Image();
    img.crossOrigin = "anonymous";
    img.src = url;
    await img.decode();
    const canvas = document.createElement("canvas");
    canvas.width = img.naturalWidth;
    canvas.height = img.naturalHeight;
    canvas.getContext("2d")?.drawImage(img, 0, 0);
    return { data: canvas.toDataURL("image/png"), w: img.naturalWidth, h: img.naturalHeight };
  } catch {
    return null;
  }
}

export async function exportarPdf(d: DatosExport) {
  const { jsPDF } = await import("jspdf");
  const cols = d.detalle.columnas;
  const muchas = cols.length > 9;
  const fuente = cols.length > 12 ? 6.3 : muchas ? 7 : 7.8;

  // Orientación: horizontal si la tabla no cabe razonablemente en vertical
  const medidor = new jsPDF({ unit: "mm", format: "a4" });
  medidor.setFont("helvetica", "normal").setFontSize(fuente);
  const naturales = cols.map((c, ci) => {
    medidor.setFont("helvetica", "bold");
    let w = medidor.getTextWidth(c.titulo) + 3;
    medidor.setFont("helvetica", "normal");
    const limite = c.largo ? 75 : c.formato === "texto" || !c.formato ? 48 : 30;
    for (const f of d.detalle.filas.slice(0, 300)) {
      w = Math.max(w, medidor.getTextWidth(textoCelda(f[ci], c.formato)) + 3);
      if (w >= limite) break;
    }
    if (d.totales[ci] !== null && d.totales[ci] !== undefined) {
      medidor.setFont("helvetica", "bold");
      w = Math.max(w, medidor.getTextWidth(textoCelda(d.totales[ci], c.formato)) + 3);
    }
    return Math.min(Math.max(w, 11), limite);
  });
  const sumaNatural = naturales.reduce((a, b) => a + b, 0);
  const horizontal = sumaNatural > 190 || cols.length > 7;

  const doc = new jsPDF({ unit: "mm", format: "a4", orientation: horizontal ? "landscape" : "portrait" });
  const ancho = doc.internal.pageSize.getWidth();
  const alto = doc.internal.pageSize.getHeight();
  const m = 10;
  const util = ancho - 2 * m;
  const limiteY = alto - m - 7;
  const periodo = textoPeriodo(d);

  const recortar = (t: string, w: number) => {
    if (doc.getTextWidth(t) <= w) return t;
    let s = t;
    while (s.length > 1 && doc.getTextWidth(`${s}…`) > w) s = s.slice(0, -1);
    return `${s}…`;
  };

  // ---- cabecera de la primera página
  let y = m;
  const logo = (d.logoUrl ? await imagenPng(d.logoUrl) : null) ?? (await imagenPng("/marca/logo-cultura-fit.webp"));
  let xTitulo = m;
  if (logo) {
    const proporcion = logo.w / logo.h;
    const w = Math.min(36, proporcion * 14);
    doc.addImage(logo.data, "PNG", m, y, w, w / proporcion);
    xTitulo = m + w + 4;
  }
  doc.setFont("helvetica", "bold").setFontSize(16).setTextColor(...VERDE_OSCURO);
  doc.text(d.titulo, xTitulo, y + 6);
  doc.setFont("helvetica", "normal").setFontSize(9.5).setTextColor(...GRIS);
  doc.text(d.empresa, xTitulo, y + 11.5);
  doc.setFontSize(8.5);
  doc.text(textoGenerado(d), ancho - m, y + 6, { align: "right" });
  y += 18;

  // Franja de contexto: alcance, periodo y filtros
  const filtrosTxt = d.filtros.length ? d.filtros.map((f) => `${f.etiqueta}: ${f.valor}`).join("   ·   ") : "Sin filtros adicionales";
  doc.setFontSize(8.5);
  const comparadoTxt = d.periodoAnterior ? `   ·   Comparado con: ${textoPeriodo(d.periodoAnterior)}` : "";
  const lineasFiltro = doc.splitTextToSize(`Filtros: ${filtrosTxt}${comparadoTxt}`, util - 6) as string[];
  const altoContexto = 8 + lineasFiltro.length * 4;
  doc.setFillColor(...VERDE_CLARO);
  doc.roundedRect(m, y, util, altoContexto, 1.5, 1.5, "F");
  doc.setFont("helvetica", "bold").setTextColor(...VERDE_OSCURO);
  doc.text(`Alcance: ${d.alcance}`, m + 3, y + 5);
  doc.text(`Periodo: ${periodo}`, m + 3 + Math.min(util / 2, doc.getTextWidth(`Alcance: ${d.alcance}`) + 14), y + 5);
  doc.setFont("helvetica", "normal").setTextColor(...TINTA);
  lineasFiltro.forEach((l, i) => doc.text(l, m + 3, y + 9.5 + i * 4));
  y += altoContexto + 4;

  // ---- indicadores
  if (d.kpis.length) {
    const porFila = horizontal ? 6 : 4;
    const gap = 3;
    const wk = (util - gap * (porFila - 1)) / porFila;
    const conVar = d.kpis.some((k) => k.anterior !== undefined);
    const hk = conVar ? 18 : 14;
    d.kpis.forEach((k, i) => {
      const fila = Math.floor(i / porFila);
      const col = i % porFila;
      const x = m + col * (wk + gap);
      const yk = y + fila * (hk + gap);
      doc.setDrawColor(210, 222, 216).setLineWidth(0.25);
      doc.roundedRect(x, yk, wk, hk, 1.5, 1.5, "S");
      doc.setFillColor(...VERDE);
      doc.rect(x, yk + 2, 0.9, hk - 4, "F");
      doc.setFont("helvetica", "normal").setFontSize(7.5).setTextColor(...GRIS);
      doc.text(recortar(k.etiqueta.toUpperCase(), wk - 5), x + 3.5, yk + 5);
      doc.setFont("helvetica", "bold").setFontSize(11.5).setTextColor(...VERDE_OSCURO);
      doc.text(recortar(textoCelda(k.valor, k.formato), wk - 5), x + 3.5, yk + 11);
      if (conVar && k.anterior !== undefined) {
        const tv = textoVariacion(k);
        const tnd = tendencia(k);
        doc.setFont("helvetica", "bold").setFontSize(7.5);
        if (tnd === "mejor") doc.setTextColor(15, 123, 86);
        else if (tnd === "peor") doc.setTextColor(185, 28, 28);
        else doc.setTextColor(...GRIS);
        const xVar = x + 3.5;
        if (tv) doc.text(tv, xVar, yk + 15.5);
        doc.setFont("helvetica", "normal").setTextColor(...GRIS);
        const ant = k.anterior === null ? "sin dato" : textoCelda(k.anterior, k.formato);
        doc.text(recortar(`ant.: ${ant}`, wk - 6 - (tv ? doc.getTextWidth(tv) + 2 : 0)), xVar + (tv ? doc.getTextWidth(tv) + 2 : 0), yk + 15.5);
      }
    });
    y += Math.ceil(d.kpis.length / porFila) * (hk + gap) + 2;
  }

  // ---- tablas
  const cabeceraContinuacion = () => {
    doc.setFont("helvetica", "bold").setFontSize(9).setTextColor(...VERDE_OSCURO);
    doc.text(d.titulo, m, m + 4);
    doc.setFont("helvetica", "normal").setFontSize(8).setTextColor(...GRIS);
    doc.text(`${d.alcance} · ${periodo}`, ancho - m, m + 4, { align: "right" });
    return m + 8;
  };

  const dibujarTabla = (
    t: Tabla,
    totales: (number | null)[] | null,
    anchosNaturales?: number[],
    notaTotal?: string,
    grupos?: Grupo[] | null,
  ) => {
    const tf = t.columnas.length > 12 ? 6.3 : t.columnas.length > 9 ? 7 : 7.8;
    const lineaH = tf * 0.42;
    // Anchos: naturales escalados al ancho útil (las columnas de texto absorben la diferencia)
    let anchos =
      anchosNaturales ??
      t.columnas.map((c, ci) => {
        doc.setFont("helvetica", "bold").setFontSize(tf);
        let w = doc.getTextWidth(c.titulo) + 3;
        doc.setFont("helvetica", "normal");
        for (const f of t.filas) w = Math.max(w, doc.getTextWidth(textoCelda(f[ci], c.formato)) + 3);
        if (totales?.[ci] != null) w = Math.max(w, doc.getTextWidth(textoCelda(totales[ci], c.formato)) + 4);
        return Math.min(Math.max(w, 11), c.largo ? 75 : 50);
      });
    const suma = anchos.reduce((a, b) => a + b, 0);
    if (suma > util) {
      const fijos = anchos.reduce((a, w, i) => (t.columnas[i].formato && t.columnas[i].formato !== "texto" ? a + w : a), 0);
      const flex = suma - fijos;
      const factor = Math.max(0.3, (util - fijos) / Math.max(flex, 1));
      anchos = anchos.map((w, i) => (t.columnas[i].formato && t.columnas[i].formato !== "texto" ? w : w * factor));
      const total = anchos.reduce((a, b) => a + b, 0);
      if (total > util) anchos = anchos.map((w) => (w * util) / total);
    } else if (t.columnas.length > 4) {
      // Estirar a todo el ancho para que no quede una tabla angosta
      const extra = (util - suma) / t.columnas.length;
      anchos = anchos.map((w) => w + extra);
    }
    const anchoTabla = anchos.reduce((a, b) => a + b, 0);
    const derecha = (ci: number) => {
      const f = t.columnas[ci].formato;
      return f === "soles" || f === "entero" || f === "cantidad" || f === "porcentaje";
    };

    const cabecera = () => {
      doc.setFont("helvetica", "bold").setFontSize(tf);
      const lineas = t.columnas.map((c, ci) => (doc.splitTextToSize(c.titulo, anchos[ci] - 2) as string[]).slice(0, 2));
      const h = Math.max(...lineas.map((l) => l.length)) * lineaH + 3.2;
      doc.setFillColor(...VERDE);
      doc.rect(m, y, anchoTabla, h, "F");
      doc.setTextColor(255, 255, 255);
      let x = m;
      lineas.forEach((l, ci) => {
        l.forEach((txt, li) =>
          doc.text(txt, derecha(ci) ? x + anchos[ci] - 1.2 : x + 1.2, y + 2.6 + lineaH * (li + 0.75), { align: derecha(ci) ? "right" : "left" }),
        );
        x += anchos[ci];
      });
      y += h;
    };

    const nuevaPagina = () => {
      doc.addPage();
      y = cabeceraContinuacion();
      cabecera();
    };

    if (y + 20 > limiteY) {
      doc.addPage();
      y = cabeceraContinuacion();
    }
    // Título de la sección
    doc.setFont("helvetica", "bold").setFontSize(10).setTextColor(...VERDE_OSCURO);
    doc.text(t.titulo, m, y + 4);
    y += 6.5;
    cabecera();

    const colEstadoT = t.columnas.findIndex((c) => c.titulo === "Estado");

    // Fila de resumen (subtotal / total): etiqueta en la primera columna y montos alineados
    const filaResumen = (etiqueta: string, valores: (number | null)[], fuerte: boolean) => {
      const h = lineaH + 3.4;
      if (y + h > limiteY) nuevaPagina();
      doc.setFillColor(...(fuerte ? VERDE_CLARO : ([240, 246, 243] as [number, number, number])));
      doc.rect(m, y, anchoTabla, h, "F");
      doc.setDrawColor(...VERDE).setLineWidth(fuerte ? 0.4 : 0.2);
      doc.line(m, y, m + anchoTabla, y);
      doc.setFont("helvetica", "bold").setFontSize(tf).setTextColor(...VERDE_OSCURO);
      let x = m;
      t.columnas.forEach((c, ci) => {
        const v = ci === 0 ? etiqueta : valores[ci] != null ? textoCelda(valores[ci], c.formato) : "";
        if (v) doc.text(recortar(v, ci === 0 ? anchos[0] + anchos[1] - 2 : anchos[ci] - 2), derecha(ci) ? x + anchos[ci] - 1.2 : x + 1.2, y + 1.7 + lineaH * 0.8 + 0.2, { align: derecha(ci) ? "right" : "left" });
        x += anchos[ci];
      });
      y += h;
    };

    // Encabezado de grupo (sede o día)
    const filaGrupo = (texto: string) => {
      const h = lineaH + 3.6;
      if (y + h + lineaH + 3 > limiteY) nuevaPagina();
      doc.setFillColor(214, 234, 224);
      doc.rect(m, y, anchoTabla, h, "F");
      doc.setFont("helvetica", "bold").setFontSize(tf + 0.4).setTextColor(...VERDE_OSCURO);
      doc.text(recortar(texto, anchoTabla - 3), m + 1.2, y + 1.8 + lineaH * 0.8 + 0.2);
      y += h;
    };

    const dibujarFila = (f: Celda[], fi: number) => {
      doc.setFont("helvetica", "normal").setFontSize(tf);
      const lineas = t.columnas.map((c, ci) => {
        const txt = textoCelda(f[ci], c.formato);
        if (derecha(ci) || c.formato === "fecha" || c.formato === "fechahora") return [recortar(txt, anchos[ci] - 2)];
        const partes = doc.splitTextToSize(txt, anchos[ci] - 2) as string[];
        const max = c.largo ? 4 : 2;
        return partes.length > max ? [...partes.slice(0, max - 1), recortar(partes.slice(max - 1).join(" "), anchos[ci] - 2)] : partes;
      });
      const h = Math.max(1, ...lineas.map((l) => l.length)) * lineaH + 2.6;
      if (y + h > limiteY) nuevaPagina();
      doc.setFont("helvetica", "normal").setFontSize(tf);
      if (fi % 2 === 1) {
        doc.setFillColor(246, 248, 247);
        doc.rect(m, y, anchoTabla, h, "F");
      }
      const anulado = esAnulado(f[colEstadoT]);
      let x = m;
      lineas.forEach((l, ci) => {
        const v = f[ci];
        const negativo = typeof v === "number" && v < 0 && derecha(ci);
        if (anulado) doc.setTextColor(150, 150, 150);
        else if (negativo) doc.setTextColor(185, 28, 28);
        else doc.setTextColor(...TINTA);
        l.forEach((txt, li) =>
          doc.text(txt, derecha(ci) ? x + anchos[ci] - 1.2 : x + 1.2, y + 1.6 + lineaH * (li + 0.8), { align: derecha(ci) ? "right" : "left" }),
        );
        x += anchos[ci];
      });
      doc.setDrawColor(228, 233, 230).setLineWidth(0.15);
      doc.line(m, y + h, m + anchoTabla, y + h);
      y += h;
    };

    if (grupos?.length) {
      const nombre = d.agrupar ? NOMBRE_GRUPO[d.agrupar] : "Grupo";
      for (const g of grupos) {
        filaGrupo(`${nombre}: ${g.clave}  ·  ${g.filas.length.toLocaleString("es-PE")} registro(s)`);
        g.filas.forEach((f, fi) => dibujarFila(f, fi));
        if (totales?.some((v) => v !== null)) filaResumen(`Subtotal ${g.clave}`, g.subtotales, false);
        y += 1.5;
      }
    } else {
      t.filas.forEach((f, fi) => dibujarFila(f, fi));
    }

    if (!t.filas.length) {
      doc.setFont("helvetica", "italic").setFontSize(8).setTextColor(...GRIS);
      doc.text("Sin registros para los filtros seleccionados.", m + 1.2, y + 4.5);
      y += 7;
    }

    if (totales && totales.some((v) => v !== null) && t.filas.length) {
      filaResumen("TOTAL", totales, true);
      if (notaTotal) {
        doc.setFont("helvetica", "italic").setFontSize(7).setTextColor(...GRIS);
        doc.text(notaTotal, m, y + 3.5);
        y += 4;
      }
    }
    y += 6;
  };

  for (const r of d.resumenes) dibujarTabla(r, r.columnas.some((c) => c.sumar) ? sumar(r.columnas, r.filas, -1) : null);

  // Anchos naturales calculados con todas las filas medidas antes, escalados en dibujarTabla
  dibujarTabla(
    { ...d.detalle, titulo: `Detalle (${d.detalle.filas.length.toLocaleString("es-PE")} registros)` },
    d.totales,
    naturales,
    d.hayAnulados ? "Los totales no suman los registros anulados (mostrados en gris)." : undefined,
    gruposDe(d),
  );

  // ---- pie en todas las páginas
  const paginas = doc.getNumberOfPages();
  for (let p = 1; p <= paginas; p++) {
    doc.setPage(p);
    doc.setDrawColor(220, 226, 223).setLineWidth(0.2);
    doc.line(m, alto - 8.5, ancho - m, alto - 8.5);
    doc.setFont("helvetica", "normal").setFontSize(7.5).setTextColor(...GRIS);
    doc.text(`${d.empresa} · ${d.titulo} · ${d.alcance} · ${periodo}`, m, alto - 5);
    doc.text(`Página ${p} de ${paginas}`, ancho - m, alto - 5, { align: "right" });
  }
  doc.save(nombreArchivo(d, "pdf"));
}
