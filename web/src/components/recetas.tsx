"use client";

import { useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { Minus, Plus, Printer, Search, Trash2 } from "lucide-react";
import { api, ok } from "@/lib/api/cliente";
import type { components } from "@/lib/api/esquema";
import { useAccion } from "@/lib/acciones";
import { useSucursal } from "@/lib/hooks";
import { cantidad, soles } from "@/lib/formato";
import { BuscadorProducto } from "./buscador-producto";
import { Boton, ImagenSegura, estiloCampo } from "./ui";
import { Campo, FormularioAccion, Modal, aCantidad, aDinero, campo } from "./formulario";

type Producto = components["schemas"]["Producto"];
export type Linea = components["schemas"]["LineaProducto"];

/** Unidad base legible para cantidades de receta. */
export function unidadCorta(u?: string | null) {
  switch (u) {
    case "G": return "g";
    case "KG": return "kg";
    case "ML": return "ml";
    case "L": return "L";
    case "SRV": return "scoop";
    case "PAQ": return "paq.";
    default: return "und.";
  }
}

export type InfoVariante = {
  varianteId: string;
  nombre: string;
  unidad: string;
  precio: number;
  costo: number | null; // por unidad de la variante; null sin permiso de costos
  linea: Linea;
  tipo: Producto["tipo"];
  imagenUrl?: string | null;
  categoria?: string | null;
  disponible?: number | null;
  tieneSku: boolean;
  activo: boolean;
};

/**
 * Catálogo completo indexado por variante: nombre, unidad, precio, foto, categoría y costo de
 * referencia. Sirve para mostrar el menú visual con imágenes, estimar costos y
 * calcular el «precio normal» de un combo.
 */
export function useMapaCatalogo() {
  const { id, cabecera } = useSucursal();
  return useQuery({
    queryKey: ["productos", "mapa", id],
    enabled: !!id,
    staleTime: 60_000,
    queryFn: async () => {
      const mapa = new Map<string, InfoVariante>();
      let cursor: string | undefined;
      for (let i = 0; i < 10; i++) {
        const pag = await ok(api.GET("/productos", { params: { header: cabecera, query: { limit: 200, cursor } } }));
        for (const p of pag.data) {
          const img = p.imagenes[0]?.url ?? null;
          const cat = p.categoria?.nombre ?? null;
          for (const v of p.variantes) {
            const nombre = v.nombre && v.nombre !== "Principal" ? `${p.nombre} · ${v.nombre}` : p.nombre;
            mapa.set(v.id, {
              varianteId: v.id,
              nombre,
              unidad: p.unidad_medida,
              precio: Number(v.precio_sucursal ?? v.precio_venta),
              costo: v.costo_referencial != null ? Number(v.costo_referencial) : null,
              linea: p.linea ?? "GENERAL",
              tipo: p.tipo,
              imagenUrl: img,
              categoria: cat,
              disponible: v.stock?.disponible != null ? Number(v.stock.disponible) : null,
              tieneSku: v.sku_id != null,
              activo: p.activo && v.activo,
            });
          }
        }
        cursor = pag.next_cursor ?? undefined;
        if (!cursor) break;
      }
      return mapa;
    },
  });
}

export function useProductosDeLinea(linea: Linea, tipo?: Producto["tipo"]) {
  const { id, cabecera } = useSucursal();
  return useQuery({
    queryKey: ["productos", "linea", linea, tipo, id],
    enabled: !!id,
    queryFn: () => ok(api.GET("/productos", { params: { header: cabecera, query: { linea, tipo, limit: 200 } } })),
  });
}

export type Ingrediente = { varianteId: string; descripcion: string; cantidad: string };

/** Costo estimado de una receta con los costos de referencia (null si falta alguno). */
export function costoReceta(items: { variante_id?: string; varianteId?: string; cantidad: string }[], mapa?: Map<string, InfoVariante>) {
  if (!mapa) return null;
  let total = 0;
  for (const it of items) {
    const info = mapa.get(it.variante_id ?? it.varianteId ?? "");
    if (!info || info.costo == null) return null;
    total += info.costo * Number(it.cantidad);
  }
  return total;
}

export function margen(precio: number, costo: number | null) {
  if (costo == null || precio <= 0) return null;
  return Math.round(((precio - costo) / precio) * 1000) / 10;
}

/** Lista editable de ingredientes/componentes con su foto, unidad y costo parcial. */
export function EditorIngredientes({
  items,
  onCambio,
  mapa,
  etiqueta,
  ayuda,
  mostrarBuscador = true,
}: {
  items: Ingrediente[];
  onCambio: (items: Ingrediente[]) => void;
  mapa?: Map<string, InfoVariante>;
  etiqueta: string;
  ayuda?: string;
  mostrarBuscador?: boolean;
}) {
  return (
    <Campo etiqueta={etiqueta} ayuda={ayuda}>
      {mostrarBuscador && (
        <BuscadorProducto
          soloConSku
          placeholder="Buscar ingrediente o producto…"
          onElegir={(v) => {
            if (items.some((i) => i.varianteId === v.variante_id)) return;
            onCambio([...items, { varianteId: v.variante_id, descripcion: `${v.producto}${v.variante ? ` · ${v.variante}` : ""}`, cantidad: "1" }]);
          }}
        />
      )}
      {items.length > 0 && (
        <ul className="mt-2 divide-y divide-borde rounded-lg border border-borde">
          {items.map((it, i) => {
            const info = mapa?.get(it.varianteId);
            const parcial = info?.costo != null ? info.costo * Number(it.cantidad || 0) : null;
            return (
              <li key={it.varianteId} className="flex items-center gap-2 px-3 py-2 text-sm">
                <ImagenSegura url={info?.imagenUrl} alt={it.descripcion} className="size-8 rounded-md" />
                <span className="min-w-0 flex-1 truncate">{it.descripcion}</span>
                <input
                  inputMode="decimal"
                  aria-label={`Cantidad de ${it.descripcion}`}
                  value={it.cantidad}
                  onChange={(e) => onCambio(items.map((x, j) => (j === i ? { ...x, cantidad: e.target.value } : x)))}
                  className={`${estiloCampo} w-18 shrink-0 py-1 text-right tabular-nums`}
                />
                <span className="w-11 text-xs text-tenue">{unidadCorta(info?.unidad)}</span>
                {parcial != null && <span className="hidden w-16 text-right text-xs tabular-nums text-tenue sm:block">{soles(parcial)}</span>}
                <button type="button" aria-label={`Quitar ${it.descripcion}`} onClick={() => onCambio(items.filter((_, j) => j !== i))}
                  className="rounded p-1 text-tenue hover:text-red-600">
                  <Trash2 className="size-3.5" />
                </button>
              </li>
            );
          })}
        </ul>
      )}
    </Campo>
  );
}

const INVALIDAR = ["productos", "pos-productos", "stock", "producciones"];

const EJEMPLOS: Record<string, string> = {
  COMBO: "Ej.: Combo creatina + proteína",
  BATIDO: "Ej.: Batido de plátano y avena",
  POSTRE: "Ej.: Alfajor proteico",
};

/**
 * Alta y edición de combos, batidos y postres con selector visual de catálogo e imágenes.
 */
export function FormPreparado({ linea, producto, onCerrar }: { linea: "COMBO" | Linea; producto?: Producto; onCerrar: () => void }) {
  const mapa = useMapaCatalogo();
  const v = producto?.variantes[0];
  const esPostre = linea === "POSTRE";
  const esCombo = linea === "COMBO";
  const conReceta = linea === "BATIDO" || esPostre;
  const iniciales = (esPostre ? v?.receta : v?.componentes) ?? [];

  const [nombre, setNombre] = useState(producto?.nombre ?? "");
  const [precio, setPrecio] = useState(v ? Number(v.precio_venta).toFixed(2) : "");
  const [descripcion, setDescripcion] = useState(producto?.descripcion ?? "");
  const [preparacion, setPreparacion] = useState(producto?.preparacion ?? "");
  const [rendimiento, setRendimiento] = useState(producto?.rendimiento ?? "1");
  const [items, setItems] = useState<Ingrediente[]>(
    iniciales.map((c) => ({ varianteId: c.variante_id, descripcion: c.descripcion, cantidad: c.cantidad })),
  );
  const [busquedaCat, setBusquedaCat] = useState("");
  const [catFiltro, setCatFiltro] = useState("TODAS");

  const titulo = { COMBO: "combo", BATIDO: "batido", POSTRE: "postre", GENERAL: "producto", INSUMO: "insumo" }[linea];
  const costo = costoReceta(items, mapa.data);
  const costoUnidad = costo != null && esPostre ? costo / Math.max(Number(rendimiento) || 1, 0.001) : costo;
  const precioNormal = esCombo && mapa.data
    ? items.reduce((s, it) => s + (mapa.data!.get(it.varianteId)?.precio ?? 0) * Number(it.cantidad || 0), 0)
    : null;

  const elegibles = Array.from(mapa.data?.values() ?? []).filter((it) => {
    if (!it.activo || !it.tieneSku || it.tipo === "COMBO") return false;
    if (esCombo && it.linea === "INSUMO") return false;
    return true;
  }).sort((a, b) => a.nombre.localeCompare(b.nombre));

  const categoriasDisp = [
    "TODAS",
    ...Array.from(
      new Set(
        elegibles
          .map((it) => (it.linea === "INSUMO" ? "Insumos" : it.categoria?.trim() || ""))
          .filter(Boolean),
      ),
    ).sort((a, b) => a.localeCompare(b)),
  ];

  const qNorm = busquedaCat.trim().toLowerCase();
  const catalogoFiltrado = elegibles.filter((it) => {
    if (catFiltro !== "TODAS") {
      if (catFiltro === "Insumos" && it.linea !== "INSUMO") return false;
      if (catFiltro !== "Insumos" && it.categoria?.trim() !== catFiltro) return false;
    }
    if (!qNorm) return true;
    return it.nombre.toLowerCase().includes(qNorm) || (it.categoria ?? "").toLowerCase().includes(qNorm);
  });

  function ajustarItem(info: InfoVariante, delta: number) {
    setItems((prev) => {
      const idx = prev.findIndex((i) => i.varianteId === info.varianteId);
      if (idx < 0) {
        return delta > 0 ? [...prev, { varianteId: info.varianteId, descripcion: info.nombre, cantidad: String(delta) }] : prev;
      }
      const nextCant = Math.round(((Number(prev[idx].cantidad) || 0) + delta) * 1000) / 1000;
      if (nextCant <= 0) {
        return prev.filter((_, j) => j !== idx);
      }
      return prev.map((it, j) => (j === idx ? { ...it, cantidad: String(nextCant) } : it));
    });
  }

  const accion = useAccion(() => {
    const lista = items.map((it) => ({ variante_id: it.varianteId, cantidad: aCantidad(it.cantidad || "1") }));
    const variante = {
      ...(v ? { id: v.id } : {}),
      precio_venta: aDinero(precio),
      ...(esPostre ? { receta: lista } : { componentes: lista }),
    };
    if (producto) {
      return ok(api.PATCH("/productos/{id}", {
        params: { path: { id: producto.id } },
        body: {
          nombre: nombre.trim(),
          descripcion: descripcion.trim() || undefined,
          ...(conReceta ? { preparacion: preparacion.trim() } : {}),
          ...(esPostre ? { rendimiento: aCantidad(rendimiento || "1") } : {}),
          variantes: [variante],
        },
      }));
    }
    return ok(api.POST("/productos", {
      body: {
        nombre: nombre.trim(),
        unidad_medida: "UND",
        descripcion: descripcion.trim() || undefined,
        tipo: esPostre ? "BIEN" : "COMBO",
        linea: esCombo ? "GENERAL" : linea,
        ...(conReceta && preparacion.trim() ? { preparacion: preparacion.trim() } : {}),
        ...(esPostre ? { rendimiento: aCantidad(rendimiento || "1") } : {}),
        variantes: [variante],
      },
    }));
  }, { invalidar: INVALIDAR, exito: (p) => `«${p.nombre}» guardado`, alTerminar: onCerrar });

  return (
    <Modal
      titulo={producto ? `Editar ${titulo}` : `Nuevo ${titulo}`}
      descripcion={esCombo ? "Ponle nombre y precio, y toca los productos del menú para armar el combo" : "Ponle nombre y precio, y toca los ingredientes del menú"}
      onCerrar={onCerrar}
      ancho="max-w-3xl"
    >
      <FormularioAccion
        onEnviar={() => items.length > 0 && accion.mutate(undefined)}
        onCancelar={onCerrar}
        enviando={accion.isPending}
        deshabilitado={items.length === 0}
        error={accion.error}
        textoEnviar={producto ? "Guardar cambios" : `Crear ${titulo}`}
      >
        <div className="grid gap-3 sm:grid-cols-3">
          <Campo etiqueta="Nombre" className="sm:col-span-2">
            <input required minLength={2} maxLength={150} value={nombre} onChange={(e) => setNombre(e.target.value)} className={campo}
              placeholder={EJEMPLOS[linea] ?? ""} />
          </Campo>
          <Campo etiqueta="Precio de venta (S/)">
            <input required inputMode="decimal" value={precio} onChange={(e) => setPrecio(e.target.value)} className={campo} placeholder="0.00" />
          </Campo>
        </div>

        {esPostre && (
          <Campo etiqueta="La receta rinde (unidades)" ayuda="Las cantidades de abajo son para una tanda de este rendimiento.">
            <input required inputMode="decimal" value={rendimiento} onChange={(e) => setRendimiento(e.target.value)} className={`${campo} w-32`} />
          </Campo>
        )}

        {/* Menú visual con fotos: se desliza hacia abajo */}
        <section className="min-w-0 space-y-3 rounded-xl border border-borde p-3">
          <p className="text-sm font-medium text-tinta">{esCombo ? "Menú de productos" : "Menú de ingredientes"}</p>
          <div className="relative">
            <Search className="pointer-events-none absolute left-3 top-1/2 size-4 -translate-y-1/2 text-tenue" aria-hidden />
            <input
              value={busquedaCat}
              onChange={(e) => setBusquedaCat(e.target.value)}
              placeholder={esCombo ? "Buscar producto por nombre o categoría…" : "Buscar insumo o producto…"}
              className={`${estiloCampo} w-full pl-9`}
            />
          </div>

          <div className="flex max-h-24 flex-wrap gap-1.5 overflow-y-auto">
            {categoriasDisp.map((c) => (
              <button
                key={c}
                type="button"
                onClick={() => setCatFiltro(c)}
                className={`rounded-full px-3 py-1 text-xs font-medium transition-colors ${
                  catFiltro === c ? "bg-marca text-white" : "bg-superficie-alt text-tenue hover:text-tinta"
                }`}
              >
                {c === "TODAS" ? "Todos" : c}
              </button>
            ))}
          </div>

          <div className="grid max-h-[44vh] grid-cols-2 gap-2.5 overflow-y-auto overscroll-contain pr-1 sm:grid-cols-3 md:grid-cols-4">
            {catalogoFiltrado.length === 0 ? (
              <p className="col-span-full py-8 text-center text-xs text-tenue">Sin productos para este filtro</p>
            ) : (
              catalogoFiltrado.map((it) => {
                const seleccionado = items.find((x) => x.varianteId === it.varianteId);
                const cantSel = Number(seleccionado?.cantidad ?? 0);
                return (
                  <div
                    key={it.varianteId}
                    className={`flex flex-col rounded-xl border p-2.5 text-left transition-all ${
                      seleccionado ? "border-marca bg-marca-suave/30 ring-1 ring-marca/30" : "border-borde bg-superficie hover:border-marca/60"
                    }`}
                  >
                    <button
                      type="button"
                      onClick={() => ajustarItem(it, 1)}
                      className="flex flex-1 flex-col items-start text-left"
                    >
                      <div className="mb-2 flex w-full items-start justify-between gap-1.5">
                        <ImagenSegura url={it.imagenUrl} alt={it.nombre} className="size-12 rounded-lg" />
                        {cantSel > 0 && (
                          <span className="rounded-full bg-marca px-1.5 py-0.5 text-[10px] font-bold text-white tabular-nums">
                            {cantidad(String(cantSel))}
                          </span>
                        )}
                      </div>
                      <p className="line-clamp-2 text-xs font-semibold text-tinta leading-snug">{it.nombre}</p>
                      <div className="mt-auto flex w-full items-center justify-between pt-1.5 text-[11px]">
                        <span className="font-semibold text-marca tabular-nums">
                          {it.linea === "INSUMO" ? unidadCorta(it.unidad) : soles(it.precio)}
                        </span>
                        {it.disponible != null && (
                          <span className={it.disponible <= 0 ? "text-red-600 dark:text-red-400" : "text-tenue"}>
                            {cantidad(String(it.disponible))}
                          </span>
                        )}
                      </div>
                    </button>
                    {seleccionado && (
                      <div className="mt-2 flex items-center justify-between gap-1 border-t border-borde pt-1.5">
                        <button
                          type="button"
                          onClick={() => ajustarItem(it, -1)}
                          aria-label={`Restar ${it.nombre}`}
                          className="grid size-6 place-items-center rounded border border-borde bg-superficie text-tinta hover:border-marca"
                        >
                          <Minus className="size-3" />
                        </button>
                        <span className="text-xs font-semibold tabular-nums">{seleccionado.cantidad}</span>
                        <button
                          type="button"
                          onClick={() => ajustarItem(it, 1)}
                          aria-label={`Sumar ${it.nombre}`}
                          className="grid size-6 place-items-center rounded border border-borde bg-superficie text-tinta hover:border-marca"
                        >
                          <Plus className="size-3" />
                        </button>
                      </div>
                    )}
                  </div>
                );
              })
            )}
          </div>
        </section>

          <EditorIngredientes
            items={items}
            onCambio={setItems}
            mapa={mapa.data}
            mostrarBuscador={false}
            etiqueta={esCombo ? "Productos del combo" : "Ingredientes seleccionados"}
            ayuda={
              esCombo
                ? "Al vender el combo se descuenta el stock de cada producto."
                : linea === "BATIDO"
                  ? "Cantidades por batido (g, ml o scoop): se descuentan del inventario al venderlo."
                  : "Se consumen del inventario al registrar una producción."
            }
          />
          {items.length === 0 && <p className="-mt-2 text-xs text-amber-700 dark:text-amber-300">Toca productos del catálogo para agregar al menos uno.</p>}

          <div className="grid grid-cols-2 gap-3 rounded-lg bg-superficie-alt px-3 py-2.5 text-sm sm:grid-cols-3">
            {precioNormal != null && precioNormal > 0 && (
              <div>
                <p className="text-xs text-tenue">Precio normal</p>
                <div className="flex items-center gap-2">
                  <p className="font-semibold tabular-nums">{soles(precioNormal)}</p>
                  <button
                    type="button"
                    onClick={() => setPrecio(precioNormal.toFixed(2))}
                    className="text-[11px] font-medium text-marca hover:underline"
                  >
                    Usar
                  </button>
                </div>
                {Number(precio) > 0 && precioNormal > Number(precio) && (
                  <p className="text-xs text-emerald-700 dark:text-emerald-300">Ahorro {soles(precioNormal - Number(precio))}</p>
                )}
              </div>
            )}
            <div>
              <p className="text-xs text-tenue">{esPostre ? "Costo por unidad" : "Costo estimado"}</p>
              <p className="font-semibold tabular-nums">{costoUnidad != null ? soles(costoUnidad) : "—"}</p>
            </div>
            <div>
              <p className="text-xs text-tenue">Margen</p>
              <p className="font-semibold tabular-nums">{margen(Number(precio) || 0, costoUnidad) != null ? `${margen(Number(precio) || 0, costoUnidad)}%` : "—"}</p>
            </div>
          </div>

          {conReceta && (
            <Campo etiqueta="Preparación (pasos de la receta)">
              <textarea rows={3} maxLength={4000} value={preparacion} onChange={(e) => setPreparacion(e.target.value)} className={campo}
                placeholder={linea === "BATIDO" ? "1. Pesar los frutos secos.\n2. Licuar con leche fría 40s.\n3. Servir." : "1. Mezclar los ingredientes.\n2. …"} />
            </Campo>
          )}
          {esCombo && (
            <Campo etiqueta="Descripción (opcional)">
              <input maxLength={2000} value={descripcion} onChange={(e) => setDescripcion(e.target.value)} className={campo} placeholder="Ej.: Ideal para volumen" />
            </Campo>
          )}
      </FormularioAccion>
    </Modal>
  );
}

export function ListaIngredientes({ items, mapa }: { items: { variante_id: string; descripcion: string; cantidad: string }[]; mapa?: Map<string, InfoVariante> }) {
  return (
    <ul className="mt-3 space-y-1 text-sm">
      {items.map((c) => (
        <li key={c.variante_id} className="flex justify-between gap-2">
          <span className="truncate text-tinta">{c.descripcion}</span>
          <span className="shrink-0 tabular-nums text-tenue">{cantidad(c.cantidad)} {unidadCorta(mapa?.get(c.variante_id)?.unidad)}</span>
        </li>
      ))}
    </ul>
  );
}

/** Ficha de receta lista para imprimir y pegar en la barra de preparación. */
export function FichaReceta({ producto, mapa, onCerrar }: { producto: Producto; mapa?: Map<string, InfoVariante>; onCerrar: () => void }) {
  const v = producto.variantes[0];
  const items = (producto.linea === "POSTRE" ? v?.receta : v?.componentes) ?? [];
  return (
    <Modal titulo={`Receta · ${producto.nombre}`} onCerrar={onCerrar}>
      <div id="ficha-receta" className="space-y-4 text-sm">
        {producto.linea === "POSTRE" && <p className="text-tenue">Rinde {cantidad(producto.rendimiento)} unidades por tanda.</p>}
        <div>
          <p className="mb-1.5 text-xs font-semibold uppercase tracking-wider text-tenue">Ingredientes</p>
          <ListaIngredientes items={items} mapa={mapa} />
        </div>
        {producto.preparacion && (
          <div>
            <p className="mb-1.5 text-xs font-semibold uppercase tracking-wider text-tenue">Preparación</p>
            <p className="whitespace-pre-line leading-relaxed text-tinta">{producto.preparacion}</p>
          </div>
        )}
        <div className="flex justify-end gap-2 pt-2 ocultar-impresion">
          <Boton variante="secundario" onClick={onCerrar}>Cerrar</Boton>
          <Boton onClick={() => window.print()}><Printer className="size-4" /> Imprimir</Boton>
        </div>
      </div>
    </Modal>
  );
}
