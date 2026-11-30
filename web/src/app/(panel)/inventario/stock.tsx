"use client";

import { useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { Building2, Search } from "lucide-react";
import { api, ok } from "@/lib/api/cliente";
import type { components } from "@/lib/api/esquema";
import { usePaginado, useSucursal } from "@/lib/hooks";
import { tienePermiso } from "@/lib/sesion";
import { cantidad, fecha, soles } from "@/lib/formato";
import { ModalStockSucursales } from "@/components/modal-stock-sucursales";
import { Boton, EsqueletoTabla, ImagenSegura, Insignia, MensajeError, Tarjeta, Vacio, estiloCampo, estiloTabla } from "@/components/ui";
import { InsigniaStock } from "./insignias";

type EstadoStock = components["schemas"]["EstadoStock"];

export function PestanaStock() {
  const { id, cabecera, sesion } = useSucursal();
  const verCostos = tienePermiso(sesion, "productos.ver_costos");
  const puedeAjustar = tienePermiso(sesion, "inventario.ajustar");
  const [alcance, setAlcance] = useState<"SUCURSAL" | "TODAS">("SUCURSAL");
  const [soloConStock, setSoloConStock] = useState(false);
  const [texto, setTexto] = useState("");
  const [busqueda, setBusqueda] = useState("");
  const [estado, setEstado] = useState<EstadoStock | "">("");
  const [modalProducto, setModalProducto] = useState<{ id: string; nombre: string } | null>(null);

  const stock = usePaginado(["stock", id, busqueda, estado], (cursor) =>
    ok(api.GET("/inventario/stock", { params: { header: cabecera, query: { q: busqueda || undefined, estado_stock: estado || undefined, limit: 30, cursor } } })),
  );
  const stockGlobal = usePaginado(["stock-global", busqueda, estado, soloConStock], (cursor) =>
    ok(
      api.GET("/inventario/stock-global", {
        params: {
          query: {
            q: busqueda || undefined,
            estado_stock: estado || undefined,
            solo_con_stock: soloConStock || undefined,
            limit: 30,
            cursor,
          },
        },
        headers: { "X-Sin-Sucursal": "1" },
      }),
    ),
  );
  const lotes = useQuery({
    queryKey: ["lotes-por-vencer", id],
    queryFn: () => ok(api.GET("/inventario/lotes-por-vencer", { params: { header: cabecera } })),
  });

  const filasLocal = soloConStock ? stock.filas.filter((s) => Number(s.disponible) > 0) : stock.filas;

  return (
    <>
      <div className="grid gap-6 xl:grid-cols-3">
        <Tarjeta className="xl:col-span-2">
          <div className="mb-4 flex flex-wrap items-center justify-between gap-3">
            <div className="inline-flex rounded-lg border border-borde bg-superficie-alt p-1 text-xs font-medium">
              <button
                type="button"
                onClick={() => setAlcance("SUCURSAL")}
                className={`rounded-md px-3 py-1.5 transition-colors ${alcance === "SUCURSAL" ? "bg-marca text-white shadow-sm" : "text-tenue hover:text-tinta"}`}
              >
                Sucursal activa
              </button>
              <button
                type="button"
                onClick={() => setAlcance("TODAS")}
                className={`inline-flex items-center gap-1.5 rounded-md px-3 py-1.5 transition-colors ${alcance === "TODAS" ? "bg-marca text-white shadow-sm" : "text-tenue hover:text-tinta"}`}
              >
                <Building2 className="size-3.5" aria-hidden /> Todas las sucursales
              </button>
            </div>

            <label className="flex cursor-pointer items-center gap-2 text-xs font-medium text-tinta">
              <input
                type="checkbox"
                checked={soloConStock}
                onChange={(e) => setSoloConStock(e.target.checked)}
                className="size-4 accent-marca"
              />
              Solo con stock
            </label>
          </div>

          <form className="mb-5 flex flex-wrap items-end gap-3" onSubmit={(e) => { e.preventDefault(); setBusqueda(texto.trim()); }}>
            <label className="min-w-56 flex-1 space-y-1 text-xs text-tenue">Buscar
              <div className="relative">
                <Search className="pointer-events-none absolute left-3 top-1/2 size-4 -translate-y-1/2 text-tenue" aria-hidden />
                <input value={texto} onChange={(e) => setTexto(e.target.value)} placeholder="Producto, variante o SKU" className={`${estiloCampo} block w-full pl-9`} />
              </div>
            </label>
            <label className="space-y-1 text-xs text-tenue">Estado
              <select value={estado} onChange={(e) => setEstado(e.target.value as EstadoStock | "")} className={`${estiloCampo} block`}>
                <option value="">Todos</option><option value="OK">Con stock</option><option value="BAJO">Stock bajo</option><option value="SIN_STOCK">Sin stock</option>
              </select>
            </label>
            <Boton type="submit">Buscar</Boton>
          </form>

          {alcance === "TODAS" ? (
            stockGlobal.isPending ? (
              <EsqueletoTabla />
            ) : stockGlobal.error ? (
              <MensajeError error={stockGlobal.error} />
            ) : stockGlobal.filas.length === 0 ? (
              <Vacio texto="Sin resultados globales" />
            ) : (
              <div className={estiloTabla.contenedor}>
                <table className={estiloTabla.tabla}>
                  <thead>
                    <tr>
                      <th className={estiloTabla.th}>Producto</th>
                      <th className={estiloTabla.th}>SKU</th>
                      <th className={estiloTabla.th}>Stock por sucursal</th>
                      <th className={`${estiloTabla.th} text-right`}>Total</th>
                      {verCostos && <th className={`${estiloTabla.th} text-right`}>Valor total</th>}
                      <th className={estiloTabla.th}>Estado</th>
                      <th className={estiloTabla.th}><span className="sr-only">Acciones</span></th>
                    </tr>
                  </thead>
                  <tbody>
                    {stockGlobal.filas.map((item) => (
                      <tr
                        key={item.variante_id}
                        onClick={() => setModalProducto({ id: item.producto_id, nombre: item.producto })}
                        className={`${estiloTabla.fila} cursor-pointer`}
                      >
                        <td className={estiloTabla.td}>
                          <div className="flex items-center gap-2.5">
                            <ImagenSegura url={item.imagen_url} alt={item.producto} className="size-9 rounded-md" />
                            <div>
                              <p className="font-medium text-tinta">{item.producto}</p>
                              {item.variante && <p className="text-xs text-tenue">{item.variante}</p>}
                            </div>
                          </div>
                        </td>
                        <td className={`${estiloTabla.td} font-mono text-xs`}>{item.sku ?? "—"}</td>
                        <td className={estiloTabla.td}>
                          <div className="flex flex-wrap gap-1.5">
                            {item.por_sucursal.map((suc) => (
                              <span
                                key={suc.sucursal_id}
                                className="inline-flex items-center gap-1 rounded-md border border-borde bg-superficie-alt px-2 py-0.5 text-xs"
                              >
                                <span className="text-tenue">{suc.sucursal}:</span>
                                <strong className={suc.estado_stock === "SIN_STOCK" ? "text-red-600 dark:text-red-400" : suc.estado_stock === "BAJO" ? "text-amber-600 dark:text-amber-400" : "text-tinta"}>
                                  {cantidad(suc.disponible)}
                                </strong>
                              </span>
                            ))}
                          </div>
                        </td>
                        <td className={`${estiloTabla.td} text-right tabular-nums font-semibold`}>{cantidad(item.total_disponible)}</td>
                        {verCostos && <td className={`${estiloTabla.td} text-right tabular-nums`}>{soles(item.valor_total)}</td>}
                        <td className={estiloTabla.td}>
                          <Insignia tono={item.estado_global === "OK" ? "verde" : item.estado_global === "BAJO" ? "ambar" : "rojo"}>
                            {item.estado_global.toLowerCase()}
                          </Insignia>
                        </td>
                        <td className={`${estiloTabla.td} text-right`}>
                          <button
                            type="button"
                            onClick={(e) => {
                              e.stopPropagation();
                              setModalProducto({ id: item.producto_id, nombre: item.producto });
                            }}
                            title={puedeAjustar ? "Actualizar stock por sucursal" : "Ver stock por sucursal"}
                            className="inline-flex items-center gap-1 rounded-md border border-borde px-2 py-1 text-xs font-medium text-tenue hover:border-marca hover:text-marca"
                          >
                            <Building2 className="size-3.5" aria-hidden /> {puedeAjustar ? "Actualizar" : "Sedes"}
                          </button>
                        </td>
                      </tr>
                    ))}
                  </tbody>
                </table>
                {stockGlobal.hasNextPage && (
                  <div className="flex justify-center p-4">
                    <Boton variante="secundario" onClick={() => stockGlobal.fetchNextPage()}>Cargar más</Boton>
                  </div>
                )}
              </div>
            )
          ) : stock.isPending ? (
            <EsqueletoTabla />
          ) : stock.error ? (
            <MensajeError error={stock.error} />
          ) : filasLocal.length === 0 ? (
            <Vacio texto="Sin resultados" />
          ) : (
            <div className={estiloTabla.contenedor}>
              <table className={estiloTabla.tabla}>
                <thead><tr>
                  <th className={estiloTabla.th}>Producto</th><th className={estiloTabla.th}>SKU</th>
                  <th className={`${estiloTabla.th} text-right`}>Disponible</th><th className={`${estiloTabla.th} text-right`}>Mínimo</th>
                  {verCostos && <th className={`${estiloTabla.th} text-right`}>Costo prom.</th>}
                  <th className={estiloTabla.th}>Estado</th>
                  <th className={estiloTabla.th}><span className="sr-only">Acciones</span></th>
                </tr></thead>
                <tbody>
                  {filasLocal.map((s) => (
                    <tr
                      key={s.variante_id}
                      onClick={() => s.producto_id && setModalProducto({ id: s.producto_id, nombre: s.producto })}
                      className={`${estiloTabla.fila} ${s.producto_id ? "cursor-pointer" : ""}`}
                    >
                      <td className={estiloTabla.td}>
                        <p className="font-medium text-tinta">{s.producto}</p>
                        <p className="text-xs text-tenue">{s.variante ? `${s.variante} · ` : ""}{puedeAjustar ? "Clic para actualizar stock por sucursal" : "Clic para ver en todas las sucursales"}</p>
                      </td>
                      <td className={`${estiloTabla.td} font-mono text-xs`}>{s.sku ?? "—"}</td>
                      <td className={`${estiloTabla.td} text-right tabular-nums font-medium`}>{cantidad(s.disponible)}</td>
                      <td className={`${estiloTabla.td} text-right tabular-nums`}>{cantidad(s.stock_minimo)}</td>
                      {verCostos && <td className={`${estiloTabla.td} text-right tabular-nums`}>{soles(s.costo_promedio)}</td>}
                      <td className={estiloTabla.td}><InsigniaStock estado={s.estado_stock} /></td>
                      <td className={`${estiloTabla.td} text-right`}>
                        {s.producto_id && (
                          <button
                            type="button"
                            onClick={(e) => {
                              e.stopPropagation();
                              setModalProducto({ id: s.producto_id!, nombre: s.producto });
                            }}
                            title={puedeAjustar ? "Actualizar stock por sucursal" : "Ver stock por sucursal"}
                            className="inline-flex items-center gap-1 rounded-md border border-borde px-2 py-1 text-xs font-medium text-tenue hover:border-marca hover:text-marca"
                          >
                            <Building2 className="size-3.5" aria-hidden /> {puedeAjustar ? "Actualizar" : "Sedes"}
                          </button>
                        )}
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
              {stock.hasNextPage && <div className="flex justify-center p-4"><Boton variante="secundario" onClick={() => stock.fetchNextPage()}>Cargar más</Boton></div>}
            </div>
          )}
        </Tarjeta>

        <Tarjeta titulo="Lotes por vencer">
          {lotes.isPending ? <EsqueletoTabla /> : lotes.error ? <MensajeError error={lotes.error} /> : lotes.data.data.length === 0 ? <Vacio texto="Ningún lote por vencer" /> : (
            <ul className="space-y-3">
              {lotes.data.data.map((l) => (
                <li key={`${l.lote_id}`} className="text-sm">
                  <div className="flex items-center justify-between gap-2">
                    <p className="truncate font-medium">{l.nombre}</p>
                    <Insignia tono={l.estado === "VENCIDO" ? "rojo" : "ambar"}>{l.dias_restantes < 0 ? "Vencido" : `${l.dias_restantes} días`}</Insignia>
                  </div>
                  <p className="text-xs text-tenue">Lote {l.lote} · vence {fecha(l.fecha_vencimiento)} · {cantidad(l.cantidad)} und. base</p>
                </li>
              ))}
            </ul>
          )}
        </Tarjeta>
      </div>

      {modalProducto && (
        <ModalStockSucursales
          productoId={modalProducto.id}
          nombreInicial={modalProducto.nombre}
          onCerrar={() => setModalProducto(null)}
        />
      )}
    </>
  );
}
