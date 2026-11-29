"use client";

import { useState } from "react";
import { CupSoda, Pencil, Plus, Printer } from "lucide-react";
import type { components } from "@/lib/api/esquema";
import { useSucursal } from "@/lib/hooks";
import { tienePermiso } from "@/lib/sesion";
import { cantidad, soles } from "@/lib/formato";
import { ContenedorLista, ItemLista, PaginaAnimada } from "@/components/animacion";
import { Boton, Encabezado, Esqueleto, Insignia, MensajeError, Tarjeta, Vacio } from "@/components/ui";
import { FichaReceta, FormPreparado, ListaIngredientes, costoReceta, margen, useMapaCatalogo, useProductosDeLinea } from "@/components/recetas";

type Producto = components["schemas"]["Producto"];

/**
 * Batidos preparados al momento: cada uno tiene su receta (g de frutos secos,
 * ml de leche, scoops…) que se descuenta del inventario al venderlo.
 */
export default function PaginaBatidos() {
  const { sesion } = useSucursal();
  const puede = (p: string) => tienePermiso(sesion, p);
  const batidos = useProductosDeLinea("BATIDO");
  const mapa = useMapaCatalogo();
  const [form, setForm] = useState<{ producto?: Producto } | null>(null);
  const [receta, setReceta] = useState<Producto | null>(null);

  if (!puede("productos.ver")) {
    return <PaginaAnimada><Encabezado titulo="Batidos" /><Vacio texto="Tu rol no tiene acceso al catálogo" /></PaginaAnimada>;
  }

  return (
    <PaginaAnimada>
      <Encabezado
        titulo="Batidos"
        descripcion="Recetas con cantidades exactas: al vender un batido se descuentan sus ingredientes del inventario"
        acciones={puede("productos.crear") && <Boton onClick={() => setForm({})}><Plus className="size-4" /> Nuevo batido</Boton>}
      />

      {batidos.isPending ? (
        <div className="grid gap-4 sm:grid-cols-2 xl:grid-cols-3">{[0, 1, 2].map((i) => <Esqueleto key={i} className="h-56 rounded-xl" />)}</div>
      ) : batidos.error ? (
        <MensajeError error={batidos.error} />
      ) : batidos.data.data.length === 0 ? (
        <Tarjeta>
          <Vacio
            icono={CupSoda}
            titulo="Crea la receta de tu primer batido"
            texto="Primero registra los insumos (frutos secos en gramos, leche en ml…) en Insumos; luego arma la receta con sus cantidades."
            accion={puede("productos.crear") && <Boton onClick={() => setForm({})}><Plus className="size-4" /> Nuevo batido</Boton>}
          />
        </Tarjeta>
      ) : (
        <ContenedorLista className="grid gap-4 sm:grid-cols-2 xl:grid-cols-3">
          {batidos.data.data.map((p) => {
            const v = p.variantes[0];
            const items = v?.componentes ?? [];
            const precio = Number(v?.precio_sucursal ?? v?.precio_venta ?? 0);
            const costo = costoReceta(items, mapa.data);
            const m = margen(precio, costo);
            const disponible = Number(v?.stock?.disponible ?? 0);
            return (
              <ItemLista key={p.id}>
                <Tarjeta className="flex h-full flex-col p-5">
                  <div className="flex items-start justify-between gap-2">
                    <h3 className="min-w-0 truncate font-semibold text-tinta">{p.nombre}</h3>
                    {!p.activo ? <Insignia tono="gris">Inactivo</Insignia> : (
                      <Insignia tono={disponible <= 0 ? "rojo" : disponible < 5 ? "ambar" : "verde"}>
                        {disponible <= 0 ? "Faltan insumos" : `Alcanza para ${cantidad(v?.stock?.disponible)}`}
                      </Insignia>
                    )}
                  </div>
                  <ListaIngredientes items={items} mapa={mapa.data} />
                  <div className="mt-auto flex items-end justify-between gap-2 border-t border-borde pt-3">
                    <div>
                      <p className="text-xl font-semibold tabular-nums text-marca">{soles(precio)}</p>
                      {costo != null && <p className="text-xs text-tenue">Costo {soles(costo)}{m != null && ` · margen ${m}%`}</p>}
                    </div>
                    <div className="flex gap-1.5">
                      <Boton variante="secundario" onClick={() => setReceta(p)} title="Ver e imprimir la receta"><Printer className="size-4" /></Boton>
                      {puede("productos.editar") && (
                        <Boton variante="secundario" onClick={() => setForm({ producto: p })}><Pencil className="size-4" /> Editar</Boton>
                      )}
                    </div>
                  </div>
                </Tarjeta>
              </ItemLista>
            );
          })}
        </ContenedorLista>
      )}

      {form && <FormPreparado linea="BATIDO" producto={form.producto} onCerrar={() => setForm(null)} />}
      {receta && <FichaReceta producto={receta} mapa={mapa.data} onCerrar={() => setReceta(null)} />}
    </PaginaAnimada>
  );
}
