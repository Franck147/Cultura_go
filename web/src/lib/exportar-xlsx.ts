import { strToU8, zipSync } from "fflate";

/**
 * Generador mínimo de libros Excel (.xlsx) sin dependencias pesadas: cada hoja
 * lleva el encabezado fijo, autofiltro en todas las columnas (para filtrar y
 * ordenar en Excel), anchos de columna y números como números. Opcionalmente
 * lleva un bloque de título/metadatos sobre la tabla y una fila de totales.
 */

/** fecha y fechahora van como número de serie de Excel (ver serialExcel). */
export type Formato = "texto" | "entero" | "cantidad" | "soles" | "porcentaje" | "fecha" | "fechahora";

/** Celda con formato propio (útil en hojas de resumen con valores mixtos). Los porcentajes van como fracción (0.25 = 25%). */
export type CeldaFormateada = { valor: number | string; formato?: Formato; negrita?: boolean };

export type Celda = string | number | null | undefined | CeldaFormateada;

export type Columna = {
  titulo: string;
  ancho?: number; // en caracteres
  formato?: Formato;
};

export type Hoja = {
  nombre: string;
  columnas: Columna[];
  filas: Celda[][];
  /** Líneas sobre la tabla: la primera es el título; el resto, metadatos (periodo, filtros…). */
  encabezado?: string[];
  /** Fila final de totales: texto en las columnas de texto y el valor ya calculado en las numéricas. */
  totales?: Celda[];
  /** Fórmula de cada total numérico sobre su rango (por defecto SUM); el valor calculado queda como caché. */
  formulaTotales?: (col: number, rango: string) => string | null;
};

// Índices de cellXfs de ESTILOS
const ESTILO: Record<Formato, number> = { texto: 0, entero: 2, cantidad: 3, soles: 4, porcentaje: 5, fecha: 14, fechahora: 15 };
const ESTILO_TOTAL: Record<Formato, number> = { texto: 8, entero: 9, cantidad: 10, soles: 11, porcentaje: 12, fecha: 8, fechahora: 8 };
const ESTILO_CABECERA = 1;
const ESTILO_TITULO = 6;
const ESTILO_META = 7;
const ESTILO_NEGRITA = 13;

function escapar(s: string) {
  return s
    .replace(/[\u0000-\u0008\u000B\u000C\u000E-\u001F]/g, "")
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;");
}

/** Número de serie de Excel para una fecha/hora local (sin zona): días desde 1899-12-30. */
export function serialExcel(y: number, m: number, d: number, h = 0, mi = 0, s = 0) {
  return (Date.UTC(y, m - 1, d, h, mi, s) - Date.UTC(1899, 11, 30)) / 86400000;
}

/** Letra de columna de Excel (0 → A, 26 → AA). */
export function columnaExcel(i: number) {
  let s = "";
  for (let n = i + 1; n > 0; n = Math.floor((n - 1) / 26)) s = String.fromCharCode(65 + ((n - 1) % 26)) + s;
  return s;
}

function nombreHoja(nombre: string) {
  return nombre.replace(/[\\/?*[\]:]/g, " ").slice(0, 31) || "Hoja";
}

function celdaTexto(ref: string, texto: string, estilo = 0) {
  return `<c r="${ref}" t="inlineStr"${estilo ? ` s="${estilo}"` : ""}><is><t xml:space="preserve">${escapar(texto)}</t></is></c>`;
}

function celdaXml(ref: string, v: Celda, formatoColumna: Formato, total: boolean, formula?: string | null) {
  if (v === null || v === undefined || v === "") return "";
  let valor: number | string;
  let formato = formatoColumna;
  let negrita = false;
  if (typeof v === "object") {
    valor = v.valor;
    formato = v.formato ?? formatoColumna;
    negrita = !!v.negrita;
  } else {
    valor = v;
  }
  if (typeof valor === "number" && Number.isFinite(valor) && formato !== "texto") {
    const s = total ? ESTILO_TOTAL[formato] : ESTILO[formato];
    const f = formula ? `<f>${escapar(formula)}</f>` : "";
    return `<c r="${ref}" s="${s}">${f}<v>${valor}</v></c>`;
  }
  return celdaTexto(ref, String(valor), total ? ESTILO_TOTAL.texto : negrita ? ESTILO_NEGRITA : 0);
}

/** Fila (1-based) donde va la cabecera de columnas. */
function filaCabecera(h: Hoja) {
  return h.encabezado?.length ? h.encabezado.length + 2 : 1;
}

function xmlHoja(h: Hoja) {
  const ultima = columnaExcel(Math.max(h.columnas.length - 1, 0));
  const fc = filaCabecera(h);
  const ultimaFilaDatos = fc + h.filas.length;
  const cols = h.columnas
    .map((c, i) => `<col min="${i + 1}" max="${i + 1}" width="${c.ancho ?? Math.max(10, c.titulo.length + 4)}" customWidth="1"/>`)
    .join("");

  const filasEncabezado = (h.encabezado ?? [])
    .map((t, i) => `<row r="${i + 1}"${i === 0 ? ` ht="22" customHeight="1"` : ""}>${celdaTexto(`A${i + 1}`, t, i === 0 ? ESTILO_TITULO : ESTILO_META)}</row>`)
    .join("");

  const cabecera = `<row r="${fc}" ht="20" customHeight="1">${h.columnas
    .map((c, i) => celdaTexto(`${columnaExcel(i)}${fc}`, c.titulo, ESTILO_CABECERA))
    .join("")}</row>`;

  const filas = h.filas
    .map((f, fi) => {
      const r = fc + fi + 1;
      const celdas = f.map((v, ci) => celdaXml(`${columnaExcel(ci)}${r}`, v, h.columnas[ci]?.formato ?? "texto", false)).join("");
      return `<row r="${r}">${celdas}</row>`;
    })
    .join("");

  let total = "";
  if (h.totales) {
    const r = ultimaFilaDatos + 1;
    const celdas = h.columnas
      .map((c, ci) => {
        const ref = `${columnaExcel(ci)}${r}`;
        const v = h.totales?.[ci];
        if (v === null || v === undefined || v === "") return `<c r="${ref}" s="${ESTILO_TOTAL.texto}"/>`;
        const rango = `${columnaExcel(ci)}${fc + 1}:${columnaExcel(ci)}${ultimaFilaDatos}`;
        const formula = typeof v === "number" && h.filas.length > 0 ? (h.formulaTotales ? h.formulaTotales(ci, rango) : `SUM(${rango})`) : null;
        return celdaXml(ref, v, c.formato ?? "texto", true, formula);
      })
      .join("");
    total = `<row r="${r}" ht="18" customHeight="1">${celdas}</row>`;
  }

  return (
    `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>` +
    `<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">` +
    `<sheetPr><pageSetUpPr fitToPage="1"/></sheetPr>` +
    `<sheetViews><sheetView workbookViewId="0" showGridLines="0"><pane ySplit="${fc}" topLeftCell="A${fc + 1}" activePane="bottomLeft" state="frozen"/></sheetView></sheetViews>` +
    `<sheetFormatPr defaultRowHeight="15"/>` +
    `<cols>${cols}</cols>` +
    `<sheetData>${filasEncabezado}${cabecera}${filas}${total}</sheetData>` +
    `<autoFilter ref="A${fc}:${ultima}${ultimaFilaDatos}"/>` +
    `<pageMargins left="0.4" right="0.4" top="0.5" bottom="0.5" header="0.3" footer="0.3"/>` +
    `<pageSetup paperSize="9" orientation="${h.columnas.length > 7 ? "landscape" : "portrait"}" fitToWidth="1" fitToHeight="0"/>` +
    `</worksheet>`
  );
}

const BORDE_FINO = `<left style="thin"><color rgb="FFD9E2DD"/></left><right style="thin"><color rgb="FFD9E2DD"/></right><top style="thin"><color rgb="FFD9E2DD"/></top><bottom style="thin"><color rgb="FFD9E2DD"/></bottom><diagonal/>`;

const ESTILOS =
  `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>` +
  `<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">` +
  `<numFmts count="5"><numFmt numFmtId="164" formatCode="#,##0.###"/><numFmt numFmtId="165" formatCode="&quot;S/&quot; #,##0.00"/><numFmt numFmtId="166" formatCode="0.0%"/>` +
  `<numFmt numFmtId="167" formatCode="dd/mm/yyyy"/><numFmt numFmtId="168" formatCode="dd/mm/yyyy hh:mm"/></numFmts>` +
  `<fonts count="5">` +
  `<font><sz val="11"/><name val="Calibri"/></font>` +
  `<font><b/><sz val="11"/><color rgb="FFFFFFFF"/><name val="Calibri"/></font>` +
  `<font><b/><sz val="15"/><color rgb="FF0B3B2C"/><name val="Calibri"/></font>` +
  `<font><sz val="10"/><color rgb="FF5F6B66"/><name val="Calibri"/></font>` +
  `<font><b/><sz val="11"/><color rgb="FF0B3B2C"/><name val="Calibri"/></font>` +
  `</fonts>` +
  `<fills count="4"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill>` +
  `<fill><patternFill patternType="solid"><fgColor rgb="FF0F7B56"/><bgColor indexed="64"/></patternFill></fill>` +
  `<fill><patternFill patternType="solid"><fgColor rgb="FFE6F2EC"/><bgColor indexed="64"/></patternFill></fill></fills>` +
  `<borders count="3"><border><left/><right/><top/><bottom/><diagonal/></border>` +
  `<border>${BORDE_FINO}</border>` +
  `<border><left/><right/><top style="medium"><color rgb="FF0F7B56"/></top><bottom style="medium"><color rgb="FF0F7B56"/></bottom><diagonal/></border></borders>` +
  `<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>` +
  `<cellXfs count="16">` +
  // 0 normal
  `<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>` +
  // 1 cabecera de tabla
  `<xf numFmtId="0" fontId="1" fillId="2" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment vertical="center" wrapText="1"/></xf>` +
  // 2-5 datos: entero, cantidad, soles, porcentaje
  `<xf numFmtId="3" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>` +
  `<xf numFmtId="164" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>` +
  `<xf numFmtId="165" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>` +
  `<xf numFmtId="166" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>` +
  // 6 título, 7 metadatos
  `<xf numFmtId="0" fontId="2" fillId="0" borderId="0" xfId="0" applyFont="1"/>` +
  `<xf numFmtId="0" fontId="3" fillId="0" borderId="0" xfId="0" applyFont="1"/>` +
  // 8-12 totales: texto, entero, cantidad, soles, porcentaje
  `<xf numFmtId="0" fontId="4" fillId="3" borderId="2" xfId="0" applyFont="1" applyFill="1" applyBorder="1"/>` +
  `<xf numFmtId="3" fontId="4" fillId="3" borderId="2" xfId="0" applyNumberFormat="1" applyFont="1" applyFill="1" applyBorder="1"/>` +
  `<xf numFmtId="164" fontId="4" fillId="3" borderId="2" xfId="0" applyNumberFormat="1" applyFont="1" applyFill="1" applyBorder="1"/>` +
  `<xf numFmtId="165" fontId="4" fillId="3" borderId="2" xfId="0" applyNumberFormat="1" applyFont="1" applyFill="1" applyBorder="1"/>` +
  `<xf numFmtId="166" fontId="4" fillId="3" borderId="2" xfId="0" applyNumberFormat="1" applyFont="1" applyFill="1" applyBorder="1"/>` +
  // 13 etiqueta en negrita
  `<xf numFmtId="0" fontId="4" fillId="0" borderId="0" xfId="0" applyFont="1"/>` +
  // 14 fecha, 15 fecha y hora
  `<xf numFmtId="167" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1" applyAlignment="1"><alignment horizontal="left"/></xf>` +
  `<xf numFmtId="168" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1" applyAlignment="1"><alignment horizontal="left"/></xf>` +
  `</cellXfs>` +
  `<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>` +
  `</styleSheet>`;

/** Arma el archivo .xlsx con una o más hojas. */
export function crearXlsx(hojas: Hoja[]): Uint8Array {
  const nombres = hojas.map((h) => nombreHoja(h.nombre));
  const archivos: Record<string, Uint8Array> = {
    "[Content_Types].xml": strToU8(
      `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>` +
        `<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">` +
        `<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>` +
        `<Default Extension="xml" ContentType="application/xml"/>` +
        `<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>` +
        `<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>` +
        hojas
          .map((_, i) => `<Override PartName="/xl/worksheets/sheet${i + 1}.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>`)
          .join("") +
        `</Types>`,
    ),
    "_rels/.rels": strToU8(
      `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>` +
        `<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">` +
        `<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>` +
        `</Relationships>`,
    ),
    "xl/workbook.xml": strToU8(
      `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>` +
        `<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">` +
        `<sheets>${nombres.map((n, i) => `<sheet name="${escapar(n)}" sheetId="${i + 1}" r:id="rId${i + 1}"/>`).join("")}</sheets>` +
        `<definedNames>${hojas
          .map((h, i) => {
            const ultima = columnaExcel(Math.max(h.columnas.length - 1, 0));
            const fc = filaCabecera(h);
            const hoja = `'${escapar(nombres[i].replace(/'/g, "''"))}'`;
            const filtro = `<definedName name="_xlnm._FilterDatabase" localSheetId="${i}" hidden="1">${hoja}!$A$${fc}:$${ultima}$${fc + h.filas.length}</definedName>`;
            // Al imprimir desde Excel, la cabecera de columnas se repite en cada página
            const titulos = `<definedName name="_xlnm.Print_Titles" localSheetId="${i}">${hoja}!$${fc}:$${fc}</definedName>`;
            return filtro + titulos;
          })
          .join("")}</definedNames>` +
        `<calcPr calcId="191029" fullCalcOnLoad="1"/>` +
        `</workbook>`,
    ),
    "xl/_rels/workbook.xml.rels": strToU8(
      `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>` +
        `<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">` +
        hojas
          .map((_, i) => `<Relationship Id="rId${i + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet${i + 1}.xml"/>`)
          .join("") +
        `<Relationship Id="rId${hojas.length + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>` +
        `</Relationships>`,
    ),
    "xl/styles.xml": strToU8(ESTILOS),
  };
  hojas.forEach((h, i) => {
    archivos[`xl/worksheets/sheet${i + 1}.xml`] = strToU8(xmlHoja(h));
  });
  return zipSync(archivos, { level: 6 });
}

/** Descarga un archivo generado en el navegador. */
export function descargarBlob(datos: BlobPart, nombre: string, tipo: string) {
  const url = URL.createObjectURL(new Blob([datos], { type: tipo }));
  const a = document.createElement("a");
  a.href = url;
  a.download = nombre;
  document.body.appendChild(a);
  a.click();
  a.remove();
  setTimeout(() => URL.revokeObjectURL(url), 1000);
}

export const TIPO_XLSX = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet";
