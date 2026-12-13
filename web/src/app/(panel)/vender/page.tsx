"use client";

import { useEffect, useRef, useState } from "react";
import Link from "next/link";
import { useQuery, useQueryClient } from "@tanstack/react-query";
import {
  AlertTriangle,
  Barcode,
  CheckCircle2,
  Minus,
  Plus,
  Search,
  ShoppingBag,
  Trash2,
  UserCheck,
  UserPlus,
  X,
  Loader2,
} from "lucide-react";
import { api, ok, ErrorApi } from "@/lib/api/cliente";
import type { components } from "@/lib/api/esquema";
import { usePaginado, useSucursal } from "@/lib/hooks";
import { tienePermiso } from "@/lib/sesion";
import { cantidad, soles } from "@/lib/formato";
import { uuidv7 } from "@/lib/uuid";
import { avisar } from "@/lib/avisos";
import { invalidarRelacionadas } from "@/lib/acciones";
import { PaginaAnimada } from "@/components/animacion";
import { Campo, FormularioAccion, Modal, campo } from "@/components/formulario";
import { AccionesTicket, TicketImpresion, useAnchoTicket } from "@/components/ticket-impresion";
import { Boton, Cargando, Encabezado, ImagenSegura, Insignia, PaginacionCargarMas, Tarjeta, Vacio, estiloCampo } from "@/components/ui";
import { CobroModal, type ItemCarrito } from "./cobro-modal";
import { centimosLinea, limiteStock, totalCentimos } from "./carrito";

type Producto = components["schemas"]["Producto"];
type Variante = components["schemas"]["Variante"];
type Cliente = components["schemas"]["Cliente"];
type Venta = components["schemas"]["Venta"];

export default function PaginaVender() {
  const { id } = useSucursal();
  return <VenderContenido key={id} />;
}

function VenderContenido() {
  const qc = useQueryClient();
  const { id: sucursalId, cabecera, sesion } = useSucursal();
  const puede = (p: string) => tienePermiso(sesion, p);
  const usarCorto = sesion ? false : false;

  const [busqueda, setBusqueda] = useState("");
  const [debounced, setDebounced] = useState("");
  const [categoriaId, setCategoriaId] = useState("");
  // Accesos directos a lo preparado (batidos, postres) fuera del catálogo general
  const [linea, setLinea] = useState<"" | "BATIDO" | "POSTRE">("");
  const [carrito, setCarrito] = useState<ItemCarrito[]>([]);
  const [preciosTexto, setPreciosTexto] = useState<Record<string, string>>({});
  const [observaciones, setObservaciones] = useState("");
  const [cliente, setCliente] = useState<Cliente | null>(null);

  const [carritoMovil, setCarritoMovil] = useState(false);
  const [modalLibre, setModalLibre] = useState(false);
  const [modalCliente, setModalCliente] = useState(false);
  const [modalCobro, setModalCobro] = useState(false);
  const [ventaCreada, setVentaCreada] = useState<Venta | null>(null);
  const [ultimoTelefonoCliente, setUltimoTelefonoCliente] = useState<string | null>(null);
  const [cajaElegidaId, setCajaElegidaId] = useState("");
  const [anchoTicket, alternarAnchoTicket] = useAnchoTicket();

  useEffect(() => {
    const t = setTimeout(() => setDebounced(busqueda.trim()), 200);
    return () => clearTimeout(t);
  }, [busqueda]);

  const empresa = useQuery({ queryKey: ["empresa"], enabled: !!sesion, queryFn: () => ok(api.GET("/empresa")) });
  const categorias = useQuery({ queryKey: ["categorias", "activas"], queryFn: () => ok(api.GET("/categorias", { params: { query: { activo: true } } })) });
  const cajas = useQuery({ queryKey: ["cajas", sucursalId], enabled: !!sucursalId, queryFn: () => ok(api.GET("/cajas", { params: { header: cabecera } })) });
  const metodos = useQuery({
    queryKey: ["metodos-sucursal", sucursalId],
    enabled: !!sucursalId,
    // Ruta de lectura (la de /sucursales/{id} es de configuración y exige metodos_pago.gestionar)
    queryFn: () => ok(api.GET("/metodos-pago", { params: { header: cabecera } })),
  });
  // Catálogo por páginas de 40: la siguiente se pide sola al acercarse al final de la grilla
  const productos = usePaginado<Producto>(
    ["pos-productos", sucursalId, debounced, categoriaId, linea],
    (cursor) =>
      ok(
        api.GET("/productos", {
          params: {
            header: cabecera,
            query: { q: debounced || undefined, categoria_id: categoriaId || undefined, linea: linea || undefined, solo_activos: true, vendibles: true, limit: 40, cursor },
          },
        }),
      ),
    !!sucursalId && puede("productos.ver"),
  );
  const finGrilla = useRef<HTMLDivElement>(null);
  const { hasNextPage, isFetchingNextPage, fetchNextPage } = productos;
  useEffect(() => {
    const el = finGrilla.current;
    if (!el || !hasNextPage) return;
    const obs = new IntersectionObserver(
      (entradas) => {
        if (entradas[0]?.isIntersecting && !isFetchingNextPage) void fetchNextPage();
      },
      { rootMargin: "600px" },
    );
    obs.observe(el);
    return () => obs.disconnect();
  }, [hasNextPage, isFetchingNextPage, fetchNextPage]);

  if (!puede("ventas.crear")) {
    return (
      <PaginaAnimada>
        <Encabezado titulo="Vender" />
        <Vacio texto="Tu rol no tiene permiso para registrar ventas" />
      </PaginaAnimada>
    );
  }

  const usarNombreCorto = empresa.data?.configuracion?.usar_nombre_corto ?? usarCorto;
  const requiereCaja = empresa.data?.configuracion?.requiere_caja_abierta ?? true;
  const cajasConTurno = (cajas.data?.data ?? []).filter((c) => c.turno_abierto);
  const miUsuarioId = sesion?.perfil.usuario.id;
  const cajaActiva =
    cajasConTurno.find((c) => c.id === cajaElegidaId) ??
    cajasConTurno.find((c) => c.turno_abierto?.abierto_por.id === miUsuarioId) ??
    (cajasConTurno.length === 1 ? cajasConTurno[0] : undefined);
  const turnoActivo = cajaActiva?.turno_abierto;
  const faltaElegirCaja = cajasConTurno.length > 1 && !turnoActivo;
  const bloqueoCaja = (requiereCaja && !!cajas.data && !turnoActivo) || faltaElegirCaja;
  const metodosActivos = (metodos.data?.data ?? []).filter((m) => m.habilitado && m.activo);

  // La venta se cobra a precio de lista: un descuento al cliente se registra
  // desde el módulo Gastos, enlazado al ticket (Registrar descuento).
  // Mismo cálculo que el backend (línea por línea, en céntimos): evita TOTAL_NO_CUADRA
  const total = totalCentimos(carrito) / 100;
  const totalUnidades = carrito.reduce((s, l) => s + l.cantidad, 0);

  function agregarVariante(p: { tipo?: Producto["tipo"]; nombre: string; nombre_corto?: string | null; unidad_medida: string }, v: Variante) {
    const base = usarNombreCorto && p.nombre_corto ? p.nombre_corto : p.nombre;
    const desc = v.nombre && v.nombre !== "Principal" ? `${base} · ${v.nombre}` : base;
    const precio = Number(v.precio_sucursal ?? v.precio_venta);
    const permitirNegativo = empresa.data?.configuracion?.permitir_stock_negativo ?? false;
    const controla = p.tipo !== "SERVICIO" && !permitirNegativo;
    const disponible = Number(v.stock?.disponible ?? 0);
    const factor = Number(v.factor_sku ?? 1) || 1;
    const nueva: ItemCarrito = {
      clave: v.id,
      varianteId: v.id,
      descripcion: desc,
      unidadMedida: p.unidad_medida,
      cantidad: 1,
      precioUnitario: precio,
      descuento: 0,
      skuId: v.sku_id ?? null,
      factor,
      // Saldo del SKU en unidades base (la variante informa cuántas de sus unidades alcanzan)
      stockBase: controla && v.sku_id ? disponible * factor : null,
      stockVariante: controla && !v.sku_id && p.tipo === "COMBO" ? disponible : null,
    };
    // Se calcula con el carrito actual (fuera del actualizador: el aviso no debe repetirse)
    const prev = carrito;
    const idx = prev.findIndex((x) => x.varianteId === v.id);
    const lista = idx >= 0 ? prev.map((x, i) => (i === idx ? { ...x, stockBase: nueva.stockBase, stockVariante: nueva.stockVariante } : x)) : [...prev, { ...nueva, cantidad: 0 }];
    const sigCant = idx >= 0 ? prev[idx].cantidad + 1 : 1;
    const limite = limiteStock(lista, v.id, sigCant);
    if (limite !== null) {
      avisar(`Stock disponible de ${desc}: ${cantidad(String(limite))}${idx >= 0 || limite > 0 ? " (incluye lo ya agregado)" : ""}`, "error");
      return false;
    }
    setCarrito(lista.map((x) => (x.clave === v.id ? { ...x, cantidad: sigCant } : x)));
    return true;
  }

  async function manejarEnterBusqueda(e: React.FormEvent) {
    e.preventDefault();
    const codigo = busqueda.trim();
    if (!codigo) return;
    try {
      const res = await ok(api.GET("/variantes/codigo/{codigo}", { params: { path: { codigo }, header: cabecera } }));
      setBusqueda("");
      setDebounced("");
      if (agregarVariante(res.producto, res.variante)) avisar(`Agregado: ${res.producto.nombre}`);
    } catch {
      setDebounced(codigo);
    }
  }

  function actualizarCantidad(clave: string, delta: number) {
    const prev = carrito;
    const actual = prev.find((x) => x.clave === clave);
    if (!actual) return;
    const nueva = Math.max(0, Math.round((actual.cantidad + delta) * 1000) / 1000);
    if (delta > 0) {
      const limite = limiteStock(prev, clave, nueva);
      if (limite !== null) {
        avisar(`Stock máximo disponible: ${cantidad(String(limite))}`, "error");
        return;
      }
    }
    setCarrito(prev.map((x) => (x.clave === clave ? { ...x, cantidad: nueva } : x)).filter((x) => x.cantidad > 0));
  }

  function quitarLinea(clave: string) {
    setCarrito((p) => p.filter((x) => x.clave !== clave));
    setPreciosTexto((prev) => {
      if (!(clave in prev)) return prev;
      const next = { ...prev };
      delete next[clave];
      return next;
    });
  }

  function actualizarLinea(clave: string, patch: Partial<ItemCarrito>) {
    setCarrito((prev) => prev.map((x) => (x.clave === clave ? { ...x, ...patch } : x)));
  }

  function limpiarVenta() {
    setCarrito([]);
    setPreciosTexto({});
    setObservaciones("");
    setCliente(null);
    setCarritoMovil(false);
  }

  const contenidoCarrito = (
    <div className="flex h-full flex-col">
      <div className="flex items-center justify-between gap-2 border-b border-borde px-4 py-3">
        <div className="flex items-center gap-2">
          <ShoppingBag className="size-4 text-marca" />
          <h2 className="text-sm font-semibold text-tinta">Carrito ({totalUnidades})</h2>
        </div>
        {carrito.length > 0 && (
          <button type="button" onClick={limpiarVenta} className="text-xs text-red-600 hover:underline dark:text-red-400">
            Vaciar
          </button>
        )}
      </div>

      <div className="border-b border-borde px-4 py-2.5">
        <div className="flex items-center justify-between gap-2">
          <button
            type="button"
            onClick={() => setModalCliente(true)}
            className="flex min-w-0 flex-1 items-center gap-2 rounded-lg border border-borde bg-superficie-alt px-3 py-1.5 text-left text-xs transition-colors hover:border-marca"
          >
            <UserCheck className="size-3.5 shrink-0 text-marca" />
            <span className="truncate font-medium text-tinta">
              {cliente ? `${cliente.nombre_razon_social}${cliente.numero_documento ? ` · ${cliente.numero_documento}` : ""}` : "Público general (elegir cliente)"}
            </span>
          </button>
          {cliente && (
            <button type="button" onClick={() => setCliente(null)} aria-label="Quitar cliente" className="rounded p-1 text-tenue hover:bg-superficie-alt">
              <X className="size-3.5" />
            </button>
          )}
        </div>
      </div>

      <div className="flex-1 overflow-y-auto px-4 py-3">
        {carrito.length === 0 ? (
          <Vacio texto="Escanea o toca un producto para agregarlo" />
        ) : (
          <ul className="space-y-3">
            {carrito.map((item) => {
              const neto = centimosLinea(item) / 100;
              return (
                <li key={item.clave} className="rounded-xl border border-borde bg-superficie-alt/50 p-3 text-sm">
                  <div className="flex items-start justify-between gap-2">
                    <p className="font-medium text-tinta leading-snug">{item.descripcion}</p>
                    <button type="button" onClick={() => quitarLinea(item.clave)} aria-label="Quitar" className="text-tenue hover:text-red-600">
                      <Trash2 className="size-3.5" />
                    </button>
                  </div>

                  <div className="mt-2 flex flex-wrap items-center justify-between gap-2">
                    <div className="flex items-center gap-1">
                      <button type="button" onClick={() => actualizarCantidad(item.clave, -1)} aria-label="Disminuir"
                        className="grid size-7 place-items-center rounded-md border border-borde bg-superficie hover:bg-superficie-alt">
                        <Minus className="size-3.5" />
                      </button>
                      <span className="w-9 text-center text-sm font-medium tabular-nums">{item.cantidad}</span>
                      <button type="button" onClick={() => actualizarCantidad(item.clave, 1)} aria-label="Aumentar"
                        className="grid size-7 place-items-center rounded-md border border-borde bg-superficie hover:bg-superficie-alt">
                        <Plus className="size-3.5" />
                      </button>
                    </div>

                    <span className="font-semibold tabular-nums text-tinta">{soles(neto)}</span>
                  </div>

                  {puede("ventas.precio_libre") && (
                    <div className="mt-2 grid grid-cols-2 gap-2 border-t border-borde pt-2 text-xs">
                      <label className="text-tenue">
                        P.U. (S/)
                        <input
                          inputMode="decimal"
                          value={preciosTexto[item.clave] ?? String(item.precioUnitario)}
                          onChange={(e) => {
                            const raw = e.target.value;
                            setPreciosTexto((prev) => ({ ...prev, [item.clave]: raw }));
                            const norm = raw.replace(",", ".");
                            const n = Number(norm);
                            if (raw.trim() !== "" && !norm.endsWith(".") && Number.isFinite(n) && n >= 0) {
                              actualizarLinea(item.clave, { precioUnitario: n });
                            }
                          }}
                          onBlur={() => {
                            const raw = (preciosTexto[item.clave] ?? "").trim().replace(",", ".");
                            const n = Number(raw);
                            const valido = raw !== "" && Number.isFinite(n) && n >= 0 ? Math.round(n * 100) / 100 : item.precioUnitario;
                            actualizarLinea(item.clave, { precioUnitario: valido });
                            setPreciosTexto((prev) => {
                              const next = { ...prev };
                              delete next[item.clave];
                              return next;
                            });
                          }}
                          className={`${estiloCampo} mt-0.5 w-full py-1 text-xs tabular-nums`}
                        />
                      </label>
                    </div>
                  )}
                </li>
              );
            })}
          </ul>
        )}
      </div>

      <div className="space-y-3 border-t border-borde bg-superficie p-4">
        <input
          value={observaciones}
          onChange={(e) => setObservaciones(e.target.value)}
          placeholder="Observación del ticket (opcional)"
          className={`${estiloCampo} w-full py-1.5 text-xs`}
        />
        <div className="flex items-baseline justify-between text-base font-semibold tabular-nums">
          <span>Total</span>
          <span className="text-xl text-marca">{soles(total)}</span>
        </div>
        <Boton
          type="button"
          disabled={carrito.length === 0 || !!bloqueoCaja || metodosActivos.length === 0}
          onClick={() => setModalCobro(true)}
          className="w-full py-2.5 text-base"
        >
          Cobrar {soles(total)}
        </Boton>
      </div>
    </div>
  );

  return (
    <PaginaAnimada>
      <Encabezado
        titulo="Vender"
        descripcion={turnoActivo ? `Caja: ${turnoActivo.caja.nombre} · ${turnoActivo.abierto_por.nombre}` : "Punto de venta web"}
        acciones={
          <div className="flex flex-wrap items-center gap-2">
            {cajasConTurno.length > 1 && (
              <select
                aria-label="Caja abierta"
                value={cajaActiva?.id ?? ""}
                onChange={(e) => setCajaElegidaId(e.target.value)}
                className={estiloCampo}
              >
                {!cajaActiva && <option value="">Elegir caja…</option>}
                {cajasConTurno.map((c) => (
                  <option key={c.id} value={c.id}>
                    {c.nombre} · {c.turno_abierto!.abierto_por.nombre}
                  </option>
                ))}
              </select>
            )}
            {puede("ventas.precio_libre") && (
              <Boton variante="secundario" onClick={() => setModalLibre(true)}>
                <Plus className="size-4" /> Producto libre
              </Boton>
            )}
          </div>
        }
      />

      {bloqueoCaja && (
        <div className="mb-4 flex flex-wrap items-center justify-between gap-3 rounded-xl border border-amber-300 bg-amber-50 px-4 py-3 text-sm text-amber-900 dark:border-amber-800 dark:bg-amber-950/50 dark:text-amber-200">
          <span className="flex items-center gap-2">
            <AlertTriangle className="size-4 shrink-0" />
            {faltaElegirCaja
              ? "Hay varias cajas abiertas en esta sucursal. Selecciona tu caja arriba antes de cobrar."
              : "Abre la caja para poder vender en esta sucursal."}
          </span>
          <Link href={puede("jornadas.cerrar") ? "/caja" : "/inicio"} className="font-semibold underline">Abrir caja</Link>
        </div>
      )}

      <div className="grid gap-6 lg:grid-cols-[minmax(0,1fr)_360px] xl:grid-cols-[minmax(0,1fr)_380px]">
        <div className="min-w-0 space-y-4">
          <Tarjeta>
            <form onSubmit={manejarEnterBusqueda} className="flex flex-wrap gap-2">
              <div className="relative min-w-52 flex-1">
                <Search className="pointer-events-none absolute left-3 top-1/2 size-4 -translate-y-1/2 text-tenue" aria-hidden />
                <input
                  value={busqueda}
                  onChange={(e) => setBusqueda(e.target.value)}
                  placeholder="Buscar nombre o escanear código de barras + Enter…"
                  className={`${estiloCampo} w-full pl-9`}
                />
              </div>
              <Boton type="submit" variante="secundario">
                <Barcode className="size-4" /> Buscar / Escanear
              </Boton>
            </form>

            {(categorias.data?.data.length ?? 0) > 0 && (
              <div className="mt-3 flex gap-1.5 overflow-x-auto pb-1">
                <button
                  type="button"
                  onClick={() => { setCategoriaId(""); setLinea(""); }}
                  className={`whitespace-nowrap rounded-full px-3 py-1 text-xs font-medium transition-colors ${!categoriaId && !linea ? "bg-marca text-white" : "bg-superficie-alt text-tenue hover:text-tinta"}`}
                >
                  Todas
                </button>
                {([["BATIDO", "🥤 Batidos"], ["POSTRE", "🍪 Postres"]] as const).map(([l, texto]) => (
                  <button
                    key={l}
                    type="button"
                    onClick={() => { setLinea(l); setCategoriaId(""); }}
                    className={`whitespace-nowrap rounded-full border px-3 py-1 text-xs font-semibold transition-colors ${linea === l ? "border-marca bg-marca text-white" : "border-marca/40 bg-marca-suave text-marca hover:bg-marca hover:text-white"}`}
                  >
                    {texto}
                  </button>
                ))}
                {categorias.data!.data.map((cat) => (
                  <button
                    key={cat.id}
                    type="button"
                    onClick={() => { setCategoriaId(cat.id); setLinea(""); }}
                    className={`whitespace-nowrap rounded-full px-3 py-1 text-xs font-medium transition-colors ${categoriaId === cat.id ? "bg-marca text-white" : "bg-superficie-alt text-tenue hover:text-tinta"}`}
                  >
                    {cat.nombre}
                  </button>
                ))}
              </div>
            )}
          </Tarjeta>

          {productos.isPending ? (
            <Cargando />
          ) : productos.filas.length === 0 ? (
            <Tarjeta><Vacio texto="No hay productos para vender con ese filtro" /></Tarjeta>
          ) : (
            <div className="grid grid-cols-2 gap-3 sm:grid-cols-3 xl:grid-cols-4">
              {productos.filas.flatMap((p: Producto) =>
                p.variantes
                  .filter((v) => v.activo)
                  .map((v) => {
                    const titulo = usarNombreCorto && p.nombre_corto ? p.nombre_corto : p.nombre;
                    const precio = v.precio_sucursal ?? v.precio_venta;
                    const permitirNegativo = empresa.data?.configuracion?.permitir_stock_negativo ?? false;
                    const stockDisp = Number(v.stock?.disponible ?? 0);
                    const maxStock = p.tipo === "SERVICIO" || permitirNegativo ? null : stockDisp;
                    const sinStock = maxStock !== null && stockDisp <= 0;
                    const lineaActual = carrito.find((x) => !x.esLibre && x.varianteId === v.id);
                    const enCarrito = lineaActual?.cantidad ?? 0;
                    return (
                      <div
                        key={v.id}
                        className={`group flex flex-col rounded-xl border bg-superficie p-3 text-left shadow-sm transition-all ${
                          enCarrito > 0 ? "border-marca ring-1 ring-marca/30" : "border-borde hover:border-marca/60"
                        } ${sinStock ? "opacity-55" : ""}`}
                      >
                        <button
                          type="button"
                          disabled={sinStock}
                          onClick={() => agregarVariante(p, v)}
                          className="flex flex-1 flex-col text-left disabled:cursor-not-allowed"
                        >
                          <div className="mb-2.5 flex items-start justify-between gap-2">
                            <ImagenSegura url={p.imagenes[0]?.url} alt={p.nombre} className="size-12 rounded-lg" />
                            <div className="flex items-center gap-1">
                              {p.tipo === "SERVICIO" ? (
                                <Insignia tono="azul">Servicio</Insignia>
                              ) : (
                                <Insignia tono={stockDisp <= 0 ? "rojo" : v.stock?.estado === "BAJO" ? "ambar" : "verde"}>
                                  {cantidad(v.stock?.disponible ?? "0")}
                                </Insignia>
                              )}
                              {enCarrito > 0 && (
                                <span className="inline-flex size-5 items-center justify-center rounded-full bg-marca text-[11px] font-bold text-white">
                                  {enCarrito}
                                </span>
                              )}
                            </div>
                          </div>
                          <p className="line-clamp-2 text-sm font-medium text-tinta group-hover:text-marca">{titulo}</p>
                          {v.nombre && v.nombre !== "Principal" && (
                            <p className="mt-0.5 truncate text-xs text-tenue">{v.nombre}</p>
                          )}
                          <p className="mt-auto pt-2 text-base font-semibold tabular-nums text-marca">{soles(precio)}</p>
                        </button>

                        {enCarrito > 0 && (
                          <div className="mt-2 flex items-center gap-1 border-t border-borde pt-2">
                            <button
                              type="button"
                              onClick={() => actualizarCantidad(v.id, -1)}
                              aria-label={`Quitar uno de ${titulo}`}
                              className="grid size-7 place-items-center rounded-md border border-borde bg-superficie-alt text-tinta hover:border-marca"
                            >
                              <Minus className="size-3.5" />
                            </button>
                            <span className="flex-1 text-center text-xs font-semibold tabular-nums text-tinta">{enCarrito}</span>
                            <button
                              type="button"
                              onClick={() => actualizarCantidad(v.id, 1)}
                              aria-label={`Agregar uno de ${titulo}`}
                              className="grid size-7 place-items-center rounded-md border border-borde bg-superficie-alt text-tinta hover:border-marca"
                            >
                              <Plus className="size-3.5" />
                            </button>
                            <button
                              type="button"
                              onClick={() => quitarLinea(v.id)}
                              aria-label={`Deseleccionar ${titulo}`}
                              className="ml-0.5 grid size-7 place-items-center rounded-md border border-red-200 bg-red-50 text-red-600 hover:bg-red-100 dark:border-red-900/60 dark:bg-red-950/40 dark:text-red-300"
                            >
                              <X className="size-3.5" />
                            </button>
                          </div>
                        )}
                      </div>
                    );
                  }),
              )}
            </div>
          )}
          <div ref={finGrilla} aria-hidden />
          <PaginacionCargarMas visible={productos.hasNextPage} cargando={productos.isFetchingNextPage} onClick={() => void productos.fetchNextPage()} />
        </div>

        <aside className="hidden lg:sticky lg:top-16 lg:block lg:h-[calc(100vh-5.5rem)] lg:overflow-hidden lg:rounded-xl lg:border lg:border-borde lg:bg-superficie lg:shadow-sm">
          {contenidoCarrito}
        </aside>
      </div>

      {carrito.length > 0 && (
        <div className="ocultar-impresion fixed inset-x-0 bottom-14 z-30 border-t border-borde bg-superficie px-4 py-2.5 shadow-lg sm:bottom-0 lg:hidden">
          <div className="flex items-center justify-between gap-3">
            <button type="button" onClick={() => setCarritoMovil(true)} className="text-left">
              <p className="text-xs text-tenue">{totalUnidades} {totalUnidades === 1 ? "ítem" : "ítems"} en carrito</p>
              <p className="text-base font-semibold tabular-nums text-tinta">{soles(total)}</p>
            </button>
            <div className="flex gap-2">
              <Boton variante="secundario" onClick={() => setCarritoMovil(true)}>Ver</Boton>
              <Boton disabled={!!bloqueoCaja} onClick={() => setModalCobro(true)}>Cobrar</Boton>
            </div>
          </div>
        </div>
      )}

      {carritoMovil && (
        <Modal titulo="Carrito de venta" onCerrar={() => setCarritoMovil(false)} ancho="max-w-lg">
          <div className="h-[65vh] -mx-6 -my-5">{contenidoCarrito}</div>
        </Modal>
      )}

      {modalLibre && (
        <ModalProductoLibre
          onAgregar={(item) => {
            setCarrito((p) => [...p, item]);
            setModalLibre(false);
          }}
          onCerrar={() => setModalLibre(false)}
        />
      )}

      {modalCobro && (
        <CobroModal
          lineas={carrito}
          descuentoGlobal={0}
          total={total}
          cliente={cliente}
          turnoId={turnoActivo?.id}
          metodos={metodosActivos}
          observaciones={observaciones}
          onElegirCliente={() => setModalCliente(true)}
          onQuitarCliente={() => setCliente(null)}
          onCerrar={() => setModalCobro(false)}
          onExito={(v) => {
            setUltimoTelefonoCliente(cliente?.telefono ?? null);
            setModalCobro(false);
            limpiarVenta();
            setVentaCreada(v);
            void qc.invalidateQueries({ queryKey: ["pos-productos"] });
          }}
        />
      )}

      {/* Después del cobro para quedar encima cuando se elige el cliente desde ahí */}
      {modalCliente && (
        <ModalSeleccionCliente
          onElegir={(c) => {
            setCliente(c);
            setModalCliente(false);
          }}
          onCerrar={() => setModalCliente(false)}
        />
      )}

      {ventaCreada && (
        <>
          <TicketImpresion venta={ventaCreada} empresa={empresa.data} anchoMm={anchoTicket} />
          <Modal titulo={`Venta ${ventaCreada.numero_completo}`} onCerrar={() => setVentaCreada(null)}>
            <div className="space-y-4 text-center">
              <div className="mx-auto grid size-12 place-items-center rounded-full bg-emerald-100 text-emerald-700 dark:bg-emerald-950 dark:text-emerald-300">
                <CheckCircle2 className="size-6" />
              </div>
              <div>
                <p className="text-2xl font-semibold tabular-nums text-tinta">{soles(ventaCreada.total)}</p>
                {Number(ventaCreada.vuelto) > 0 && (
                  <p className="mt-1 text-sm font-medium text-emerald-700 dark:text-emerald-300">Vuelto: {soles(ventaCreada.vuelto)}</p>
                )}
                {Number(ventaCreada.saldo_pendiente) > 0 && (
                  <p className="mt-1 text-sm font-medium text-amber-700 dark:text-amber-300">Saldo pendiente: {soles(ventaCreada.saldo_pendiente)}</p>
                )}
              </div>
              <div className="space-y-2 pt-2">
                <AccionesTicket
                  venta={ventaCreada}
                  empresa={empresa.data}
                  anchoMm={anchoTicket}
                  onAlternarAncho={alternarAnchoTicket}
                  telefonoExtra={ultimoTelefonoCliente}
                  enviarAlAbrir
                />
                <div>
                  <Boton type="button" onClick={() => setVentaCreada(null)}>Nueva venta</Boton>
                </div>
              </div>
            </div>
          </Modal>
        </>
      )}

    </PaginaAnimada>
  );
}

function ModalProductoLibre({ onAgregar, onCerrar }: { onAgregar: (item: ItemCarrito) => void; onCerrar: () => void }) {
  const [descripcion, setDescripcion] = useState("");
  const [precio, setPrecio] = useState("");
  const [cant, setCant] = useState("1");

  return (
    <Modal titulo="Agregar producto o servicio libre" onCerrar={onCerrar}>
      <FormularioAccion
        onEnviar={() => {
          const p = Number(precio.replace(",", "."));
          const c = Number(cant.replace(",", "."));
          if (!descripcion.trim() || !(p > 0) || !(c > 0)) return;
          onAgregar({
            clave: `libre-${Date.now()}`,
            descripcion: descripcion.trim(),
            unidadMedida: "UND",
            cantidad: c,
            precioUnitario: p,
            descuento: 0,
            esLibre: true,
          });
        }}
        onCancelar={onCerrar}
        enviando={false}
        error={null}
        textoEnviar="Agregar al carrito"
      >
        <Campo etiqueta="Descripción">
          <input required minLength={2} maxLength={250} value={descripcion} onChange={(e) => setDescripcion(e.target.value)} className={campo} placeholder="Ej.: Preparación de batido" />
        </Campo>
        <div className="grid gap-4 sm:grid-cols-2">
          <Campo etiqueta="Cantidad"><input required inputMode="decimal" value={cant} onChange={(e) => setCant(e.target.value)} className={campo} /></Campo>
          <Campo etiqueta="Precio unitario (S/)"><input required inputMode="decimal" value={precio} onChange={(e) => setPrecio(e.target.value)} className={campo} placeholder="0.00" /></Campo>
        </div>
      </FormularioAccion>
    </Modal>
  );
}

function ModalSeleccionCliente({ onElegir, onCerrar }: { onElegir: (c: Cliente) => void; onCerrar: () => void }) {
  const { cabecera } = useSucursal();
  const qc = useQueryClient();
  const [q, setQ] = useState("");
  const [crear, setCrear] = useState(false);
  const [dni, setDni] = useState("");
  const [nombre, setNombre] = useState("");
  const [tel, setTel] = useState("");
  const [avisoDni, setAvisoDni] = useState<string | null>(null);
  const [errCrear, setErrCrear] = useState<unknown>(null);
  const [creando, setCreando] = useState(false);

  const lista = useQuery({
    queryKey: ["pos-clientes", q],
    queryFn: () => ok(api.GET("/clientes", { params: { query: { q: q.trim() || undefined, solo_activos: true, limit: 15 } } })),
  });

  // DNI de 8 dígitos que no está registrado: se busca solo en RENIEC
  const dniBuscado = q.trim();
  const esDni = /^\d{8}$/.test(dniBuscado);
  const registrado = lista.data?.data.some((c) => c.numero_documento === dniBuscado) ?? false;
  const reniec = useQuery({
    queryKey: ["consulta-dni", dniBuscado],
    enabled: esDni && lista.isSuccess && !registrado,
    retry: false,
    staleTime: 10 * 60_000,
    queryFn: () => ok(api.GET("/consultas/dni/{numero}", { params: { path: { numero: dniBuscado } } })),
  });

  async function consultarDni() {
    setAvisoDni(null);
    try {
      const r = await ok(api.GET("/consultas/dni/{numero}", { params: { path: { numero: dni } } }));
      setNombre(r.nombre_razon_social.toUpperCase());
      setAvisoDni(`RENIEC: ${r.nombre_razon_social}`);
    } catch (e) {
      setAvisoDni(e instanceof ErrorApi ? e.message : "No se pudo consultar DNI");
    }
  }

  async function registrar(datos: { dni?: string; nombre: string; telefono?: string; fuente: "RENIEC" | "MANUAL" }) {
    setCreando(true);
    setErrCrear(null);
    try {
      const c = await ok(
        api.POST("/clientes", {
          params: { header: cabecera },
          body: {
            id: uuidv7(),
            tipo_documento: datos.dni ? "1" : "0",
            numero_documento: datos.dni || undefined,
            nombre_razon_social: datos.nombre.trim().toUpperCase(),
            telefono: datos.telefono?.trim() || undefined,
            fuente_datos: datos.fuente,
          },
        }),
      );
      void invalidarRelacionadas(qc, ["clientes"]);
      onElegir(c);
    } catch (err) {
      setErrCrear(err);
    } finally {
      setCreando(false);
    }
  }

  function guardarNuevo(e: React.FormEvent) {
    e.preventDefault();
    void registrar({ dni, nombre, telefono: tel, fuente: avisoDni?.startsWith("RENIEC") ? "RENIEC" : "MANUAL" });
  }

  function registrarManual() {
    setDni(esDni ? dniBuscado : "");
    setNombre(esDni ? "" : dniBuscado.toUpperCase());
    setAvisoDni(null);
    setErrCrear(null);
    setCrear(true);
  }

  return (
    <Modal titulo={crear ? "Nuevo cliente rápido" : "Seleccionar cliente"} onCerrar={onCerrar}>
      {crear ? (
        <form onSubmit={guardarNuevo} className="space-y-4">
          <Campo etiqueta="DNI (opcional)">
            <div className="flex gap-2">
              <input value={dni} onChange={(e) => setDni(e.target.value.replace(/\D/g, ""))} maxLength={8} inputMode="numeric" className={campo} placeholder="8 dígitos" />
              <Boton type="button" variante="secundario" disabled={!/^\d{8}$/.test(dni)} onClick={consultarDni}>RENIEC</Boton>
            </div>
          </Campo>
          {avisoDni && <p className="text-xs text-tenue">{avisoDni}</p>}
          <Campo etiqueta="Nombre completo">
            <input required minLength={2} value={nombre} onChange={(e) => setNombre(e.target.value.toUpperCase())} className={`${campo} uppercase`} />
          </Campo>
          <Campo etiqueta="WhatsApp / Teléfono (opcional)"><input value={tel} onChange={(e) => setTel(e.target.value)} inputMode="tel" className={campo} /></Campo>
          {errCrear ? <p className="text-xs text-red-600">{errCrear instanceof Error ? errCrear.message : "Error"}</p> : null}
          <div className="flex justify-end gap-2">
            <Boton type="button" variante="secundario" onClick={() => setCrear(false)}>Volver</Boton>
            <Boton type="submit" disabled={creando}>Guardar y usar</Boton>
          </div>
        </form>
      ) : (
        <div className="space-y-4">
          <div className="flex gap-2">
            <input autoFocus value={q} onChange={(e) => setQ(e.target.value)} placeholder="DNI, nombre o documento…" className={`${campo} flex-1`} />
            <Boton type="button" variante="secundario" onClick={registrarManual}><UserPlus className="size-4" /> Nuevo</Boton>
          </div>

          {esDni && !registrado && lista.isSuccess && (
            <div className="rounded-xl border border-marca/40 bg-marca-suave/30 p-3 text-sm">
              {reniec.isPending ? (
                <p className="flex items-center gap-2 text-tenue"><Loader2 className="size-4 animate-spin" /> El DNI {dniBuscado} no está registrado: buscando en RENIEC…</p>
              ) : reniec.data ? (
                <div className="space-y-3">
                  <div>
                    <p className="text-xs text-tenue">No está registrado · RENIEC encontró:</p>
                    <p className="font-semibold text-tinta">{reniec.data.nombre_razon_social.toUpperCase()}</p>
                    <p className="font-mono text-xs text-tenue">DNI {dniBuscado}</p>
                  </div>
                  <div className="flex flex-wrap items-end gap-2">
                    <label className="min-w-40 flex-1 space-y-1 text-xs text-tenue">WhatsApp / Teléfono (opcional)
                      <input value={tel} onChange={(e) => setTel(e.target.value)} inputMode="tel" className={`${campo} block w-full`} />
                    </label>
                    <Boton type="button" disabled={creando} onClick={() => registrar({ dni: dniBuscado, nombre: reniec.data!.nombre_razon_social, telefono: tel, fuente: "RENIEC" })}>
                      <UserPlus className="size-4" /> Registrar y usar
                    </Boton>
                  </div>
                  {errCrear ? <p className="text-xs text-red-600">{errCrear instanceof Error ? errCrear.message : "Error"}</p> : null}
                </div>
              ) : (
                <div className="flex flex-wrap items-center justify-between gap-2">
                  <p className="text-tenue">
                    El DNI {dniBuscado} no está registrado.{" "}
                    {reniec.error instanceof ErrorApi ? reniec.error.message : "No se pudo consultar RENIEC."}
                  </p>
                  <Boton type="button" variante="secundario" onClick={registrarManual}><UserPlus className="size-4" /> Registrar a mano</Boton>
                </div>
              )}
            </div>
          )}

          {lista.isPending ? (
            <Cargando />
          ) : (lista.data?.data.length ?? 0) === 0 ? (
            esDni ? null : <Vacio texto="Sin clientes encontrados" />
          ) : (
            <ul className="max-h-72 divide-y divide-borde overflow-y-auto rounded-lg border border-borde">
              {lista.data!.data.map((c) => (
                <li key={c.id}>
                  <button
                    type="button"
                    onClick={() => onElegir(c)}
                    className="flex w-full items-center justify-between gap-2 px-3 py-2.5 text-left text-sm hover:bg-superficie-alt"
                  >
                    <span className="font-medium text-tinta">{c.nombre_razon_social}</span>
                    <span className="font-mono text-xs text-tenue">{c.numero_documento ?? "S/D"}</span>
                  </button>
                </li>
              ))}
            </ul>
          )}
        </div>
      )}
    </Modal>
  );
}
