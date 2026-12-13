"use client";

import { useMemo, useState } from "react";
import Link from "next/link";
import { useQuery } from "@tanstack/react-query";
import { ArrowLeft, FileSpreadsheet, FileText, PackageSearch, Search } from "lucide-react";
import { api, ok } from "@/lib/api/cliente";
import type { components } from "@/lib/api/esquema";
import { useSucursal } from "@/lib/hooks";
import { tienePermiso } from "@/lib/sesion";
import { puedeVerRuta } from "@/lib/navegacion";
import { cantidad, hoyLima, soles } from "@/lib/formato";
import { avisar } from "@/lib/avisos";
import { crearXlsx, descargarBlob, TIPO_XLSX, type Celda, type Columna } from "@/lib/exportar-xlsx";
import { PaginaAnimada } from "@/components/animacion";
import { Boton, Encabezado, EsqueletoTabla, Insignia, Kpi, MensajeError, Tarjeta, Vacio, estiloCampo, estiloTabla } from "@/components/ui";

type Item = components["schemas"]["StockGlobalItem"];
type Estado = "OK" | "BAJO" | "SIN_STOCK";

const LINEAS: Record<string, string> = { PRODUCTO: "Producto", COMBO: "Combo", SERVICIO: "Servicio", BATIDO: "Batido", POSTRE: "Postre", INSUMO: "Insumo" };
const ESTADOS: Record<Estado, { texto: string; tono: "verde" | "ambar" | "rojo" }> = {
  OK: { texto: "Con stock", tono: "verde" },
  BAJO: { texto: "Stock bajo", tono: "ambar" },
  SIN_STOCK: { texto: "Sin stock", tono: "rojo" },
};

function lineaDe(it: Item) {
  const l = it.linea ?? "GENERAL";
  if (l !== "GENERAL") return l;
  return it.tipo === "COMBO" ? "COMBO" : it.tipo === "SERVICIO" ? "SERVICIO" : "PRODUCTO";
}

/** Combos y batidos no tienen stock propio: su disponibilidad se calcula de sus componentes. */
const calculado = (it: Item) => it.tipo === "COMBO";

function normalizar(s: string) {
  return s.normalize("NFD").replace(/[̀-ͯ]/g, "").toLowerCase();
}

type Fila = {
  it: Item;
  nombre: string;
  linea: string;
  sedes: { id: string; nombre: string; disponible: number; minimo: number; estado: Estado; precio: number | null; costo: number | null; ubicacion: string }[];
  total: number;
  minimo: number;
  estado: Estado;
  valor: number | null;
};

/**
 * Reporte de todos los productos con su stock y precio en cada sucursal.
 * Se filtra en pantalla y se exporta a Excel (con autofiltro) o PDF.
 */
export default function ReporteProductosSucursales() {
  const { sesion } = useSucursal();
  const puede = (p: string) => tienePermiso(sesion, p);
  const verCostos = puede("productos.ver_costos");
  // El almacenero no ve el centro de reportes: vuelve a Inventario
  const volver = puedeVerRuta("/reportes", puede) ? { href: "/reportes", texto: "Reportes" } : { href: "/inventario", texto: "Inventario" };

  const datos = useQuery({
    queryKey: ["reporte-productos-sucursales"],
    enabled: puede("inventario.ver"),
    queryFn: async () => {
      const todos: Item[] = [];
      let cursor: string | undefined;
      for (let i = 0; i < 50; i++) {
        const pag = await ok(api.GET("/inventario/stock-global", { params: { query: { limit: 200, cursor } }, headers: { "X-Sin-Sucursal": "1" } }));
        todos.push(...pag.data);
        cursor = pag.next_cursor ?? undefined;
        if (!cursor) break;
      }
      // Ordenado por categoría y luego por nombre, igual en pantalla, Excel y PDF
      return todos.sort((a, b) => (a.categoria ?? "~").localeCompare(b.categoria ?? "~") || a.producto.localeCompare(b.producto) || (a.variante ?? "").localeCompare(b.variante ?? ""));
    },
  });

  const items = useMemo(() => datos.data ?? [], [datos.data]);
  const sucursales = useMemo(() => {
    const m = new Map<string, string>();
    for (const it of items) for (const s of it.por_sucursal) if (!m.has(s.sucursal_id)) m.set(s.sucursal_id, s.sucursal);
    return Array.from(m, ([id, nombre]) => ({ id, nombre }));
  }, [items]);
  const categorias = useMemo(() => Array.from(new Set(items.map((i) => i.categoria).filter(Boolean) as string[])).sort((a, b) => a.localeCompare(b)), [items]);
  const marcas = useMemo(() => Array.from(new Set(items.map((i) => i.marca).filter(Boolean) as string[])).sort((a, b) => a.localeCompare(b)), [items]);

  const [texto, setTexto] = useState("");
  const [categoria, setCategoria] = useState("");
  const [marca, setMarca] = useState("");
  const [linea, setLinea] = useState("");
  const [estado, setEstado] = useState<"" | Estado>("");
  const [ocultas, setOcultas] = useState<Set<string>>(new Set());
  const elegidas = sucursales.filter((s) => !ocultas.has(s.id));

  const filas: Fila[] = useMemo(() => {
    const q = normalizar(texto.trim());
    const ids = new Set(elegidas.map((s) => s.id));
    const res: Fila[] = [];
    for (const it of items) {
      const lin = lineaDe(it);
      if (categoria && (it.categoria ?? "") !== categoria) continue;
      if (marca && (it.marca ?? "") !== marca) continue;
      if (linea && lin !== linea) continue;
      const nombre = it.variante && it.variante !== "Principal" ? `${it.producto} · ${it.variante}` : it.producto;
      if (q) {
        const campos = normalizar([nombre, it.codigo ?? "", it.sku ?? "", ...(it.codigos_barra ?? [])].join(" "));
        if (!campos.includes(q)) continue;
      }
      const sedes = it.por_sucursal
        .filter((s) => ids.has(s.sucursal_id))
        .map((s) => ({
          id: s.sucursal_id,
          nombre: s.sucursal,
          disponible: Number(s.disponible),
          minimo: Number(s.stock_minimo),
          estado: s.estado_stock as Estado,
          precio: s.precio_venta != null ? Number(s.precio_venta) : null,
          costo: s.costo_promedio != null ? Number(s.costo_promedio) : null,
          ubicacion: s.ubicacion ?? "",
        }));
      const total = sedes.reduce((t, s) => t + s.disponible, 0);
      const minimo = sedes.reduce((t, s) => t + s.minimo, 0);
      const est: Estado = total <= 0 ? "SIN_STOCK" : minimo > 0 && total <= minimo ? "BAJO" : "OK";
      if (estado && est !== estado) continue;
      const valor = verCostos && !calculado(it)
        ? sedes.reduce((t, s) => t + (s.costo != null ? s.costo * s.disponible : 0), 0)
        : null;
      res.push({ it, nombre, linea: lin, sedes, total, minimo, estado: est, valor });
    }
    return res;
  }, [items, elegidas, texto, categoria, marca, linea, estado, verCostos]);

  // Sin combos/batidos (calculados) ni insumos (van en g, ml o scoops)
  const unidades = filas.filter((f) => !calculado(f.it) && f.linea !== "INSUMO").reduce((t, f) => t + f.total, 0);
  const valorTotal = filas.reduce((t, f) => t + (f.valor ?? 0), 0);
  const sinStock = filas.filter((f) => f.estado === "SIN_STOCK").length;
  const hayFiltros = !!(texto || categoria || marca || linea || estado || ocultas.size);

  function resumenFiltros() {
    const partes = [
      texto && `búsqueda «${texto}»`,
      categoria && `categoría ${categoria}`,
      marca && `marca ${marca}`,
      linea && `línea ${LINEAS[linea]}`,
      estado && ESTADOS[estado].texto.toLowerCase(),
      ocultas.size > 0 && `sucursales: ${elegidas.map((s) => s.nombre).join(", ")}`,
    ].filter(Boolean);
    return partes.length ? `Filtros: ${partes.join(" · ")}` : "Todos los productos y sucursales";
  }

  function exportarExcel() {
    const base: Columna[] = [
      { titulo: "Producto", ancho: 38 },
      { titulo: "Código", ancho: 16 },
      { titulo: "Códigos de barra", ancho: 18 },
      { titulo: "Categoría", ancho: 22 },
      { titulo: "Marca", ancho: 18 },
      { titulo: "Línea", ancho: 11 },
    ];
    const datosBase = (f: Fila): Celda[] => [
      f.nombre, f.it.codigo ?? f.it.sku ?? "", (f.it.codigos_barra ?? []).join(", "), f.it.categoria ?? "", f.it.marca ?? "", LINEAS[f.linea],
    ];
    const resumen = {
      nombre: "Resumen por producto",
      columnas: [
        ...base,
        { titulo: "Precio de venta", ancho: 15, formato: "soles" as const },
        ...elegidas.map((s) => ({ titulo: `Stock ${s.nombre}`, ancho: Math.max(12, s.nombre.length + 7), formato: "cantidad" as const })),
        { titulo: "Stock total", ancho: 12, formato: "cantidad" as const },
        { titulo: "Estado", ancho: 12 },
        ...(verCostos ? [{ titulo: "Valor al costo", ancho: 15, formato: "soles" as const }] : []),
      ],
      filas: filas.map((f) => [
        ...datosBase(f),
        f.it.precio_venta != null ? Number(f.it.precio_venta) : null,
        ...elegidas.map((s) => f.sedes.find((x) => x.id === s.id)?.disponible ?? 0),
        calculado(f.it) ? null : f.total,
        ESTADOS[f.estado].texto,
        ...(verCostos ? [f.valor] : []),
      ]),
    };
    const detalle = {
      nombre: "Detalle por sucursal",
      columnas: [
        ...base,
        { titulo: "Sucursal", ancho: 24 },
        { titulo: "Precio en sucursal", ancho: 16, formato: "soles" as const },
        { titulo: "Stock", ancho: 10, formato: "cantidad" as const },
        { titulo: "Stock mínimo", ancho: 13, formato: "cantidad" as const },
        { titulo: "Estado", ancho: 12 },
        { titulo: "Ubicación", ancho: 14 },
        ...(verCostos ? [{ titulo: "Costo promedio", ancho: 15, formato: "soles" as const }, { titulo: "Valor al costo", ancho: 15, formato: "soles" as const }] : []),
      ],
      filas: filas.flatMap((f) =>
        f.sedes.map((s): Celda[] => [
          ...datosBase(f),
          s.nombre,
          s.precio,
          s.disponible,
          s.minimo,
          ESTADOS[s.estado]?.texto ?? s.estado,
          s.ubicacion,
          ...(verCostos ? [s.costo, s.costo != null && !calculado(f.it) ? Math.round(s.costo * s.disponible * 100) / 100 : null] : []),
        ]),
      ),
    };
    try {
      descargarBlob(crearXlsx([resumen, detalle]) as BlobPart, `productos-por-sucursal-${hoyLima()}.xlsx`, TIPO_XLSX);
      avisar(`Excel generado con ${filas.length} producto(s)`);
    } catch (e) {
      avisar(e instanceof Error ? e.message : "No se pudo generar el Excel", "error");
    }
  }

  async function exportarPdf() {
    try {
      const { generarPdfProductosSucursales } = await import("./pdf");
      await generarPdfProductosSucursales({
        empresa: sesion?.perfil.empresa.nombre_comercial ?? "Cultura Fit",
        subtitulo: resumenFiltros(),
        sucursales: elegidas,
        filas: filas.map((f) => ({
          nombre: f.nombre,
          codigo: f.it.codigo ?? f.it.sku ?? "",
          categoria: f.it.categoria ?? "",
          precio: f.it.precio_venta != null ? Number(f.it.precio_venta) : null,
          porSucursal: elegidas.map((s) => f.sedes.find((x) => x.id === s.id)?.disponible ?? 0),
          total: calculado(f.it) ? null : f.total,
          estado: ESTADOS[f.estado].texto,
        })),
        unidades,
      });
    } catch (e) {
      avisar(e instanceof Error ? e.message : "No se pudo generar el PDF", "error");
    }
  }

  if (!puede("inventario.ver")) {
    return <PaginaAnimada><Encabezado titulo="Productos por sucursal" /><Vacio texto="Tu rol no tiene acceso al inventario" /></PaginaAnimada>;
  }

  return (
    <PaginaAnimada>
      <Link href={volver.href} className="mb-3 inline-flex items-center gap-1.5 text-sm text-tenue hover:text-tinta">
        <ArrowLeft className="size-4" /> {volver.texto}
      </Link>
      <Encabezado
        titulo="Productos por sucursal"
        descripcion="Todos tus productos con su stock y precio en cada sucursal. Filtra aquí y exporta lo que ves."
        acciones={
          <div className="flex flex-wrap gap-2">
            <Boton variante="secundario" onClick={exportarPdf} disabled={!datos.data || filas.length === 0}>
              <FileText className="size-4" /> PDF
            </Boton>
            <Boton onClick={exportarExcel} disabled={!datos.data || filas.length === 0}>
              <FileSpreadsheet className="size-4" /> Excel
            </Boton>
          </div>
        }
      />

      <div className="mb-6 grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
        <Kpi etiqueta="Productos" valor={datos.data ? filas.length : "…"} detalle={datos.data && hayFiltros ? `de ${items.length}` : undefined} />
        <Kpi etiqueta="Unidades en stock" valor={datos.data ? cantidad(String(unidades)) : "…"} detalle={`${elegidas.length} sucursal(es) · sin insumos`} />
        <Kpi etiqueta="Sin stock" valor={datos.data ? sinStock : "…"} />
        {verCostos && <Kpi etiqueta="Valor al costo" valor={datos.data ? soles(valorTotal) : "…"} />}
      </div>

      <Tarjeta>
        <div className="mb-4 grid gap-3 sm:grid-cols-2 lg:grid-cols-5">
          <label className="space-y-1 text-xs text-tenue sm:col-span-2 lg:col-span-1">Buscar
            <div className="relative">
              <Search className="pointer-events-none absolute left-3 top-1/2 size-4 -translate-y-1/2 text-tenue" aria-hidden />
              <input value={texto} onChange={(e) => setTexto(e.target.value)} placeholder="Nombre o código" className={`${estiloCampo} block w-full pl-9`} />
            </div>
          </label>
          <label className="space-y-1 text-xs text-tenue">Categoría
            <select value={categoria} onChange={(e) => setCategoria(e.target.value)} className={`${estiloCampo} block w-full`}>
              <option value="">Todas</option>
              {categorias.map((c) => <option key={c} value={c}>{c}</option>)}
            </select>
          </label>
          <label className="space-y-1 text-xs text-tenue">Marca
            <select value={marca} onChange={(e) => setMarca(e.target.value)} className={`${estiloCampo} block w-full`}>
              <option value="">Todas</option>
              {marcas.map((m) => <option key={m} value={m}>{m}</option>)}
            </select>
          </label>
          <label className="space-y-1 text-xs text-tenue">Línea
            <select value={linea} onChange={(e) => setLinea(e.target.value)} className={`${estiloCampo} block w-full`}>
              <option value="">Todas</option>
              {Object.entries(LINEAS).map(([v, t]) => <option key={v} value={v}>{t}</option>)}
            </select>
          </label>
          <label className="space-y-1 text-xs text-tenue">Estado
            <select value={estado} onChange={(e) => setEstado(e.target.value as "" | Estado)} className={`${estiloCampo} block w-full`}>
              <option value="">Todos</option>
              {(Object.keys(ESTADOS) as Estado[]).map((k) => <option key={k} value={k}>{ESTADOS[k].texto}</option>)}
            </select>
          </label>
        </div>

        {sucursales.length > 1 && (
          <div className="mb-4 flex flex-wrap items-center gap-1.5">
            <span className="mr-1 text-xs text-tenue">Sucursales:</span>
            {sucursales.map((s) => {
              const activa = !ocultas.has(s.id);
              return (
                <button
                  key={s.id}
                  type="button"
                  aria-pressed={activa}
                  onClick={() => {
                    const n = new Set(ocultas);
                    if (activa) {
                      if (elegidas.length > 1) n.add(s.id);
                    } else n.delete(s.id);
                    setOcultas(n);
                  }}
                  className={`rounded-full px-3 py-1 text-xs font-medium transition-colors ${activa ? "bg-marca text-white" : "bg-superficie-alt text-tenue hover:text-tinta"}`}
                >
                  {s.nombre}
                </button>
              );
            })}
            {hayFiltros && (
              <button type="button" onClick={() => { setTexto(""); setCategoria(""); setMarca(""); setLinea(""); setEstado(""); setOcultas(new Set()); }}
                className="ml-auto text-xs font-medium text-marca hover:underline">
                Limpiar filtros
              </button>
            )}
          </div>
        )}

        {datos.isPending ? (
          <EsqueletoTabla columnas={6} />
        ) : datos.error ? (
          <MensajeError error={datos.error} />
        ) : filas.length === 0 ? (
          <Vacio icono={PackageSearch} texto={hayFiltros ? "No hay productos con esos filtros" : "Aún no tienes productos en el catálogo"} />
        ) : (
          <div className={`${estiloTabla.contenedor} max-h-[65vh] overflow-y-auto`}>
            <table className={estiloTabla.tabla}>
              <thead className="sticky top-0 z-10">
                <tr>
                  <th className={estiloTabla.th}>Producto</th>
                  <th className={estiloTabla.th}>Categoría</th>
                  <th className={`${estiloTabla.th} text-right`}>Precio</th>
                  {elegidas.map((s) => <th key={s.id} className={`${estiloTabla.th} text-right`}>{s.nombre}</th>)}
                  <th className={`${estiloTabla.th} text-right`}>Total</th>
                  <th className={estiloTabla.th}>Estado</th>
                </tr>
              </thead>
              <tbody>
                {filas.map((f) => (
                  <tr key={f.it.variante_id} className={estiloTabla.fila}>
                    <td className={estiloTabla.td}>
                      <p className="font-medium text-tinta">{f.nombre}</p>
                      <p className="text-xs text-tenue">
                        {[f.it.codigo ?? f.it.sku, f.it.marca, f.linea !== "PRODUCTO" ? LINEAS[f.linea] : null].filter(Boolean).join(" · ") || "—"}
                      </p>
                    </td>
                    <td className={`${estiloTabla.td} text-tenue`}>{f.it.categoria ?? "—"}</td>
                    <td className={`${estiloTabla.td} text-right tabular-nums`}>{soles(f.it.precio_venta)}</td>
                    {elegidas.map((s) => {
                      const x = f.sedes.find((y) => y.id === s.id);
                      const precioDistinto = x?.precio != null && f.it.precio_venta != null && x.precio !== Number(f.it.precio_venta);
                      return (
                        <td key={s.id} className={`${estiloTabla.td} text-right tabular-nums`}>
                          <span className={!x || x.disponible <= 0 ? "text-red-700 dark:text-red-400" : x.estado === "BAJO" ? "text-amber-700 dark:text-amber-300" : "text-tinta"}>
                            {cantidad(String(x?.disponible ?? 0))}
                          </span>
                          {precioDistinto && <p className="text-[11px] text-tenue">{soles(x!.precio)}</p>}
                        </td>
                      );
                    })}
                    <td className={`${estiloTabla.td} text-right font-semibold tabular-nums`}>{calculado(f.it) ? <span className="text-xs font-normal text-tenue">calculado</span> : cantidad(String(f.total))}</td>
                    <td className={estiloTabla.td}><Insignia tono={ESTADOS[f.estado].tono}>{ESTADOS[f.estado].texto}</Insignia></td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </Tarjeta>
    </PaginaAnimada>
  );
}
