import { jsPDF } from "jspdf";
import { api, ok } from "@/lib/api/cliente";
import type { components } from "@/lib/api/esquema";

type Turno = components["schemas"]["Turno"];
type Venta = components["schemas"]["Venta"];
type Movimiento = components["schemas"]["MovimientoCaja"];
type Cabecera = { "X-Sucursal-Id": string };

export type DatosCierre = {
  empresa: string;
  sucursal: string;
  turno: Turno;
  metodos: { metodo_pago_id: string; metodo: string; monto_inicial: string; cobros: string; ingresos: string; egresos: string; esperado: string }[];
  ventas: Venta[];
  movimientos: Movimiento[];
};

async function todas<T>(cargar: (cursor?: string) => Promise<{ data: T[]; next_cursor?: string | null }>) {
  const items: T[] = [];
  let cursor: string | undefined;
  for (let i = 0; i < 50; i++) {
    const p = await cargar(cursor);
    items.push(...p.data);
    cursor = p.next_cursor ?? undefined;
    if (!cursor) break;
  }
  return items;
}

/** Junta lo que pasó en una apertura de caja: arqueo, ventas, devoluciones y movimientos manuales. */
export async function cargarDatosCierre(turnoId: string, cabecera: Cabecera, empresa: string, sucursal: string): Promise<DatosCierre> {
  const [turno, resumen, lista, movimientos] = await Promise.all([
    ok(api.GET("/turnos/{id}", { params: { path: { id: turnoId }, header: cabecera } })),
    ok(api.GET("/turnos/{id}/resumen", { params: { path: { id: turnoId }, header: cabecera } })),
    todas((cursor) => ok(api.GET("/ventas", { params: { header: cabecera, query: { turno_id: turnoId, limit: 200, cursor } } }))),
    todas((cursor) => ok(api.GET("/movimientos-caja", { params: { header: cabecera, query: { turno_id: turnoId, limit: 200, cursor } } }))),
  ]);
  // El historial trae el resumen; el detalle (productos, pagos, devoluciones) se pide por ticket
  const ventas: Venta[] = [];
  for (let i = 0; i < lista.length; i += 8) {
    ventas.push(...(await Promise.all(lista.slice(i, i + 8).map((v) =>
      ok(api.GET("/ventas/{id}", { params: { path: { id: v.id }, header: cabecera } }))))));
  }
  return { empresa, sucursal, turno, metodos: resumen.metodos, ventas, movimientos };
}

const VERDE: [number, number, number] = [15, 123, 86];
const GRIS: [number, number, number] = [110, 110, 110];
const n2 = (v: string | number | null | undefined) => Number(v ?? 0);
const soles = (v: string | number | null | undefined) =>
  `S/ ${n2(v).toLocaleString("es-PE", { minimumFractionDigits: 2, maximumFractionDigits: 2 })}`;
const cant = (v: number) => v.toLocaleString("es-PE", { maximumFractionDigits: 3 });
const fh = (iso?: string | null) =>
  iso ? new Date(iso).toLocaleString("es-PE", { timeZone: "America/Lima", day: "2-digit", month: "2-digit", year: "numeric", hour: "2-digit", minute: "2-digit", hourCycle: "h23" }) : "-";
const hora = (iso?: string | null) =>
  iso ? new Date(iso).toLocaleTimeString("es-PE", { timeZone: "America/Lima", hour: "2-digit", minute: "2-digit", hourCycle: "h23" }) : "-";

type Col = { titulo: string; w: number; derecha?: boolean };

/** Genera el PDF A4 del cierre y lo descarga. */
export function descargarPdfCierre(d: DatosCierre) {
  const doc = new jsPDF({ unit: "mm", format: "a4" });
  const ancho = doc.internal.pageSize.getWidth();
  const alto = doc.internal.pageSize.getHeight();
  const m = 12;
  const util = ancho - 2 * m;
  let y = m;
  const t = d.turno;

  const recortar = (s: string, w: number) => {
    if (doc.getTextWidth(s) <= w - 2) return s;
    let r = s;
    while (r.length > 1 && doc.getTextWidth(`${r}...`) > w - 2) r = r.slice(0, -1);
    return `${r}...`;
  };
  const espacio = (h: number) => {
    if (y + h > alto - m - 6) {
      doc.addPage();
      y = m;
    }
  };
  const titulo = (s: string) => {
    espacio(14);
    y += 4;
    doc.setFont("helvetica", "bold").setFontSize(10).setTextColor(...VERDE);
    doc.text(s.toUpperCase(), m, y + 3);
    y += 6;
  };
  const tabla = (cols: Col[], filas: string[][], o: { total?: string[]; rojas?: Set<number> } = {}) => {
    const cab = () => {
      doc.setFillColor(...VERDE);
      doc.rect(m, y, util, 6.5, "F");
      doc.setFont("helvetica", "bold").setFontSize(7.5).setTextColor(255, 255, 255);
      let x = m;
      for (const c of cols) {
        doc.text(recortar(c.titulo, c.w), c.derecha ? x + c.w - 1 : x + 1, y + 4.4, { align: c.derecha ? "right" : "left" });
        x += c.w;
      }
      y += 6.5;
    };
    espacio(13);
    cab();
    const fila = (vals: string[], i: number, negrita = false) => {
      if (y + 5.5 > alto - m - 6) {
        doc.addPage();
        y = m;
        cab();
      }
      if (negrita) {
        doc.setFillColor(222, 236, 229);
        doc.rect(m, y, util, 6, "F");
      } else if (i % 2 === 1) {
        doc.setFillColor(244, 246, 245);
        doc.rect(m, y, util, 5.5, "F");
      }
      doc.setFont("helvetica", negrita ? "bold" : "normal").setFontSize(7.5);
      doc.setTextColor(...((o.rojas?.has(i) && !negrita ? [185, 28, 28] : [30, 30, 30]) as [number, number, number]));
      let x = m;
      vals.forEach((v, ci) => {
        const c = cols[ci];
        doc.text(recortar(v, c.w), c.derecha ? x + c.w - 1 : x + 1, y + 3.8, { align: c.derecha ? "right" : "left" });
        x += c.w;
      });
      y += negrita ? 6 : 5.5;
    };
    if (filas.length === 0) {
      doc.setFont("helvetica", "italic").setFontSize(8).setTextColor(...GRIS);
      doc.text("Sin registros", m + 1, y + 4);
      y += 6;
      return;
    }
    filas.forEach((f, i) => fila(f, i));
    if (o.total) fila(o.total, -1, true);
  };

  // ---------------- Encabezado
  doc.setFont("helvetica", "bold").setFontSize(15).setTextColor(20, 20, 20);
  doc.text("Reporte de cierre de caja", m, y + 6);
  doc.setFont("helvetica", "normal").setFontSize(9).setTextColor(...GRIS);
  doc.text(d.empresa, ancho - m, y + 6, { align: "right" });
  y += 11;
  const meta: [string, string][] = [
    ["Sucursal", d.sucursal],
    ["Caja", t.caja.nombre],
    ["Cajero (apertura)", t.abierto_por.nombre],
    ["Cerrado por", t.cerrado_por?.nombre ?? "-"],
    ["Apertura", fh(t.abierto_en)],
    ["Cierre", fh(t.cerrado_en)],
  ];
  doc.setFontSize(9);
  meta.forEach(([k, v], i) => {
    const x = m + (i % 2) * (util / 2);
    const yy = y + Math.floor(i / 2) * 5;
    doc.setFont("helvetica", "normal").setTextColor(...GRIS);
    doc.text(`${k}:`, x, yy + 3);
    doc.setFont("helvetica", "bold").setTextColor(30, 30, 30);
    doc.text(recortar(v, util / 2 - 32), x + 30, yy + 3);
  });
  y += Math.ceil(meta.length / 2) * 5 + 2;

  // ---------------- Indicadores
  const validas = d.ventas.filter((v) => v.estado !== "ANULADA");
  const anuladas = d.ventas.filter((v) => v.estado === "ANULADA");
  const vendido = validas.reduce((s, v) => s + n2(v.total), 0);
  const devoluciones = d.ventas.flatMap((v) => v.devoluciones.filter((x) => x.estado === "REGISTRADA" && x.tipo !== "ANULACION").map((x) => ({ v, x })));
  const reembolsado = devoluciones.reduce((s, r) => s + n2(r.x.monto_reembolsado), 0);
  const dif = n2(t.diferencia);
  const kpis: [string, string][] = [
    ["Ventas", String(validas.length)],
    ["Total vendido", soles(vendido)],
    ["Ticket promedio", soles(validas.length ? vendido / validas.length : 0)],
    ["Anuladas", `${anuladas.length}`],
    ["Diferencia", `${dif > 0 ? "+" : ""}${soles(dif)}`],
  ];
  const wk = util / kpis.length;
  kpis.forEach(([k, v], i) => {
    const x = m + i * wk;
    doc.setFillColor(240, 247, 244);
    doc.roundedRect(x + 0.8, y, wk - 1.6, 13, 1.5, 1.5, "F");
    doc.setFont("helvetica", "normal").setFontSize(7.5).setTextColor(...GRIS);
    doc.text(k, x + 3, y + 4.5);
    doc.setFont("helvetica", "bold").setFontSize(11);
    doc.setTextColor(...((i === 4 && dif < 0 ? [185, 28, 28] : i === 4 && dif > 0 ? [180, 83, 9] : [20, 20, 20]) as [number, number, number]));
    doc.text(v, x + 3, y + 10.5);
  });
  y += 15;

  // ---------------- Arqueo por método
  titulo("Arqueo por método de pago");
  const arqueo = new Map((t.arqueos ?? []).map((a) => [a.metodo_pago_id, a]));
  const metodos = [
    ...d.metodos,
    ...(t.arqueos ?? [])
      .filter((a) => !d.metodos.some((x) => x.metodo_pago_id === a.metodo_pago_id))
      .map((a) => ({ metodo_pago_id: a.metodo_pago_id, metodo: a.metodo, monto_inicial: "0", cobros: "0", ingresos: "0", egresos: "0", esperado: a.monto_esperado })),
  ];
  const filasArq = metodos.map((x) => {
    const a = arqueo.get(x.metodo_pago_id);
    const esp = a?.monto_esperado ?? x.esperado;
    return { x, esp: n2(esp), cont: n2(a?.monto_declarado), dif: n2(a?.diferencia) };
  });
  const sum = (f: (r: (typeof filasArq)[number]) => number) => filasArq.reduce((s, r) => s + f(r), 0);
  tabla(
    [
      { titulo: "Método", w: 40 },
      { titulo: "Inicial", w: 20, derecha: true },
      { titulo: "Cobros", w: 22, derecha: true },
      { titulo: "Ingresos", w: 20, derecha: true },
      { titulo: "Egresos", w: 20, derecha: true },
      { titulo: "Esperado", w: 22, derecha: true },
      { titulo: "Contado", w: 22, derecha: true },
      { titulo: "Diferencia", w: util - 166, derecha: true },
    ],
    filasArq.map((r) => [r.x.metodo, soles(r.x.monto_inicial), soles(r.x.cobros), soles(r.x.ingresos), soles(r.x.egresos), soles(r.esp), soles(r.cont), soles(r.dif)]),
    {
      rojas: new Set(filasArq.map((r, i) => (r.dif < 0 ? i : -1))),
      total: [
        "Total",
        soles(sum((r) => n2(r.x.monto_inicial))),
        soles(sum((r) => n2(r.x.cobros))),
        soles(sum((r) => n2(r.x.ingresos))),
        soles(sum((r) => n2(r.x.egresos))),
        soles(sum((r) => r.esp)),
        soles(sum((r) => r.cont)),
        soles(sum((r) => r.dif)),
      ],
    },
  );

  // ---------------- Ventas
  titulo(`Ventas (${d.ventas.length})`);
  const ordenadas = [...d.ventas].sort((a, b) => a.fecha_emision.localeCompare(b.fecha_emision));
  tabla(
    [
      { titulo: "Ticket", w: 26 },
      { titulo: "Hora", w: 14 },
      { titulo: "Cliente", w: 44 },
      { titulo: "Vendió", w: 28 },
      { titulo: "Pago", w: 34 },
      { titulo: "Estado", w: 18 },
      { titulo: "Total", w: util - 164, derecha: true },
    ],
    ordenadas.map((v) => [
      v.numero_completo,
      hora(v.fecha_emision),
      v.cliente?.nombre ?? "Cliente varios",
      v.usuario.nombre,
      v.pagos.length ? [...new Set(v.pagos.map((p) => p.metodo))].join(", ") : n2(v.saldo_pendiente) > 0 ? "Crédito" : "-",
      v.estado === "ANULADA" ? "Anulada" : n2(v.saldo_pendiente) > 0 ? "Debe" : "Pagada",
      soles(v.total),
    ]),
    { rojas: new Set(ordenadas.map((v, i) => (v.estado === "ANULADA" ? i : -1))), total: ["Total", "", "", "", "", "", soles(vendido)] },
  );

  // ---------------- Productos vendidos
  titulo("Productos vendidos");
  const prods = new Map<string, { desc: string; um: string; cant: number; total: number }>();
  for (const v of validas)
    for (const l of v.lineas) {
      const k = `${l.descripcion}|${l.unidad_medida}`;
      const p = prods.get(k) ?? { desc: l.descripcion, um: l.unidad_medida, cant: 0, total: 0 };
      p.cant += n2(l.cantidad) - n2(l.cantidad_devuelta);
      p.total += n2(l.total);
      prods.set(k, p);
    }
  const listaProd = [...prods.values()].sort((a, b) => b.total - a.total);
  tabla(
    [
      { titulo: "Producto", w: util - 70 },
      { titulo: "Unidad", w: 18 },
      { titulo: "Cantidad", w: 22, derecha: true },
      { titulo: "Importe", w: 30, derecha: true },
    ],
    listaProd.map((p) => [p.desc, p.um, cant(p.cant), soles(p.total)]),
  );

  // ---------------- Devoluciones
  if (devoluciones.length) {
    titulo("Devoluciones");
    tabla(
      [
        { titulo: "Ticket", w: 28 },
        { titulo: "Hora", w: 16 },
        { titulo: "Tipo", w: 34 },
        { titulo: "Motivo", w: util - 128 },
        { titulo: "Reembolsado", w: 50, derecha: true },
      ],
      devoluciones.map(({ v, x }) => [v.numero_completo, hora(x.fecha), x.tipo.replace("DEVOLUCION_", "Devolución ").toLowerCase(), x.motivo, soles(x.monto_reembolsado)]),
      { total: ["Total reembolsado", "", "", "", soles(reembolsado)] },
    );
  }

  // ---------------- Movimientos manuales
  titulo("Ingresos y egresos de caja");
  const movs = d.movimientos.filter((x) => x.estado === "REGISTRADO").sort((a, b) => a.fecha.localeCompare(b.fecha));
  tabla(
    [
      { titulo: "Hora", w: 14 },
      { titulo: "Tipo", w: 18 },
      { titulo: "Concepto", w: 38 },
      { titulo: "Método", w: 24 },
      { titulo: "Detalle", w: util - 124 },
      { titulo: "Monto", w: 30, derecha: true },
    ],
    movs.map((x) => [
      hora(x.fecha),
      x.tipo === "INGRESO" ? "Ingreso" : "Egreso",
      x.concepto.nombre,
      x.metodo_pago.nombre,
      [x.descripcion, x.venta_numero ? `Ticket ${x.venta_numero}` : null, x.usuario.nombre].filter(Boolean).join(" · "),
      `${x.tipo === "EGRESO" ? "-" : "+"}${soles(x.monto)}`,
    ]),
  );

  // ---------------- Firmas
  espacio(24);
  y += 18;
  doc.setDrawColor(30, 30, 30).setLineWidth(0.3);
  doc.line(m + 8, y, m + 78, y);
  doc.line(ancho - m - 78, y, ancho - m - 8, y);
  doc.setFont("helvetica", "normal").setFontSize(8.5).setTextColor(30, 30, 30);
  doc.text("Cajero", m + 43, y + 4, { align: "center" });
  doc.text("Administrador", ancho - m - 43, y + 4, { align: "center" });

  // Pie con número de página
  const paginas = doc.getNumberOfPages();
  for (let p = 1; p <= paginas; p++) {
    doc.setPage(p);
    doc.setFont("helvetica", "normal").setFontSize(7).setTextColor(...GRIS);
    doc.text(`${d.empresa} · ${t.caja.nombre} · Generado ${fh(new Date().toISOString())}`, m, alto - 6);
    doc.text(`Página ${p} de ${paginas}`, ancho - m, alto - 6, { align: "right" });
  }

  const fecha = new Date(t.cerrado_en ?? t.abierto_en).toLocaleDateString("en-CA", { timeZone: "America/Lima" });
  const limpio = (s: string) => s.normalize("NFD").replace(/[̀-ͯ]/g, "").replace(/[^A-Za-z0-9]+/g, "_").replace(/^_|_$/g, "");
  doc.save(`Cierre_${limpio(d.sucursal)}_${limpio(t.abierto_por.nombre)}_${fecha}_${hora(t.cerrado_en ?? t.abierto_en).replace(":", "")}.pdf`);
}

/** Carga y descarga el PDF de cierre de una apertura de caja. */
export async function descargarCierre(turnoId: string, cabecera: Cabecera, empresa: string, sucursal: string) {
  descargarPdfCierre(await cargarDatosCierre(turnoId, cabecera, empresa, sucursal));
}
