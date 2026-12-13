"use client";

import { useState } from "react";
import { ImagePlus, Trash2 } from "lucide-react";
import { api, ok, subirArchivo } from "@/lib/api/cliente";
import type { components } from "@/lib/api/esquema";
import { useAccion } from "@/lib/acciones";
import { useSucursal } from "@/lib/hooks";
import { tienePermiso } from "@/lib/sesion";
import { uuidv7 } from "@/lib/uuid";
import { Campo, FormularioAccion, Modal, aCantidad, aDinero, campo } from "@/components/formulario";
import { reducirImagen } from "@/lib/reducir-imagen";
import { ImagenSegura } from "@/components/ui";

type Producto = components["schemas"]["Producto"];
export type LineaRapida = "POSTRE" | "INSUMO";

const UNIDADES_INSUMO = [
  { codigo: "UND", texto: "Unidades" },
  { codigo: "G", texto: "Gramos (g)" },
  { codigo: "ML", texto: "Mililitros (ml)" },
  { codigo: "SRV", texto: "Scoops" },
  { codigo: "KG", texto: "Kilogramos (kg)" },
  { codigo: "L", texto: "Litros (L)" },
];

const TEXTOS: Record<LineaRapida, { nuevo: string; editar: string; ejemplo: string; precio: string; ayudaPrecio: string }> = {
  POSTRE: {
    nuevo: "Nuevo postre",
    editar: "Editar postre",
    ejemplo: "Ej.: Alfajor proteico 200 g",
    precio: "Precio de venta (S/)",
    ayudaPrecio: "Lo que paga el cliente",
  },
  INSUMO: {
    nuevo: "Nuevo insumo",
    editar: "Editar insumo",
    ejemplo: "Ej.: Avena 1 kg",
    precio: "Costo por unidad (S/)",
    ayudaPrecio: "Opcional: sirve para calcular el costo de las recetas",
  },
};

/**
 * Registro en un solo paso para cosas sencillas (postres, insumos): nombre,
 * precio, cantidad en la sucursal activa e imagen. Al editar, la cantidad se
 * corrige con un conteo físico para que el Kardex quede trazado.
 */
export function FormRegistroRapido({ linea, producto, onCerrar }: { linea: LineaRapida; producto?: Producto; onCerrar: () => void }) {
  const { id: sucursalId, sesion } = useSucursal();
  const puedeAjustar = tienePermiso(sesion, "inventario.ajustar");
  const t = TEXTOS[linea];
  const v = producto?.variantes[0];
  const esPostre = linea === "POSTRE";
  const stockActual = v?.stock?.disponible != null ? String(Number(v.stock.disponible)) : "";
  const precioActual = esPostre ? v?.precio_venta : v?.costo_referencial;

  const [nombre, setNombre] = useState(producto?.nombre ?? "");
  const [unidad, setUnidad] = useState(producto?.unidad_medida ?? "UND");
  const [precio, setPrecio] = useState(precioActual != null ? String(Number(precioActual)) : "");
  const [stock, setStock] = useState(stockActual);
  const [imagen, setImagen] = useState<File | null>(null);
  const [vistaPrevia, setVistaPrevia] = useState<string | null>(null);

  function elegirImagen(f: File | null) {
    setImagen(f);
    setVistaPrevia((prev) => {
      if (prev) URL.revokeObjectURL(prev);
      return f ? URL.createObjectURL(f) : null;
    });
  }

  async function guardar(): Promise<Producto> {
    const precioNum = Number(precio) || 0;
    let p: Producto;
    if (producto && v) {
      p = await ok(api.PATCH("/productos/{id}", {
        params: { path: { id: producto.id } },
        body: {
          nombre: nombre.trim(),
          variantes: [{
            id: v.id,
            precio_venta: esPostre ? aDinero(String(precioNum)) : v.precio_venta,
            ...(esPostre ? {} : { costo_referencial: precioNum.toFixed(6) }),
          }],
        },
      }));
      // Corrige la cantidad con un conteo físico solo si cambió
      if (puedeAjustar && v.sku_id && stock.trim() !== "" && Number(stock) !== Number(stockActual || 0)) {
        await ok(api.POST("/inventario/ajustes", {
          params: { header: { "X-Sucursal-Id": sucursalId } },
          body: {
            id: uuidv7(),
            tipo: "CONTEO_FISICO",
            motivo: `Actualización desde ${esPostre ? "Postres" : "Insumos"}`,
            aplicar: true,
            detalles: [{ sku_id: v.sku_id, cantidad_fisica: aCantidad(stock) }],
          },
        }));
      }
    } else {
      p = await ok(api.POST("/productos", {
        body: {
          nombre: nombre.trim(),
          tipo: "BIEN",
          linea,
          unidad_medida: esPostre ? "UND" : unidad,
          variantes: [{
            precio_venta: esPostre ? aDinero(String(precioNum)) : "0.00",
            ...(esPostre ? {} : { costo_referencial: precioNum.toFixed(6) }),
            inventario_inicial: Number(stock) > 0 && sucursalId
              ? [{ sucursal_id: sucursalId, cantidad: aCantidad(stock), ...(esPostre ? {} : { costo_unitario: precioNum.toFixed(6) }) }]
              : undefined,
          }],
        },
      }));
    }
    if (imagen) {
      const fd = new FormData();
      fd.append("archivo", await reducirImagen(imagen));
      fd.append("orden", String(Math.min(5, (producto?.imagenes.length ?? 0) + 1)));
      await subirArchivo(`/productos/${p.id}/imagenes`, fd);
    }
    return p;
  }

  const accion = useAccion(guardar, {
    invalidar: ["productos", "stock"],
    exito: (p) => (producto ? `«${p.nombre}» actualizado` : `«${p.nombre}» registrado`),
    alTerminar: onCerrar,
  });

  const imagenActual = producto?.imagenes[0]?.url;

  return (
    <Modal titulo={producto ? t.editar : t.nuevo} descripcion="Solo lo necesario: nombre, precio, cantidad y foto." onCerrar={onCerrar}>
      <FormularioAccion
        onEnviar={() => accion.mutate(undefined)}
        onCancelar={onCerrar}
        enviando={accion.isPending}
        error={accion.error}
        textoEnviar={producto ? "Guardar cambios" : "Registrar"}
      >
        <div className="flex gap-4">
          <label className="group relative grid size-24 shrink-0 cursor-pointer place-items-center overflow-hidden rounded-xl border-2 border-dashed border-borde bg-superficie-alt text-tenue hover:border-marca hover:text-marca">
            {vistaPrevia ? (
              // eslint-disable-next-line @next/next/no-img-element
              <img src={vistaPrevia} alt="" className="size-full object-cover" />
            ) : imagenActual ? (
              <ImagenSegura url={imagenActual} alt={nombre} className="size-full" />
            ) : (
              <span className="flex flex-col items-center gap-1 text-xs"><ImagePlus className="size-6" /> Foto</span>
            )}
            <input type="file" accept="image/*" className="sr-only" onChange={(e) => elegirImagen(e.target.files?.[0] ?? null)} />
          </label>
          <div className="min-w-0 flex-1 space-y-3">
            <Campo etiqueta="Nombre">
              <input required minLength={2} maxLength={150} autoFocus value={nombre} onChange={(e) => setNombre(e.target.value)} className={campo} placeholder={t.ejemplo} />
            </Campo>
            {imagen && (
              <button type="button" onClick={() => elegirImagen(null)} className="inline-flex items-center gap-1 text-xs text-red-700 hover:underline dark:text-red-400">
                <Trash2 className="size-3.5" /> Quitar foto nueva
              </button>
            )}
          </div>
        </div>
        <div className="grid gap-4 sm:grid-cols-2">
          <Campo etiqueta={t.precio} ayuda={t.ayudaPrecio}>
            <input required={esPostre} inputMode="decimal" value={precio} onChange={(e) => setPrecio(e.target.value)} className={campo} placeholder="0.00" />
          </Campo>
          <Campo
            etiqueta="Cantidad en esta sucursal"
            ayuda={producto && !puedeAjustar ? "Tu rol no puede corregir el stock" : producto ? "Si cambias el número se registra un conteo" : "Con lo que empiezas hoy"}
          >
            <input inputMode="decimal" disabled={!!producto && !puedeAjustar} value={stock} onChange={(e) => setStock(e.target.value)} className={campo} placeholder="0" />
          </Campo>
        </div>
        {!esPostre && !producto && (
          <Campo etiqueta="Se cuenta en">
            <select value={unidad} onChange={(e) => setUnidad(e.target.value)} className={campo}>
              {UNIDADES_INSUMO.map((u) => <option key={u.codigo} value={u.codigo}>{u.texto}</option>)}
            </select>
          </Campo>
        )}
      </FormularioAccion>
    </Modal>
  );
}

/** Desactiva (o reactiva) un postre o insumo: deja de ofrecerse sin perder su historial. */
export function useAlternarActivo() {
  return useAccion(
    (p: Producto) => ok(api.PATCH("/productos/{id}", { params: { path: { id: p.id } }, body: { activo: !p.activo } })),
    { invalidar: ["productos", "stock"], exito: (p) => (p.activo ? `«${p.nombre}» activado` : `«${p.nombre}» desactivado`) },
  );
}
