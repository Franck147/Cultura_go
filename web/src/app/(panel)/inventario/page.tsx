"use client";

import { useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { Search } from "lucide-react";
import { api, ok } from "@/lib/api/cliente";
import type { components } from "@/lib/api/esquema";
import { usePaginado, useSucursal } from "@/lib/hooks";
import { tienePermiso } from "@/lib/sesion";
import { cantidad, fecha, soles } from "@/lib/formato";
import { Boton, Cargando, Encabezado, Insignia, MensajeError, Tarjeta, Vacio, estiloCampo, estiloTabla } from "@/components/ui";
import { InsigniaStock } from "./insignias";

type EstadoStock = components["schemas"]["EstadoStock"];

export default function PaginaInventario() {
  const { id, cabecera, sesion } = useSucursal();
  const verCostos = tienePermiso(sesion, "productos.ver_costos");
  const [texto, setTexto] = useState("");
  const [busqueda, setBusqueda] = useState("");
  const [estado, setEstado] = useState<EstadoStock | "">("");

  const stock = usePaginado(["stock", id, busqueda, estado], (cursor) =>
    ok(api.GET("/inventario/stock", { params: { header: cabecera, query: { q: busqueda || undefined, estado_stock: estado || undefined, limit: 30, cursor } } })),
  );
  const lotes = useQuery({
    queryKey: ["lotes-por-vencer", id],
    queryFn: () => ok(api.GET("/inventario/lotes-por-vencer", { params: { header: cabecera } })),
  });

  return (
    <>
      <Encabezado titulo="Inventario" descripcion="Stock por variante en la sucursal activa (el saldo real sale del Kardex)" />
      <div className="grid gap-6 xl:grid-cols-3">
        <Tarjeta className="xl:col-span-2">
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
          {stock.isPending ? <Cargando /> : stock.error ? <MensajeError error={stock.error} /> : stock.filas.length === 0 ? <Vacio texto="Sin resultados" /> : (
            <div className={estiloTabla.contenedor}>
              <table className={estiloTabla.tabla}>
                <thead><tr>
                  <th className={estiloTabla.th}>Producto</th><th className={estiloTabla.th}>SKU</th>
                  <th className={`${estiloTabla.th} text-right`}>Disponible</th><th className={`${estiloTabla.th} text-right`}>Mínimo</th>
                  {verCostos && <th className={`${estiloTabla.th} text-right`}>Costo prom.</th>}
                  <th className={estiloTabla.th}>Estado</th>
                </tr></thead>
                <tbody>
                  {stock.filas.map((s) => (
                    <tr key={s.variante_id} className={estiloTabla.fila}>
                      <td className={estiloTabla.td}><p className="font-medium">{s.producto}</p>{s.variante && <p className="text-xs text-tenue">{s.variante}</p>}</td>
                      <td className={`${estiloTabla.td} font-mono text-xs`}>{s.sku ?? "—"}</td>
                      <td className={`${estiloTabla.td} text-right tabular-nums font-medium`}>{cantidad(s.disponible)}</td>
                      <td className={`${estiloTabla.td} text-right tabular-nums`}>{cantidad(s.stock_minimo)}</td>
                      {verCostos && <td className={`${estiloTabla.td} text-right tabular-nums`}>{soles(s.costo_promedio)}</td>}
                      <td className={estiloTabla.td}><InsigniaStock estado={s.estado_stock} /></td>
                    </tr>
                  ))}
                </tbody>
              </table>
              {stock.hasNextPage && <div className="flex justify-center p-4"><Boton variante="secundario" onClick={() => stock.fetchNextPage()}>Cargar más</Boton></div>}
            </div>
          )}
        </Tarjeta>

        <Tarjeta titulo="Lotes por vencer">
          {lotes.isPending ? <Cargando /> : lotes.error ? <MensajeError error={lotes.error} /> : lotes.data.data.length === 0 ? <Vacio texto="Ningún lote por vencer" /> : (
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
    </>
  );
}
