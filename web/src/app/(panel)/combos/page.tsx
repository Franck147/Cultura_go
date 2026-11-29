"use client";

import { useState } from "react";
import { PackageOpen, Pencil, Plus } from "lucide-react";
import type { components } from "@/lib/api/esquema";
import { useSucursal } from "@/lib/hooks";
import { tienePermiso } from "@/lib/sesion";
import { cantidad, soles } from "@/lib/formato";
import { ContenedorLista, ItemLista, PaginaAnimada } from "@/components/animacion";
import { Boton, Encabezado, Esqueleto, Insignia, MensajeError, Tarjeta, Vacio } from "@/components/ui";
import { FormPreparado, useMapaCatalogo, useProductosDeLinea } from "@/components/recetas";

type Producto = components["schemas"]["Producto"];

/** Packs de productos de tienda (p. ej. creatina + proteína) a precio especial. */
export default function PaginaCombos() {
  const { sesion } = useSucursal();
  const puede = (p: string) => tienePermiso(sesion, p);
  const combos = useProductosDeLinea("GENERAL", "COMBO");
  const mapa = useMapaCatalogo();
  const [form, setForm] = useState<{ producto?: Producto } | null>(null);

  if (!puede("productos.ver")) {
    return <PaginaAnimada><Encabezado titulo="Combos" /><Vacio texto="Tu rol no tiene acceso al catálogo" /></PaginaAnimada>;
  }

  return (
    <PaginaAnimada>
      <Encabezado
        titulo="Combos"
        descripcion="Packs de productos a precio especial: al venderlos se descuenta el stock de cada producto"
        acciones={puede("productos.crear") && <Boton onClick={() => setForm({})}><Plus className="size-4" /> Nuevo combo</Boton>}
      />

      {combos.isPending ? (
        <div className="grid gap-4 sm:grid-cols-2 xl:grid-cols-3">{[0, 1, 2].map((i) => <Esqueleto key={i} className="h-48 rounded-xl" />)}</div>
      ) : combos.error ? (
        <MensajeError error={combos.error} />
      ) : combos.data.data.length === 0 ? (
        <Tarjeta>
          <Vacio
            icono={PackageOpen}
            titulo="Arma tu primer combo"
            texto="Junta productos (por ejemplo creatina + proteína) con un precio especial. El stock de cada uno se descuenta al vender."
            accion={puede("productos.crear") && <Boton onClick={() => setForm({})}><Plus className="size-4" /> Nuevo combo</Boton>}
          />
        </Tarjeta>
      ) : (
        <ContenedorLista className="grid gap-4 sm:grid-cols-2 xl:grid-cols-3">
          {combos.data.data.map((p) => {
            const v = p.variantes[0];
            const normal = (v?.componentes ?? []).reduce((s, c) => s + (mapa.data?.get(c.variante_id)?.precio ?? 0) * Number(c.cantidad), 0);
            const precio = Number(v?.precio_sucursal ?? v?.precio_venta ?? 0);
            const disponible = Number(v?.stock?.disponible ?? 0);
            return (
              <ItemLista key={p.id}>
                <Tarjeta className="flex h-full flex-col p-5">
                  <div className="flex items-start justify-between gap-2">
                    <div className="min-w-0">
                      <h3 className="truncate font-semibold text-tinta">{p.nombre}</h3>
                      {p.descripcion && <p className="mt-0.5 line-clamp-2 text-xs text-tenue">{p.descripcion}</p>}
                    </div>
                    {!p.activo ? <Insignia tono="gris">Inactivo</Insignia> : (
                      <Insignia tono={disponible <= 0 ? "rojo" : "verde"}>{disponible <= 0 ? "Sin stock" : `${cantidad(v?.stock?.disponible)} disp.`}</Insignia>
                    )}
                  </div>
                  <ul className="mt-3 space-y-1 text-sm">
                    {(v?.componentes ?? []).map((c) => (
                      <li key={c.variante_id} className="flex justify-between gap-2">
                        <span className="truncate text-tinta">{c.descripcion}</span>
                        <span className="shrink-0 tabular-nums text-tenue">× {cantidad(c.cantidad)}</span>
                      </li>
                    ))}
                  </ul>
                  <div className="mt-auto flex items-end justify-between gap-2 border-t border-borde pt-3">
                    <div>
                      <p className="text-xl font-semibold tabular-nums text-marca">{soles(precio)}</p>
                      {normal > precio && (
                        <p className="text-xs text-tenue">
                          <span className="line-through">{soles(normal)}</span>{" "}
                          <span className="font-medium text-emerald-700 dark:text-emerald-300">ahorra {soles(normal - precio)}</span>
                        </p>
                      )}
                    </div>
                    {puede("productos.editar") && (
                      <Boton variante="secundario" onClick={() => setForm({ producto: p })}><Pencil className="size-4" /> Editar</Boton>
                    )}
                  </div>
                </Tarjeta>
              </ItemLista>
            );
          })}
        </ContenedorLista>
      )}

      {form && <FormPreparado linea="COMBO" producto={form.producto} onCerrar={() => setForm(null)} />}
    </PaginaAnimada>
  );
}
