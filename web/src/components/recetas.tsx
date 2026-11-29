"use client";

import { useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { Printer, Trash2 } from "lucide-react";
import { api, ok } from "@/lib/api/cliente";
import type { components } from "@/lib/api/esquema";
import { useAccion } from "@/lib/acciones";
import { useSucursal } from "@/lib/hooks";
import { cantidad, soles } from "@/lib/formato";
import { BuscadorProducto } from "./buscador-producto";
import { Boton, estiloCampo } from "./ui";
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
  nombre: string;
  unidad: string;
  precio: number;
  costo: number | null; // por unidad de la variante; null sin permiso de costos
  linea: Linea;
  tipo: Producto["tipo"];
};

/**
 * Catálogo completo indexado por variante: nombre, unidad, precio y costo de
 * referencia. Sirve para mostrar ingredientes con su unidad, estimar costos y
 * el «precio normal» de un combo. Recorre todas las páginas del listado.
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
          for (const v of p.variantes) {
            const nombre = v.nombre && v.nombre !== "Principal" ? `${p.nombre} · ${v.nombre}` : p.nombre;
            mapa.set(v.id, {
              nombre,
              unidad: p.unidad_medida,
              precio: Number(v.precio_sucursal ?? v.precio_venta),
              costo: v.costo_referencial != null ? Number(v.costo_referencial) : null,
              linea: p.linea ?? "GENERAL",
              tipo: p.tipo,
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

/** Lista editable de ingredientes/componentes con su unidad y costo parcial. */
export function EditorIngredientes({
  items,
  onCambio,
  mapa,
  etiqueta,
  ayuda,
}: {
  items: Ingrediente[];
  onCambio: (items: Ingrediente[]) => void;
  mapa?: Map<string, InfoVariante>;
  etiqueta: string;
  ayuda?: string;
}) {
  return (
    <Campo etiqueta={etiqueta} ayuda={ayuda}>
      <BuscadorProducto
        soloConSku
        placeholder="Buscar ingrediente o producto…"
        onElegir={(v) => {
          if (items.some((i) => i.varianteId === v.variante_id)) return;
          onCambio([...items, { varianteId: v.variante_id, descripcion: `${v.producto}${v.variante ? ` · ${v.variante}` : ""}`, cantidad: "1" }]);
        }}
      />
      {items.length > 0 && (
        <ul className="mt-2 divide-y divide-borde rounded-lg border border-borde">
          {items.map((it, i) => {
            const info = mapa?.get(it.varianteId);
            const parcial = info?.costo != null ? info.costo * Number(it.cantidad || 0) : null;
            return (
              <li key={it.varianteId} className="flex items-center gap-2 px-3 py-2 text-sm">
                <span className="min-w-0 flex-1 truncate">{it.descripcion}</span>
                <input
                  inputMode="decimal"
                  aria-label={`Cantidad de ${it.descripcion}`}
                  value={it.cantidad}
                  onChange={(e) => onCambio(items.map((x, j) => (j === i ? { ...x, cantidad: e.target.value } : x)))}
                  className={`${estiloCampo} w-20 shrink-0 py-1 text-right tabular-nums`}
                />
                <span className="w-12 text-xs text-tenue">{unidadCorta(info?.unidad)}</span>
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
 * Alta y edición de combos, batidos y postres (un producto de una variante).
 *  - COMBO / BATIDO: los componentes se descuentan del stock al vender.
 *  - POSTRE: receta por tanda (`rendimiento` unidades) que se consume al producir.
 */
export function FormPreparado({ linea, producto, onCerrar }: { linea: "COMBO" | Linea; producto?: Producto; onCerrar: () => void }) {
  const mapa = useMapaCatalogo();
  const v = producto?.variantes[0];
  const esPostre = linea === "POSTRE";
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

  const titulo = { COMBO: "combo", BATIDO: "batido", POSTRE: "postre", GENERAL: "producto", INSUMO: "insumo" }[linea];
  const costo = costoReceta(items, mapa.data);
  const costoUnidad = costo != null && esPostre ? costo / Math.max(Number(rendimiento) || 1, 0.001) : costo;
  const precioNormal = linea === "COMBO" && mapa.data
    ? items.reduce((s, it) => s + (mapa.data!.get(it.varianteId)?.precio ?? 0) * Number(it.cantidad || 0), 0)
    : null;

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
        linea: linea === "COMBO" ? "GENERAL" : linea,
        ...(conReceta && preparacion.trim() ? { preparacion: preparacion.trim() } : {}),
        ...(esPostre ? { rendimiento: aCantidad(rendimiento || "1") } : {}),
        variantes: [variante],
      },
    }));
  }, { invalidar: INVALIDAR, exito: (p) => `«${p.nombre}» guardado`, alTerminar: onCerrar });

  return (
    <Modal titulo={producto ? `Editar ${titulo}` : `Nuevo ${titulo}`} onCerrar={onCerrar} ancho="max-w-2xl">
      <FormularioAccion
        onEnviar={() => items.length > 0 && accion.mutate(undefined)}
        onCancelar={onCerrar}
        enviando={accion.isPending}
        error={accion.error}
        textoEnviar={producto ? "Guardar cambios" : `Crear ${titulo}`}
      >
        <div className="grid gap-4 sm:grid-cols-3">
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

        <EditorIngredientes
          items={items}
          onCambio={setItems}
          mapa={mapa.data}
          etiqueta={linea === "COMBO" ? "Productos del combo" : "Ingredientes"}
          ayuda={
            linea === "COMBO"
              ? "Al vender el combo se descuenta el stock de cada producto."
              : linea === "BATIDO"
                ? "Cantidades por batido (g, ml o scoop): se descuentan del inventario al venderlo."
                : "Se consumen del inventario al registrar una producción."
          }
        />
        {items.length === 0 && <p className="-mt-2 text-xs text-amber-700 dark:text-amber-300">Agrega al menos un {linea === "COMBO" ? "producto" : "ingrediente"}.</p>}

        <div className="grid grid-cols-2 gap-3 rounded-lg bg-superficie-alt px-3 py-2.5 text-sm sm:grid-cols-3">
          {precioNormal != null && precioNormal > 0 && (
            <div>
              <p className="text-xs text-tenue">Precio normal</p>
              <p className="font-semibold tabular-nums">{soles(precioNormal)}</p>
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
            <textarea rows={4} maxLength={4000} value={preparacion} onChange={(e) => setPreparacion(e.target.value)} className={campo}
              placeholder={linea === "BATIDO" ? "1. Pesar los frutos secos.\n2. Licuar con la leche fría 40 segundos.\n3. Servir en vaso de 16 oz." : "1. Mezclar la avena con la proteína.\n2. …"} />
          </Campo>
        )}
        {linea === "COMBO" && (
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
