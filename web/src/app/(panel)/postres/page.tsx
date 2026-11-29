"use client";

import { useState } from "react";
import { ChefHat, CookingPot, Pencil, Plus, Printer } from "lucide-react";
import { api, ok } from "@/lib/api/cliente";
import type { components } from "@/lib/api/esquema";
import { useAccion } from "@/lib/acciones";
import { usePaginado, useSucursal } from "@/lib/hooks";
import { tienePermiso } from "@/lib/sesion";
import { uuidv7 } from "@/lib/uuid";
import { cantidad, fechaHora, soles } from "@/lib/formato";
import { ContenedorLista, ItemLista, PaginaAnimada } from "@/components/animacion";
import { Campo, FormularioAccion, Modal, aCantidad, campo } from "@/components/formulario";
import { Boton, Encabezado, Esqueleto, EsqueletoTabla, Insignia, MensajeError, Tarjeta, Vacio, estiloTabla } from "@/components/ui";
import {
  FichaReceta,
  FormPreparado,
  ListaIngredientes,
  costoReceta,
  margen,
  unidadCorta,
  useMapaCatalogo,
  useProductosDeLinea,
  type InfoVariante,
} from "@/components/recetas";

type Producto = components["schemas"]["Producto"];

/**
 * Postres preparados por tanda (alfajores proteicos, carlota fit…): tienen
 * stock propio. Al registrar una producción se consumen los insumos de la
 * receta y se suman las unidades con su costo real.
 */
export default function PaginaPostres() {
  const { id, cabecera, sesion } = useSucursal();
  const puede = (p: string) => tienePermiso(sesion, p);
  const postres = useProductosDeLinea("POSTRE");
  const mapa = useMapaCatalogo();
  const [form, setForm] = useState<{ producto?: Producto } | null>(null);
  const [producir, setProducir] = useState<Producto | null>(null);
  const [receta, setReceta] = useState<Producto | null>(null);
  const historial = usePaginado(["producciones", id], (cursor) =>
    ok(api.GET("/producciones", { params: { header: cabecera, query: { limit: 20, cursor } } })),
    puede("inventario.ver"),
  );

  if (!puede("productos.ver")) {
    return <PaginaAnimada><Encabezado titulo="Postres" /><Vacio texto="Tu rol no tiene acceso al catálogo" /></PaginaAnimada>;
  }

  return (
    <PaginaAnimada>
      <Encabezado
        titulo="Postres"
        descripcion="Recetas por tanda: registra lo que preparas y el stock de insumos y postres se actualiza solo"
        acciones={puede("productos.crear") && <Boton onClick={() => setForm({})}><Plus className="size-4" /> Nuevo postre</Boton>}
      />

      {postres.isPending ? (
        <div className="grid gap-4 sm:grid-cols-2 xl:grid-cols-3">{[0, 1, 2].map((i) => <Esqueleto key={i} className="h-56 rounded-xl" />)}</div>
      ) : postres.error ? (
        <MensajeError error={postres.error} />
      ) : postres.data.data.length === 0 ? (
        <Tarjeta>
          <Vacio
            icono={ChefHat}
            titulo="Registra tu primer postre"
            texto="Define su receta por tanda (por ejemplo 12 alfajores) con los insumos que usa. Luego registra cada producción."
            accion={puede("productos.crear") && <Boton onClick={() => setForm({})}><Plus className="size-4" /> Nuevo postre</Boton>}
          />
        </Tarjeta>
      ) : (
        <ContenedorLista className="grid gap-4 sm:grid-cols-2 xl:grid-cols-3">
          {postres.data.data.map((p) => {
            const v = p.variantes[0];
            const items = v?.receta ?? [];
            const precio = Number(v?.precio_sucursal ?? v?.precio_venta ?? 0);
            const tanda = costoReceta(items, mapa.data);
            const porUnidad = tanda != null ? tanda / Number(p.rendimiento ?? 1) : null;
            const m = margen(precio, porUnidad);
            const stock = Number(v?.stock?.disponible ?? 0);
            return (
              <ItemLista key={p.id}>
                <Tarjeta className="flex h-full flex-col p-5">
                  <div className="flex items-start justify-between gap-2">
                    <div className="min-w-0">
                      <h3 className="truncate font-semibold text-tinta">{p.nombre}</h3>
                      <p className="text-xs text-tenue">Receta para {cantidad(p.rendimiento)} unidades</p>
                    </div>
                    <Insignia tono={!p.activo ? "gris" : stock <= 0 ? "rojo" : stock < 5 ? "ambar" : "verde"}>
                      {!p.activo ? "Inactivo" : `${cantidad(v?.stock?.disponible)} en stock`}
                    </Insignia>
                  </div>
                  {items.length === 0 ? (
                    <p className="mt-3 text-sm text-amber-700 dark:text-amber-300">Sin receta: edítalo y agrega sus ingredientes.</p>
                  ) : (
                    <ListaIngredientes items={items} mapa={mapa.data} />
                  )}
                  <div className="mt-auto space-y-3 border-t border-borde pt-3">
                    <div className="flex items-end justify-between gap-2">
                      <div>
                        <p className="text-xl font-semibold tabular-nums text-marca">{soles(precio)}</p>
                        {porUnidad != null && <p className="text-xs text-tenue">Costo {soles(porUnidad)} c/u{m != null && ` · margen ${m}%`}</p>}
                      </div>
                      <div className="flex gap-1.5">
                        <Boton variante="secundario" onClick={() => setReceta(p)} title="Ver e imprimir la receta"><Printer className="size-4" /></Boton>
                        {puede("productos.editar") && (
                          <Boton variante="secundario" onClick={() => setForm({ producto: p })} title="Editar"><Pencil className="size-4" /></Boton>
                        )}
                      </div>
                    </div>
                    {puede("inventario.ajustar") && (
                      <Boton className="w-full" disabled={items.length === 0} onClick={() => setProducir(p)}>
                        <CookingPot className="size-4" /> Registrar producción
                      </Boton>
                    )}
                  </div>
                </Tarjeta>
              </ItemLista>
            );
          })}
        </ContenedorLista>
      )}

      {puede("inventario.ver") && (
        <Tarjeta titulo="Producciones recientes" className="mt-6">
          {historial.isPending ? (
            <EsqueletoTabla filas={4} columnas={5} />
          ) : historial.error ? (
            <MensajeError error={historial.error} />
          ) : historial.filas.length === 0 ? (
            <Vacio icono={CookingPot} texto="Aún no se registran producciones en esta sucursal" />
          ) : (
            <div className={estiloTabla.contenedor}>
              <table className={estiloTabla.tabla}>
                <thead>
                  <tr>
                    <th className={estiloTabla.th}>Fecha</th>
                    <th className={estiloTabla.th}>Postre</th>
                    <th className={`${estiloTabla.th} text-right`}>Unidades</th>
                    <th className={`${estiloTabla.th} text-right`}>Costo c/u</th>
                    <th className={estiloTabla.th}>Registró</th>
                    <th className={estiloTabla.th}>Nota</th>
                  </tr>
                </thead>
                <tbody>
                  {historial.filas.map((x) => (
                    <tr key={x.id} className={estiloTabla.fila}>
                      <td className={estiloTabla.td}>{fechaHora(x.fecha)}</td>
                      <td className={estiloTabla.td}>{x.producto}</td>
                      <td className={`${estiloTabla.td} text-right tabular-nums`}>{cantidad(x.cantidad)}</td>
                      <td className={`${estiloTabla.td} text-right tabular-nums`}>{x.costo_unitario != null ? soles(x.costo_unitario) : "—"}</td>
                      <td className={estiloTabla.td}>{x.usuario}</td>
                      <td className={`${estiloTabla.td} text-tenue`}>{x.observacion ?? "—"}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
              {historial.hasNextPage && (
                <div className="flex justify-center p-4"><Boton variante="secundario" onClick={() => historial.fetchNextPage()}>Cargar más</Boton></div>
              )}
            </div>
          )}
        </Tarjeta>
      )}

      {form && <FormPreparado linea="POSTRE" producto={form.producto} onCerrar={() => setForm(null)} />}
      {producir && <RegistrarProduccion producto={producir} mapa={mapa.data} onCerrar={() => setProducir(null)} />}
      {receta && <FichaReceta producto={receta} mapa={mapa.data} onCerrar={() => setReceta(null)} />}
    </PaginaAnimada>
  );
}

function RegistrarProduccion({ producto, mapa, onCerrar }: { producto: Producto; mapa?: Map<string, InfoVariante>; onCerrar: () => void }) {
  const { cabecera } = useSucursal();
  const v = producto.variantes[0];
  const rendimiento = Number(producto.rendimiento ?? 1);
  const [unidades, setUnidades] = useState(String(rendimiento));
  const [nota, setNota] = useState("");
  const factor = (Number(unidades) || 0) / rendimiento;

  const accion = useAccion(
    () => ok(api.POST("/producciones", {
      params: { header: cabecera },
      body: { id: uuidv7(), variante_id: v.id, cantidad: aCantidad(unidades), observacion: nota.trim() || undefined },
    })),
    {
      invalidar: ["productos", "producciones", "stock", "pos-productos"],
      exito: (p) => `Producción registrada: ${cantidad(p.cantidad)} ${p.producto}`,
      alTerminar: onCerrar,
    },
  );

  return (
    <Modal titulo={`Producir ${producto.nombre}`} descripcion="Se descuentan los insumos de la receta y se suman las unidades al stock." onCerrar={onCerrar}>
      <FormularioAccion onEnviar={() => accion.mutate(undefined)} onCancelar={onCerrar} enviando={accion.isPending} error={accion.error} textoEnviar="Registrar producción">
        <Campo etiqueta="Unidades preparadas" ayuda={`La receta rinde ${cantidad(producto.rendimiento)} por tanda.`}>
          <input required inputMode="decimal" autoFocus value={unidades} onChange={(e) => setUnidades(e.target.value)} className={`${campo} w-32`} />
        </Campo>
        <div>
          <p className="mb-1.5 text-xs font-semibold uppercase tracking-wider text-tenue">Se consumirá</p>
          <ul className="divide-y divide-borde rounded-lg border border-borde text-sm">
            {(v.receta ?? []).map((c) => (
              <li key={c.variante_id} className="flex justify-between gap-2 px-3 py-2">
                <span className="truncate">{c.descripcion}</span>
                <span className="tabular-nums text-tenue">
                  {cantidad(String(Math.round(Number(c.cantidad) * factor * 1000) / 1000))} {unidadCorta(mapa?.get(c.variante_id)?.unidad)}
                </span>
              </li>
            ))}
          </ul>
        </div>
        <Campo etiqueta="Nota (opcional)">
          <input maxLength={300} value={nota} onChange={(e) => setNota(e.target.value)} className={campo} placeholder="Ej.: Tanda de la mañana" />
        </Campo>
      </FormularioAccion>
    </Modal>
  );
}
