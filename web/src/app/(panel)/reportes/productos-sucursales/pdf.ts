import { jsPDF } from "jspdf";
import { hoyLima } from "@/lib/formato";

export type FilaPdf = {
  nombre: string;
  codigo: string;
  categoria: string;
  precio: number | null;
  porSucursal: number[];
  total: number | null; // null: disponibilidad calculada (combos y batidos)
  estado: string;
};

const VERDE: [number, number, number] = [15, 123, 86];
const GRIS: [number, number, number] = [110, 110, 110];

const num = (n: number) => n.toLocaleString("es-PE", { maximumFractionDigits: 3 });
const dinero = (n: number | null) => (n == null ? "-" : `S/ ${n.toLocaleString("es-PE", { minimumFractionDigits: 2, maximumFractionDigits: 2 })}`);

/** PDF horizontal con una columna de stock por sucursal; repite el encabezado en cada página. */
export async function generarPdfProductosSucursales(o: {
  empresa: string;
  subtitulo: string;
  sucursales: { id: string; nombre: string }[];
  filas: FilaPdf[];
  unidades: number;
}) {
  const doc = new jsPDF({ unit: "mm", format: "a4", orientation: "landscape" });
  const ancho = doc.internal.pageSize.getWidth();
  const alto = doc.internal.pageSize.getHeight();
  const m = 10;
  const util = ancho - 2 * m;
  const n = o.sucursales.length;
  const fuente = n > 6 ? 6.5 : 7.5;

  // Columnas: fijas + una por sucursal + producto con el espacio restante
  const fijas = { codigo: 24, categoria: 30, precio: 19, total: 16, estado: 17 };
  const sumaFijas = Object.values(fijas).reduce((a, b) => a + b, 0);
  const anchoSede = Math.max(12, Math.min(24, (util - sumaFijas - 55) / Math.max(n, 1)));
  const anchoProducto = util - sumaFijas - anchoSede * n;
  type Col = { titulo: string; w: number; derecha?: boolean };
  const cols: Col[] = [
    { titulo: "Producto", w: anchoProducto },
    { titulo: "Código", w: fijas.codigo },
    { titulo: "Categoría", w: fijas.categoria },
    { titulo: "Precio", w: fijas.precio, derecha: true },
    ...o.sucursales.map((s) => ({ titulo: s.nombre, w: anchoSede, derecha: true })),
    { titulo: "Total", w: fijas.total, derecha: true },
    { titulo: "Estado", w: fijas.estado },
  ];

  const recortar = (t: string, w: number) => {
    if (doc.getTextWidth(t) <= w - 2) return t;
    let s = t;
    while (s.length > 1 && doc.getTextWidth(`${s}...`) > w - 2) s = s.slice(0, -1);
    return `${s}...`;
  };

  const ahora = new Date().toLocaleTimeString("es-PE", { hour: "2-digit", minute: "2-digit", timeZone: "America/Lima" });
  let y = m;

  const cabeceraPagina = (primera: boolean) => {
    y = m;
    if (primera) {
      doc.setFont("helvetica", "bold").setFontSize(14).setTextColor(20, 20, 20);
      doc.text("Productos por sucursal", m, y + 5);
      doc.setFont("helvetica", "normal").setFontSize(9).setTextColor(...GRIS);
      doc.text(`${o.empresa} · ${hoyLima().split("-").reverse().join("/")} ${ahora}`, ancho - m, y + 5, { align: "right" });
      doc.text(recortar(o.subtitulo, util), m, y + 10.5);
      doc.text(`${o.filas.length} producto(s) · ${num(o.unidades)} unidades en stock`, m, y + 15);
      y += 19;
    }
    // Encabezado en hasta dos líneas para que se lean los nombres de sucursal
    const altoCab = 9;
    doc.setFillColor(...VERDE);
    doc.rect(m, y, util, altoCab, "F");
    doc.setFont("helvetica", "bold").setFontSize(fuente).setTextColor(255, 255, 255);
    let x = m;
    for (const c of cols) {
      const lineas = doc.splitTextToSize(c.titulo, c.w - 2) as string[];
      const partes = lineas.length > 2 ? [lineas[0], recortar(lineas.slice(1).join(" "), c.w)] : lineas;
      const y0 = partes.length === 1 ? y + 5.6 : y + 3.8;
      partes.forEach((t, i) => doc.text(t, c.derecha ? x + c.w - 1 : x + 1, y0 + i * 3.4, { align: c.derecha ? "right" : "left" }));
      x += c.w;
    }
    y += altoCab;
    doc.setFont("helvetica", "normal").setTextColor(30, 30, 30);
  };

  cabeceraPagina(true);
  const altoFila = 6;
  o.filas.forEach((f, i) => {
    if (y + altoFila > alto - m - 6) {
      doc.addPage();
      cabeceraPagina(false);
    }
    if (i % 2 === 1) {
      doc.setFillColor(244, 246, 245);
      doc.rect(m, y, util, altoFila, "F");
    }
    const valores = [
      f.nombre,
      f.codigo || "-",
      f.categoria || "-",
      dinero(f.precio),
      ...f.porSucursal.map((v) => num(v)),
      f.total == null ? "calc." : num(f.total),
      f.estado,
    ];
    let x = m;
    doc.setFontSize(fuente);
    valores.forEach((v, ci) => {
      const c = cols[ci];
      const esSede = ci >= 4 && ci < 4 + n;
      if (esSede && Number(f.porSucursal[ci - 4]) <= 0) doc.setTextColor(185, 28, 28);
      else doc.setTextColor(30, 30, 30);
      doc.text(recortar(v, c.w), c.derecha ? x + c.w - 1 : x + 1, y + 4.1, { align: c.derecha ? "right" : "left" });
      x += c.w;
    });
    y += altoFila;
  });

  // Fila de totales: unidades por sucursal (sin combos calculados)
  if (y + altoFila + 1 > alto - m - 6) {
    doc.addPage();
    cabeceraPagina(false);
  }
  doc.setFillColor(222, 236, 229);
  doc.rect(m, y, util, altoFila + 1, "F");
  doc.setFont("helvetica", "bold").setFontSize(fuente).setTextColor(20, 20, 20);
  const sumas = o.sucursales.map((_, k) => o.filas.reduce((t, f) => t + (f.total == null ? 0 : f.porSucursal[k]), 0));
  let xt = m;
  cols.forEach((c, ci) => {
    const esSede = ci >= 4 && ci < 4 + n;
    const t = ci === 0 ? "Total unidades" : esSede ? num(sumas[ci - 4]) : ci === 4 + n ? num(sumas.reduce((a, b) => a + b, 0)) : "";
    if (t) doc.text(t, c.derecha ? xt + c.w - 1 : xt + 1, y + 4.6, { align: c.derecha ? "right" : "left" });
    xt += c.w;
  });
  doc.setFont("helvetica", "normal");

  const paginas = doc.getNumberOfPages();
  for (let p = 1; p <= paginas; p++) {
    doc.setPage(p);
    doc.setFont("helvetica", "normal").setFontSize(8).setTextColor(...GRIS);
    doc.text(`Página ${p} de ${paginas}`, ancho - m, alto - 5, { align: "right" });
    doc.text("Cultura Fit · Reporte de productos por sucursal", m, alto - 5);
  }
  doc.save(`productos-por-sucursal-${hoyLima()}.pdf`);
}
