"use client";

import { useState } from "react";
import { Building2, Pencil, Plus, Power, Wheat } from "lucide-react";
import { useSucursal } from "@/lib/hooks";
import { tienePermiso } from "@/lib/sesion";
import { cantidad } from "@/lib/formato";
import { PaginaAnimada } from "@/components/animacion";
import { Boton, Encabezado, EsqueletoTabla, ImagenSegura, Insignia, MensajeError, Tarjeta, Vacio, estiloTabla } from "@/components/ui";
import { FormRegistroRapido, useAlternarActivo } from "@/components/registro-rapido";
import type { components } from "@/lib/api/esquema";
import { ModalStockSucursales } from "@/components/modal-stock-sucursales";
import { unidadCorta, useProductosDeLinea } from "@/components/recetas";


/**
 * Ingredientes de batidos y postres (frutos secos, leche, avena…). Se cuentan
 * en su unidad base y no se ofrecen en el POS. Las reposiciones entran por
 * Compras o ajustes de Inventario.
 */
export default function PaginaInsumos() {
  const { sesion } = useSucursal();
  const puede = (p: string) => tienePermiso(sesion, p);
  const insumos = useProductosDeLinea("INSUMO");
  const [nuevo, setNuevo] = useState(false);
  const [stockInsumo, setStockInsumo] = useState<{ id: string; nombre: string } | null>(null);
  const [editar, setEditar] = useState<components["schemas"]["Producto"] | null>(null);
  const alternar = useAlternarActivo();
  const verCostos = puede("productos.ver_costos");
  const verInventario = puede("inventario.ver");

  if (!puede("productos.ver")) {
    return <PaginaAnimada><Encabezado titulo="Insumos" /><Vacio texto="Tu rol no tiene acceso al catálogo" /></PaginaAnimada>;
  }

  return (
    <PaginaAnimada>
      <Encabezado
        titulo="Insumos"
        descripcion="Ingredientes de batidos y postres, en gramos, mililitros o scoops. No aparecen en el punto de venta."
        acciones={puede("productos.crear") && <Boton onClick={() => setNuevo(true)}><Plus className="size-4" /> Nuevo insumo</Boton>}
      />
      <Tarjeta>
        {insumos.isPending ? (
          <EsqueletoTabla />
        ) : insumos.error ? (
          <MensajeError error={insumos.error} />
        ) : insumos.data.data.length === 0 ? (
          <Vacio
            icono={Wheat}
            titulo="Registra tus insumos"
            texto="Por ejemplo: almendras en gramos, leche en ml o la proteína por scoop. Luego úsalos en las recetas."
            accion={puede("productos.crear") && <Boton onClick={() => setNuevo(true)}><Plus className="size-4" /> Nuevo insumo</Boton>}
          />
        ) : (
          <div className={estiloTabla.contenedor}>
            <table className={estiloTabla.tabla}>
              <thead>
                <tr>
                  <th className={estiloTabla.th}>Insumo</th>
                  <th className={estiloTabla.th}>Unidad</th>
                  <th className={`${estiloTabla.th} text-right`}>Disponible</th>
                  {verCostos && <th className={`${estiloTabla.th} text-right`}>Costo por unidad</th>}
                  <th className={estiloTabla.th}>Estado</th>
                  {verInventario && <th className={estiloTabla.th}><span className="sr-only">Sucursales</span></th>}
                </tr>
              </thead>
              <tbody>
                {insumos.data.data.map((p) => {
                  const v = p.variantes[0];
                  const estado = v?.stock?.estado;
                  return (
                    <tr key={p.id} className={estiloTabla.fila}>
                      <td className={`${estiloTabla.td} font-medium`}>
                        <span className="flex items-center gap-2.5">
                          <ImagenSegura url={p.imagenes[0]?.url} alt={p.nombre} className="size-9 shrink-0 rounded-md" />
                          <span className={p.activo ? "" : "text-tenue line-through"}>{p.nombre}</span>
                        </span>
                      </td>
                      <td className={estiloTabla.td}>{unidadCorta(p.unidad_medida)}</td>
                      <td className={`${estiloTabla.td} text-right tabular-nums`}>{cantidad(v?.stock?.disponible)} {unidadCorta(p.unidad_medida)}</td>
                      {verCostos && (
                        <td className={`${estiloTabla.td} text-right tabular-nums`}>
                          {v?.costo_referencial != null ? `S/ ${Number(v.costo_referencial).toFixed(4)}` : "—"}
                        </td>
                      )}
                      <td className={estiloTabla.td}>
                        <Insignia tono={estado === "SIN_STOCK" ? "rojo" : estado === "BAJO" ? "ambar" : "verde"}>
                          {estado === "SIN_STOCK" ? "Agotado" : estado === "BAJO" ? "Por reponer" : "Con stock"}
                        </Insignia>
                      </td>
                      {verInventario && (
                        <td className={`${estiloTabla.td} text-right whitespace-nowrap`}>
                          {puede("productos.editar") && (
                            <>
                              <button type="button" onClick={() => setEditar(p)} title="Editar nombre, costo, cantidad o foto" className="mr-1.5 inline-flex items-center gap-1 rounded-md border border-borde px-2 py-1 text-xs font-medium text-tenue hover:border-marca hover:text-marca">
                                <Pencil className="size-3.5" aria-hidden /> Editar
                              </button>
                              <button type="button" onClick={() => alternar.mutate(p)} title={p.activo ? "Desactivar" : "Activar"} className="mr-1.5 inline-flex items-center rounded-md border border-borde px-2 py-1 text-xs text-tenue hover:border-marca hover:text-marca">
                                <Power className="size-3.5" aria-hidden /><span className="sr-only">{p.activo ? "Desactivar" : "Activar"}</span>
                              </button>
                            </>
                          )}
                          <button
                            type="button"
                            onClick={() => setStockInsumo({ id: p.id, nombre: p.nombre })}
                            title="Ver y actualizar stock por sucursal"
                            className="inline-flex items-center gap-1 rounded-md border border-borde px-2 py-1 text-xs font-medium text-tenue hover:border-marca hover:text-marca"
                          >
                            <Building2 className="size-3.5" aria-hidden /> Sedes
                          </button>
                        </td>
                      )}
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        )}
      </Tarjeta>
      <p className="mt-3 text-xs text-tenue">
        Para corregir la cantidad usa «Editar» (se registra como conteo) o «Sedes» para varias sucursales. El costo por unidad se usa para estimar el costo de cada receta.
      </p>
      {nuevo && <FormRegistroRapido linea="INSUMO" onCerrar={() => setNuevo(false)} />}
      {editar && <FormRegistroRapido key={editar.id} linea="INSUMO" producto={editar} onCerrar={() => setEditar(null)} />}
      {stockInsumo && <ModalStockSucursales productoId={stockInsumo.id} nombreInicial={stockInsumo.nombre} onCerrar={() => setStockInsumo(null)} />}
    </PaginaAnimada>
  );
}

