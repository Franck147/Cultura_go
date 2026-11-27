"use client";

import { useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { ImageOff, Plus, Search } from "lucide-react";
import { EditarProducto, NuevoProducto } from "./acciones";
import { tienePermiso } from "@/lib/sesion";
import { api, ok } from "@/lib/api/cliente";
import type { components } from "@/lib/api/esquema";
import { usePaginado, useSucursal } from "@/lib/hooks";
import { cantidad, soles } from "@/lib/formato";
import { Boton, Cargando, Encabezado, Insignia, Kpi, MensajeError, Tarjeta, Vacio, estiloCampo, estiloTabla } from "@/components/ui";
import { InsigniaStock } from "../inventario/insignias";

type EstadoStock = components["schemas"]["EstadoStock"];
type Variante = components["schemas"]["Variante"];
type Producto = components["schemas"]["Producto"];

function Miniatura({ url }: { url?: string }) {
  const [rota, setRota] = useState(false);
  if (!url || rota) {
    return <div className="grid size-10 shrink-0 place-items-center rounded-md border border-borde bg-fondo"><ImageOff className="size-4 text-tenue" aria-hidden /></div>;
  }
  // Imágenes externas o de R2: <img> simple (next/image exigiría declarar cada dominio)
  // eslint-disable-next-line @next/next/no-img-element
  return <img src={url} alt="" onError={() => setRota(true)} className="size-10 shrink-0 rounded-md border border-borde object-cover" />;
}

export default function PaginaProductos() {
  const { id, cabecera, sesion } = useSucursal();
  const puedeEditar = tienePermiso(sesion, "productos.editar");
  const [nuevo, setNuevo] = useState(false);
  const [editando, setEditando] = useState<Producto | null>(null);
  const [texto, setTexto] = useState("");
  const [busqueda, setBusqueda] = useState("");
  const [estado, setEstado] = useState<EstadoStock | "">("");

  const kpis = useQuery({
    queryKey: ["productos-kpis", id],
    queryFn: () => ok(api.GET("/productos/kpis", { params: { header: cabecera } })),
  });
  const lista = usePaginado(["productos", id, busqueda, estado], (cursor) =>
    ok(api.GET("/productos", { params: { header: cabecera, query: { q: busqueda || undefined, estado_stock: estado || undefined, limit: 25, cursor } } })),
  );

  return (
    <>
      <Encabezado titulo="Productos" descripcion="Catálogo con precios y stock de la sucursal activa"
        acciones={tienePermiso(sesion, "productos.crear") && <Boton onClick={() => setNuevo(true)}><Plus className="size-4" /> Nuevo producto</Boton>} />
      <div className="mb-6 grid gap-4 sm:grid-cols-2 xl:grid-cols-4">
        <Kpi etiqueta="Total" valor={kpis.data?.total ?? "…"} detalle={kpis.data ? `${kpis.data.inactivos} inactivos` : undefined} />
        <Kpi etiqueta="Activos" valor={kpis.data?.activos ?? "…"} />
        <Kpi etiqueta="Stock bajo" valor={kpis.data?.stock_bajo ?? "…"} />
        <Kpi etiqueta="Sin stock" valor={kpis.data?.sin_stock ?? "…"} />
      </div>

      <Tarjeta>
        <form className="mb-5 flex flex-wrap items-end gap-3" onSubmit={(e) => { e.preventDefault(); setBusqueda(texto.trim()); }}>
          <label className="min-w-56 flex-1 space-y-1 text-xs text-tenue">Buscar
            <div className="relative">
              <Search className="pointer-events-none absolute left-3 top-1/2 size-4 -translate-y-1/2 text-tenue" aria-hidden />
              <input value={texto} onChange={(e) => setTexto(e.target.value)} placeholder="Nombre del producto (sin importar tildes)" className={`${estiloCampo} block w-full pl-9`} />
            </div>
          </label>
          <label className="space-y-1 text-xs text-tenue">Stock
            <select value={estado} onChange={(e) => setEstado(e.target.value as EstadoStock | "")} className={`${estiloCampo} block`}>
              <option value="">Todos</option><option value="OK">Con stock</option><option value="BAJO">Stock bajo</option><option value="SIN_STOCK">Sin stock</option>
            </select>
          </label>
          <Boton type="submit">Buscar</Boton>
        </form>

        {lista.isPending ? <Cargando /> : lista.error ? <MensajeError error={lista.error} /> : lista.filas.length === 0 ? <Vacio texto="No hay productos con esos filtros" /> : (
          <div className={estiloTabla.contenedor}>
            <table className={estiloTabla.tabla}>
              <thead><tr>
                <th className={estiloTabla.th}>Producto</th><th className={estiloTabla.th}>Categoría</th><th className={estiloTabla.th}>Variantes</th>
                <th className={`${estiloTabla.th} text-right`}>Precio</th><th className={`${estiloTabla.th} text-right`}>Stock</th><th className={estiloTabla.th}>Estado</th>
              </tr></thead>
              <tbody>
                {lista.filas.map((p) => {
                  const principal: Variante | undefined = p.variantes.find((v) => v.es_principal) ?? p.variantes[0];
                  return (
                    <tr key={p.id} className={`${estiloTabla.fila} ${puedeEditar ? "cursor-pointer" : ""}`} onClick={() => puedeEditar && setEditando(p)}>
                      <td className={estiloTabla.td}>
                        <div className="flex items-center gap-3">
                          <Miniatura url={p.imagenes[0]?.url} />
                          <div>
                            <p className="font-medium">{p.nombre}</p>
                            <p className="text-xs text-tenue">{p.marca?.nombre ?? "Sin marca"}{p.tipo !== "BIEN" && ` · ${p.tipo === "COMBO" ? "Combo" : "Servicio"}`}</p>
                          </div>
                        </div>
                      </td>
                      <td className={estiloTabla.td}>{p.categoria?.nombre ?? "—"}</td>
                      <td className={estiloTabla.td}>
                        {p.variantes.length > 1 ? (
                          <ul className="space-y-0.5 text-xs">
                            {p.variantes.map((v) => <li key={v.id}>{v.nombre ?? v.codigo} · {soles(v.precio_sucursal ?? v.precio_venta)} · {cantidad(v.stock?.disponible)} und.</li>)}
                          </ul>
                        ) : <span className="font-mono text-xs text-tenue">{principal?.codigo ?? "—"}</span>}
                      </td>
                      <td className={`${estiloTabla.td} text-right tabular-nums`}>{principal ? soles(principal.precio_sucursal ?? principal.precio_venta) : "—"}</td>
                      <td className={`${estiloTabla.td} text-right tabular-nums`}>{p.tipo === "SERVICIO" ? "—" : cantidad(principal?.stock?.disponible)}</td>
                      <td className={estiloTabla.td}>
                        {!p.activo ? <Insignia>Inactivo</Insignia> : p.tipo === "SERVICIO" ? <Insignia tono="azul">Servicio</Insignia> : <InsigniaStock estado={principal?.stock?.estado} />}
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
            {lista.hasNextPage && <div className="flex justify-center p-4"><Boton variante="secundario" onClick={() => lista.fetchNextPage()}>Cargar más</Boton></div>}
          </div>
        )}
      </Tarjeta>
      {nuevo && <NuevoProducto onCerrar={() => setNuevo(false)} />}
      {editando && <EditarProducto producto={editando} onCerrar={() => setEditando(null)} />}
    </>
  );
}
