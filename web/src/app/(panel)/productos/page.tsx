"use client";

import { Suspense, useState } from "react";
import { useSearchParams } from "next/navigation";
import { useQuery } from "@tanstack/react-query";
import { Building2, Package, Plus, Search } from "lucide-react";
import { api, ok } from "@/lib/api/cliente";
import type { components } from "@/lib/api/esquema";
import { usePaginado, useSucursal } from "@/lib/hooks";
import { tienePermiso } from "@/lib/sesion";
import { cantidad, soles } from "@/lib/formato";
import { PaginaAnimada, PestanasAnimadas } from "@/components/animacion";
import { ModalStockSucursales } from "@/components/modal-stock-sucursales";
import { Boton, Cargando, EsqueletoTabla, Encabezado, ImagenSegura, Insignia, Kpi, MensajeError, PaginacionCargarMas, Tarjeta, Vacio, estiloCampo, estiloTabla } from "@/components/ui";
import { InsigniaStock } from "../inventario/insignias";
import { EditarProducto, NuevoProducto } from "./acciones";
import { PestanaAtributos, PestanaCategorias, PestanaMarcas, PestanaSkus } from "./catalogos";

type EstadoStock = components["schemas"]["EstadoStock"];
type Variante = components["schemas"]["Variante"];
type Producto = components["schemas"]["Producto"];
type Pestana = "productos" | "categorias" | "marcas" | "atributos" | "skus";

function ProductosContenido() {
  const sp = useSearchParams();
  const qInicial = sp.get("q") ?? "";

  const { id, cabecera, sesion } = useSucursal();
  const puedeEditar = tienePermiso(sesion, "productos.editar");
  const gestionaCatalogo = tienePermiso(sesion, "catalogo.gestionar");

  const [pestana, setPestana] = useState<Pestana>("productos");
  const [nuevo, setNuevo] = useState(false);
  const [editando, setEditando] = useState<Producto | null>(null);
  const [stockProd, setStockProd] = useState<{ id: string; nombre: string } | null>(null);
  const [texto, setTexto] = useState(qInicial);
  const [busqueda, setBusqueda] = useState(qInicial);
  const [estado, setEstado] = useState<EstadoStock | "">("");
  const [categoriaId, setCategoriaId] = useState("");
  const [marcaId, setMarcaId] = useState("");
  const [procedencia, setProcedencia] = useState<"" | "NACIONAL" | "IMPORTADO">("");

  const kpis = useQuery({
    queryKey: ["productos-kpis", id],
    queryFn: () => ok(api.GET("/productos/kpis", { params: { header: cabecera } })),
  });
  const categorias = useQuery({ queryKey: ["categorias", "activas"], queryFn: () => ok(api.GET("/categorias", { params: { query: { activo: true } } })) });
  const marcas = useQuery({ queryKey: ["marcas", "activas"], queryFn: () => ok(api.GET("/marcas", { params: { query: { activo: true } } })) });

  const lista = usePaginado(["productos", id, busqueda, estado, categoriaId, marcaId, procedencia], (cursor) =>
    ok(api.GET("/productos", {
      params: {
        header: cabecera,
        query: {
          q: busqueda || undefined,
          estado_stock: estado || undefined,
          categoria_id: categoriaId || undefined,
          marca_id: marcaId || undefined,
          procedencia: procedencia || undefined,
          limit: 25,
          cursor,
        },
      },
    })),
  );

  const pestanas: { id: Pestana; etiqueta: string }[] = [
    { id: "productos", etiqueta: "Productos" },
    ...(gestionaCatalogo
      ? [
          { id: "categorias" as const, etiqueta: "Categorías" },
          { id: "marcas" as const, etiqueta: "Marcas" },
          { id: "atributos" as const, etiqueta: "Atributos" },
          { id: "skus" as const, etiqueta: "SKUs" },
        ]
      : []),
  ];

  return (
    <PaginaAnimada>
      <Encabezado
        titulo="Productos y catálogo"
        descripcion="Catálogo maestro, variantes, imágenes WebP y precios de la sucursal activa"
        acciones={tienePermiso(sesion, "productos.crear") && <Boton onClick={() => setNuevo(true)}><Plus className="size-4" /> Nuevo producto</Boton>}
      />

      <div className="mb-6 grid gap-4 sm:grid-cols-2 xl:grid-cols-4">
        <Kpi etiqueta="Total" valor={kpis.data?.total ?? "…"} detalle={kpis.data ? `${kpis.data.inactivos} inactivos` : undefined} />
        <Kpi etiqueta="Activos" valor={kpis.data?.activos ?? "…"} />
        <Kpi etiqueta="Stock bajo" valor={kpis.data?.stock_bajo ?? "…"} />
        <Kpi etiqueta="Sin stock" valor={kpis.data?.sin_stock ?? "…"} />
      </div>

      {pestanas.length > 1 && <PestanasAnimadas pestanas={pestanas} activa={pestana} onCambiar={setPestana} idGrupo="catalogo" />}

      {pestana === "categorias" && <PestanaCategorias />}
      {pestana === "marcas" && <PestanaMarcas />}
      {pestana === "atributos" && <PestanaAtributos />}
      {pestana === "skus" && <PestanaSkus />}

      {pestana === "productos" && (
        <Tarjeta>
          <form className="mb-5 flex flex-wrap items-end gap-3" onSubmit={(e) => { e.preventDefault(); setBusqueda(texto.trim()); }}>
            <label className="min-w-52 flex-1 space-y-1 text-xs text-tenue">Buscar
              <div className="relative">
                <Search className="pointer-events-none absolute left-3 top-1/2 size-4 -translate-y-1/2 text-tenue" aria-hidden />
                <input value={texto} onChange={(e) => setTexto(e.target.value)} placeholder="Nombre, código o código de barras" className={`${estiloCampo} block w-full pl-9`} />
              </div>
            </label>
            <label className="space-y-1 text-xs text-tenue">Categoría
              <select value={categoriaId} onChange={(e) => setCategoriaId(e.target.value)} className={`${estiloCampo} block`}>
                <option value="">Todas</option>
                {(categorias.data?.data ?? []).map((c) => <option key={c.id} value={c.id}>{c.nombre}</option>)}
              </select>
            </label>
            <label className="space-y-1 text-xs text-tenue">Marca
              <select value={marcaId} onChange={(e) => setMarcaId(e.target.value)} className={`${estiloCampo} block`}>
                <option value="">Todas</option>
                {(marcas.data?.data ?? []).map((m) => <option key={m.id} value={m.id}>{m.nombre}</option>)}
              </select>
            </label>
            <label className="space-y-1 text-xs text-tenue">Procedencia
              <select value={procedencia} onChange={(e) => setProcedencia(e.target.value as typeof procedencia)} className={`${estiloCampo} block`}>
                <option value="">Todas</option><option value="NACIONAL">Nacional</option><option value="IMPORTADO">Importado</option>
              </select>
            </label>
            <label className="space-y-1 text-xs text-tenue">Stock
              <select value={estado} onChange={(e) => setEstado(e.target.value as EstadoStock | "")} className={`${estiloCampo} block`}>
                <option value="">Todos</option><option value="OK">Con stock</option><option value="BAJO">Stock bajo</option><option value="SIN_STOCK">Sin stock</option>
              </select>
            </label>
            <Boton type="submit">Buscar</Boton>
          </form>

          {lista.isPending ? <EsqueletoTabla /> : lista.error ? <MensajeError error={lista.error} /> : lista.filas.length === 0 ? (
            busqueda || estado || categoriaId || marcaId || procedencia ? (
              <Vacio
                texto="No hay productos con esos filtros"
                accion={
                  <Boton variante="secundario" onClick={() => { setTexto(""); setBusqueda(""); setEstado(""); setCategoriaId(""); setMarcaId(""); setProcedencia(""); }}>
                    Limpiar filtros
                  </Boton>
                }
              />
            ) : (
              <Vacio
                icono={Package}
                titulo="Registra tu primer producto"
                texto="Crea tu catálogo con precios, variantes y stock por sucursal para empezar a vender."
                accion={tienePermiso(sesion, "productos.crear") && <Boton onClick={() => setNuevo(true)}><Plus className="size-4" /> Nuevo producto</Boton>}
              />
            )
          ) : (
            <div className={estiloTabla.contenedor}>
              <table className={estiloTabla.tabla}>
                <thead><tr>
                  <th className={estiloTabla.th}>Producto</th><th className={estiloTabla.th}>Categoría</th><th className={estiloTabla.th}>Variantes</th>
                  <th className={`${estiloTabla.th} text-right`}>Precio</th><th className={`${estiloTabla.th} text-right`}>Stock</th><th className={estiloTabla.th}>Estado</th>
                  <th className={estiloTabla.th}><span className="sr-only">Sucursales</span></th>
                </tr></thead>
                <tbody>
                  {lista.filas.map((p) => {
                    const principal: Variante | undefined = p.variantes.find((v) => v.es_principal) ?? p.variantes[0];
                    return (
                      <tr key={p.id} className={`${estiloTabla.fila} ${puedeEditar ? "cursor-pointer" : ""}`} onClick={() => puedeEditar && setEditando(p)}>
                        <td className={estiloTabla.td}>
                          <div className="flex items-center gap-3">
                            <ImagenSegura url={p.imagenes[0]?.url} alt={p.nombre} className="size-10" />
                            <div>
                              <p className="font-medium text-tinta">{p.nombre}</p>
                              <p className="text-xs text-tenue">{p.marca?.nombre ?? "Sin marca"}{p.procedencia && ` · ${p.procedencia === "NACIONAL" ? "Nacional" : "Importado"}`}{p.tipo !== "BIEN" && ` · ${p.tipo === "COMBO" ? "Combo" : "Servicio"}`}</p>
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
                        <td className={`${estiloTabla.td} text-right`}>
                          {tienePermiso(sesion, "inventario.ver") && (
                            <button
                              type="button"
                              onClick={(e) => {
                                e.stopPropagation();
                                setStockProd({ id: p.id, nombre: p.nombre });
                              }}
                              title="Ver y actualizar stock por sucursal"
                              aria-label={`Ver stock por sucursal de ${p.nombre}`}
                              className="inline-flex items-center gap-1 rounded-md border border-borde px-2 py-1 text-xs font-medium text-tenue hover:border-marca hover:text-marca"
                            >
                              <Building2 className="size-3.5" aria-hidden /> Sedes
                            </button>
                          )}
                        </td>
                      </tr>
                    );
                  })}
                </tbody>
              </table>
              <PaginacionCargarMas visible={lista.hasNextPage} cargando={lista.isFetchingNextPage} onClick={() => lista.fetchNextPage()} />
            </div>
          )}
        </Tarjeta>
      )}

      {nuevo && <NuevoProducto onCerrar={() => setNuevo(false)} />}
      {editando && (
        <EditarProducto
          key={editando.id}
          producto={editando}
          onCerrar={() => setEditando(null)}
          onVerStock={
            tienePermiso(sesion, "inventario.ver") && editando.tipo === "BIEN"
              ? () => {
                  const p = editando;
                  setEditando(null);
                  setStockProd({ id: p.id, nombre: p.nombre });
                }
              : undefined
          }
        />
      )}
      {stockProd && <ModalStockSucursales productoId={stockProd.id} nombreInicial={stockProd.nombre} onCerrar={() => setStockProd(null)} />}
    </PaginaAnimada>
  );
}

export default function PaginaProductos() {
  return (
    <Suspense fallback={<Cargando />}>
      <ProductosContenido />
    </Suspense>
  );
}
