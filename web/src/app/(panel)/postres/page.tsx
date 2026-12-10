"use client";

import { useState } from "react";
import { Building2, ChefHat, Pencil, Plus, Power } from "lucide-react";
import type { components } from "@/lib/api/esquema";
import { useSucursal } from "@/lib/hooks";
import { tienePermiso } from "@/lib/sesion";
import { cantidad, soles } from "@/lib/formato";
import { ContenedorLista, ItemLista, PaginaAnimada } from "@/components/animacion";
import { Boton, Encabezado, Esqueleto, ImagenSegura, Insignia, MensajeError, Tarjeta, Vacio } from "@/components/ui";
import { ModalStockSucursales } from "@/components/modal-stock-sucursales";
import { margen, useProductosDeLinea } from "@/components/recetas";
import { FormRegistroRapido, useAlternarActivo } from "@/components/registro-rapido";

type Producto = components["schemas"]["Producto"];

/**
 * Postres listos para vender (alfajores proteicos, carlota fit…): son productos
 * con stock propio en cada sucursal. Se administran aquí para tenerlos a mano;
 * el stock se repone con compras, ajustes o transferencias de Inventario.
 */
export default function PaginaPostres() {
  const { sesion } = useSucursal();
  const puede = (p: string) => tienePermiso(sesion, p);
  const postres = useProductosDeLinea("POSTRE");
  const [nuevo, setNuevo] = useState(false);
  const [editar, setEditar] = useState<Producto | null>(null);
  const alternar = useAlternarActivo();
  const [sedes, setSedes] = useState<Producto | null>(null);

  if (!puede("productos.ver")) {
    return <PaginaAnimada><Encabezado titulo="Postres" /><Vacio texto="Tu rol no tiene acceso al catálogo" /></PaginaAnimada>;
  }

  const botonNuevo = puede("productos.crear") && <Boton onClick={() => setNuevo(true)}><Plus className="size-4" /> Nuevo postre</Boton>;

  return (
    <PaginaAnimada>
      <Encabezado
        titulo="Postres"
        descripcion="Postres listos para vender, con stock propio en cada sucursal"
        acciones={botonNuevo}
      />

      {postres.isPending ? (
        <div className="grid gap-4 sm:grid-cols-2 xl:grid-cols-3">{[0, 1, 2].map((i) => <Esqueleto key={i} className="h-44 rounded-xl" />)}</div>
      ) : postres.error ? (
        <MensajeError error={postres.error} />
      ) : postres.data.data.length === 0 ? (
        <Tarjeta>
          <Vacio
            icono={ChefHat}
            titulo="Registra tu primer postre"
            texto="Solo nombre, precio, cantidad y foto (ej.: Alfajor proteico 200 g). Luego aparece en Vender, en el filtro Postres."
            accion={botonNuevo}
          />
        </Tarjeta>
      ) : (
        <ContenedorLista className="grid gap-4 sm:grid-cols-2 xl:grid-cols-3">
          {postres.data.data.map((p) => {
            const v = p.variantes[0];
            const precio = Number(v?.precio_sucursal ?? v?.precio_venta ?? 0);
            const costo = v?.costo_referencial != null ? Number(v.costo_referencial) : null;
            const m = margen(precio, costo);
            const stock = Number(v?.stock?.disponible ?? 0);
            return (
              <ItemLista key={p.id}>
                <Tarjeta className="flex h-full flex-col p-5">
                  <div className="flex items-start gap-3">
                    <ImagenSegura url={p.imagenes[0]?.url} alt={p.nombre} className="size-14 shrink-0 rounded-lg" />
                    <div className="min-w-0 flex-1">
                      <h3 className="truncate font-semibold text-tinta">{p.nombre}</h3>
                      {p.descripcion && <p className="mt-0.5 line-clamp-2 text-xs text-tenue">{p.descripcion}</p>}
                    </div>
                    <Insignia tono={!p.activo ? "gris" : stock <= 0 ? "rojo" : stock < 5 ? "ambar" : "verde"}>
                      {!p.activo ? "Inactivo" : stock <= 0 ? "Sin stock" : `${cantidad(v?.stock?.disponible)} en stock`}
                    </Insignia>
                  </div>
                  <div className="mt-auto flex items-end justify-between gap-2 border-t border-borde pt-3">
                    <div>
                      <p className="text-xl font-semibold tabular-nums text-marca">{soles(precio)}</p>
                      {costo != null && costo > 0 && (
                        <p className="text-xs text-tenue">Costo {soles(costo)}{m != null && ` · margen ${m}%`}</p>
                      )}
                    </div>
                    <div className="flex gap-1.5">
                      <Boton variante="secundario" onClick={() => setSedes(p)} title="Ver y actualizar stock por sucursal">
                        <Building2 className="size-4" /> Sedes
                      </Boton>
                      {puede("productos.editar") && (
                        <>
                          <Boton variante="secundario" onClick={() => setEditar(p)} title="Editar nombre, precio, cantidad o foto"><Pencil className="size-4" /></Boton>
                          <Boton variante="secundario" onClick={() => alternar.mutate(p)} disabled={alternar.isPending} title={p.activo ? "Desactivar (deja de venderse)" : "Activar"}>
                            <Power className="size-4" />
                          </Boton>
                        </>
                      )}
                    </div>
                  </div>
                </Tarjeta>
              </ItemLista>
            );
          })}
        </ContenedorLista>
      )}

      {nuevo && <FormRegistroRapido linea="POSTRE" onCerrar={() => setNuevo(false)} />}
      {editar && <FormRegistroRapido key={editar.id} linea="POSTRE" producto={editar} onCerrar={() => setEditar(null)} />}
      {sedes && <ModalStockSucursales productoId={sedes.id} nombreInicial={sedes.nombre} onCerrar={() => setSedes(null)} />}
    </PaginaAnimada>
  );
}
