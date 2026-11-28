"use client";

import { useEffect, useState } from "react";
import Link from "next/link";
import { useQuery, useQueryClient } from "@tanstack/react-query";
import {
  AlertTriangle,
  Barcode,
  CheckCircle2,
  MessageCircle,
  Minus,
  Plus,
  Printer,
  Search,
  ShoppingBag,
  Trash2,
  UserCheck,
  UserPlus,
  X,
} from "lucide-react";
import { api, ok, ErrorApi } from "@/lib/api/cliente";
import type { components } from "@/lib/api/esquema";
import { useSucursal } from "@/lib/hooks";
import { tienePermiso } from "@/lib/sesion";
import { cantidad, soles } from "@/lib/formato";
import { uuidv7 } from "@/lib/uuid";
import { avisar } from "@/lib/avisos";
import { PaginaAnimada } from "@/components/animacion";
import { Campo, FormularioAccion, Modal, campo } from "@/components/formulario";
import { TicketImpresion, enlaceWhatsAppTicket } from "@/components/ticket-impresion";
import { Boton, Cargando, Encabezado, ImagenSegura, Insignia, Tarjeta, Vacio, estiloCampo } from "@/components/ui";
import { CobroModal, type ItemCarrito } from "./cobro-modal";

type Producto = components["schemas"]["Producto"];
type Variante = components["schemas"]["Variante"];
type Cliente = components["schemas"]["Cliente"];
type Venta = components["schemas"]["Venta"];

export default function PaginaVender() {
  const qc = useQueryClient();
  const { id: sucursalId, cabecera, sesion } = useSucursal();
  const puede = (p: string) => tienePermiso(sesion, p);
  const usarCorto = sesion ? false : false;

  const [busqueda, setBusqueda] = useState("");
  const [debounced, setDebounced] = useState("");
  const [categoriaId, setCategoriaId] = useState("");
  const [carrito, setCarrito] = useState<ItemCarrito[]>([]);
  const [descuentoGlobal, setDescuentoGlobal] = useState("0");
  const [observaciones, setObservaciones] = useState("");
  const [cliente, setCliente] = useState<Cliente | null>(null);

  const [carritoMovil, setCarritoMovil] = useState(false);
  const [modalLibre, setModalLibre] = useState(false);
  const [modalCliente, setModalCliente] = useState(false);
  const [modalCobro, setModalCobro] = useState(false);
  const [ventaCreada, setVentaCreada] = useState<Venta | null>(null);
  const [ultimoTelefonoCliente, setUltimoTelefonoCliente] = useState<string | null>(null);

  useEffect(() => {
    const t = setTimeout(() => setDebounced(busqueda.trim()), 200);
    return () => clearTimeout(t);
  }, [busqueda]);

  const empresa = useQuery({ queryKey: ["empresa"], enabled: !!sesion, queryFn: () => ok(api.GET("/empresa")) });
  const categorias = useQuery({ queryKey: ["categorias"], queryFn: () => ok(api.GET("/categorias", { params: { query: { activo: true } } })) });
  const cajas = useQuery({ queryKey: ["cajas", sucursalId], enabled: !!sucursalId, queryFn: () => ok(api.GET("/cajas", { params: { header: cabecera } })) });
  const metodos = useQuery({
    queryKey: ["metodos-sucursal", sucursalId],
    enabled: !!sucursalId,
    queryFn: () => ok(api.GET("/sucursales/{id}/metodos-pago", { params: { path: { id: sucursalId } } })),
  });
  const productos = useQuery({
    queryKey: ["pos-productos", sucursalId, debounced, categoriaId],
    enabled: !!sucursalId && puede("productos.ver"),
    queryFn: () =>
      ok(
        api.GET("/productos", {
          params: {
            header: cabecera,
            query: { q: debounced || undefined, categoria_id: categoriaId || undefined, solo_activos: true, limit: 40 },
          },
        }),
      ),
  });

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
  const turnoActivo = cajas.data?.data.find((c) => c.turno_abierto)?.turno_abierto;
  const bloqueoCaja = requiereCaja && cajas.data && !turnoActivo;
  const metodosActivos = (metodos.data?.data ?? []).filter((m) => m.habilitado && m.activo);

  const subtotalBruto = carrito.reduce((s, l) => s + Math.max(0, l.cantidad * l.precioUnitario - l.descuento), 0);
  const descG = puede("ventas.descuento") ? Math.max(0, Number(descuentoGlobal) || 0) : 0;
  const total = Math.max(0, Math.round((subtotalBruto - descG) * 100) / 100);
  const totalUnidades = carrito.reduce((s, l) => s + l.cantidad, 0);

  function agregarVariante(p: { nombre: string; nombre_corto?: string | null; unidad_medida: string }, v: Variante) {
    const base = usarNombreCorto && p.nombre_corto ? p.nombre_corto : p.nombre;
    const desc = v.nombre && v.nombre !== "Principal" ? `${base} · ${v.nombre}` : base;
    const precio = Number(v.precio_sucursal ?? v.precio_venta);
    setCarrito((prev) => {
      const idx = prev.findIndex((x) => x.varianteId === v.id);
      if (idx >= 0) {
        return prev.map((x, i) => (i === idx ? { ...x, cantidad: x.cantidad + 1 } : x));
      }
      return [
        ...prev,
        {
          clave: v.id,
          varianteId: v.id,
          descripcion: desc,
          unidadMedida: p.unidad_medida,
          cantidad: 1,
          precioUnitario: precio,
          descuento: 0,
        },
      ];
    });
  }

  async function manejarEnterBusqueda(e: React.FormEvent) {
    e.preventDefault();
    const codigo = busqueda.trim();
    if (!codigo) return;
    try {
      const res = await ok(api.GET("/variantes/codigo/{codigo}", { params: { path: { codigo }, header: cabecera } }));
      agregarVariante(res.producto, res.variante);
      setBusqueda("");
      setDebounced("");
      avisar(`Agregado: ${res.producto.nombre}`);
    } catch {
      setDebounced(codigo);
    }
  }

  function actualizarCantidad(clave: string, delta: number) {
    setCarrito((prev) =>
      prev
        .map((x) => (x.clave === clave ? { ...x, cantidad: Math.max(0, Math.round((x.cantidad + delta) * 1000) / 1000) } : x))
        .filter((x) => x.cantidad > 0),
    );
  }

  function actualizarLinea(clave: string, patch: Partial<ItemCarrito>) {
    setCarrito((prev) => prev.map((x) => (x.clave === clave ? { ...x, ...patch } : x)));
  }

  function limpiarVenta() {
    setCarrito([]);
    setDescuentoGlobal("0");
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
              const neto = Math.max(0, item.cantidad * item.precioUnitario - item.descuento);
              return (
                <li key={item.clave} className="rounded-xl border border-borde bg-superficie-alt/50 p-3 text-sm">
                  <div className="flex items-start justify-between gap-2">
                    <p className="font-medium text-tinta leading-snug">{item.descripcion}</p>
                    <button type="button" onClick={() => setCarrito((p) => p.filter((x) => x.clave !== item.clave))} aria-label="Quitar" className="text-tenue hover:text-red-600">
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

                  {(puede("ventas.precio_libre") || puede("ventas.descuento")) && (
                    <div className="mt-2 grid grid-cols-2 gap-2 border-t border-borde pt-2 text-xs">
                      {puede("ventas.precio_libre") && (
                        <label className="text-tenue">
                          P.U. (S/)
                          <input
                            inputMode="decimal"
                            value={item.precioUnitario}
                            onChange={(e) => actualizarLinea(item.clave, { precioUnitario: Math.max(0, Number(e.target.value) || 0) })}
                            className={`${estiloCampo} mt-0.5 w-full py-1 text-xs tabular-nums`}
                          />
                        </label>
                      )}
                      {puede("ventas.descuento") && (
                        <label className="text-tenue">
                          Desc. (S/)
                          <input
                            inputMode="decimal"
                            value={item.descuento}
                            onChange={(e) => actualizarLinea(item.clave, { descuento: Math.max(0, Number(e.target.value) || 0) })}
                            className={`${estiloCampo} mt-0.5 w-full py-1 text-xs tabular-nums`}
                          />
                        </label>
                      )}
                    </div>
                  )}
                </li>
              );
            })}
          </ul>
        )}
      </div>

      <div className="space-y-3 border-t border-borde bg-superficie p-4">
        {puede("ventas.descuento") && carrito.length > 0 && (
          <div className="flex items-center justify-between gap-2 text-xs">
            <span className="text-tenue">Descuento global (S/)</span>
            <input
              inputMode="decimal"
              value={descuentoGlobal}
              onChange={(e) => setDescuentoGlobal(e.target.value)}
              className={`${estiloCampo} w-24 py-1 text-right text-xs tabular-nums`}
            />
          </div>
        )}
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
        titulo="Vender · POS"
        descripcion={turnoActivo ? `Caja: ${turnoActivo.caja.nombre}` : "Punto de venta web"}
        acciones={
          puede("ventas.precio_libre") && (
            <Boton variante="secundario" onClick={() => setModalLibre(true)}>
              <Plus className="size-4" /> Producto libre
            </Boton>
          )
        }
      />

      {bloqueoCaja && (
        <div className="mb-4 flex flex-wrap items-center justify-between gap-3 rounded-xl border border-amber-300 bg-amber-50 px-4 py-3 text-sm text-amber-900 dark:border-amber-800 dark:bg-amber-950/50 dark:text-amber-200">
          <span className="flex items-center gap-2">
            <AlertTriangle className="size-4 shrink-0" />
            La configuración exige un turno de caja abierto para vender en esta sucursal.
          </span>
          <Link href="/caja" className="font-semibold underline">Abrir turno en Caja</Link>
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
                  onClick={() => setCategoriaId("")}
                  className={`whitespace-nowrap rounded-full px-3 py-1 text-xs font-medium transition-colors ${!categoriaId ? "bg-marca text-white" : "bg-superficie-alt text-tenue hover:text-tinta"}`}
                >
                  Todas
                </button>
                {categorias.data!.data.map((cat) => (
                  <button
                    key={cat.id}
                    type="button"
                    onClick={() => setCategoriaId(cat.id)}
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
          ) : (productos.data?.data.length ?? 0) === 0 ? (
            <Tarjeta><Vacio texto="No hay productos para vender con ese filtro" /></Tarjeta>
          ) : (
            <div className="grid grid-cols-2 gap-3 sm:grid-cols-3 xl:grid-cols-4">
              {productos.data!.data.flatMap((p: Producto) =>
                p.variantes
                  .filter((v) => v.activo)
                  .map((v) => {
                    const titulo = usarNombreCorto && p.nombre_corto ? p.nombre_corto : p.nombre;
                    const precio = v.precio_sucursal ?? v.precio_venta;
                    const stockDisp = Number(v.stock?.disponible ?? 0);
                    const sinStock = p.tipo !== "SERVICIO" && stockDisp <= 0 && !(empresa.data?.configuracion?.permitir_stock_negativo ?? false);
                    return (
                      <button
                        key={v.id}
                        type="button"
                        disabled={sinStock}
                        onClick={() => agregarVariante(p, v)}
                        className="group flex flex-col rounded-xl border border-borde bg-superficie p-3 text-left shadow-sm transition-all hover:border-marca/60 hover:-translate-y-0.5 disabled:cursor-not-allowed disabled:opacity-55"
                      >
                        <div className="mb-2.5 flex items-start justify-between gap-2">
                          <ImagenSegura url={p.imagenes[0]?.url} alt={p.nombre} className="size-12 rounded-lg" />
                          {p.tipo === "SERVICIO" ? (
                            <Insignia tono="azul">Servicio</Insignia>
                          ) : (
                            <Insignia tono={stockDisp <= 0 ? "rojo" : v.stock?.estado === "BAJO" ? "ambar" : "verde"}>
                              {cantidad(v.stock?.disponible ?? "0")}
                            </Insignia>
                          )}
                        </div>
                        <p className="line-clamp-2 text-sm font-medium text-tinta group-hover:text-marca">{titulo}</p>
                        {v.nombre && v.nombre !== "Principal" && (
                          <p className="mt-0.5 truncate text-xs text-tenue">{v.nombre}</p>
                        )}
                        <p className="mt-auto pt-2 text-base font-semibold tabular-nums text-marca">{soles(precio)}</p>
                      </button>
                    );
                  }),
              )}
            </div>
          )}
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

      {modalCliente && (
        <ModalSeleccionCliente
          onElegir={(c) => {
            setCliente(c);
            setModalCliente(false);
          }}
          onCerrar={() => setModalCliente(false)}
        />
      )}

      {modalCobro && (
        <CobroModal
          lineas={carrito}
          descuentoGlobal={descG}
          total={total}
          cliente={cliente}
          turnoId={turnoActivo?.id}
          metodos={metodosActivos}
          observaciones={observaciones}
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

      {ventaCreada && (
        <>
          <TicketImpresion venta={ventaCreada} empresa={empresa.data} />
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
              <div className="flex flex-wrap justify-center gap-2 pt-2">
                <Boton type="button" variante="secundario" onClick={() => window.print()}>
                  <Printer className="size-4" /> Imprimir ticket
                </Boton>
                <a
                  href={enlaceWhatsAppTicket(ventaCreada, empresa.data?.nombre_comercial ?? "Cultura Fit", ultimoTelefonoCliente)}
                  target="_blank"
                  rel="noreferrer"
                  className="inline-flex items-center gap-2 rounded-lg border border-borde bg-superficie px-3.5 py-2 text-sm font-medium text-tinta hover:bg-superficie-alt"
                >
                  <MessageCircle className="size-4 text-emerald-600" /> Enviar WhatsApp
                </a>
                <Boton type="button" onClick={() => setVentaCreada(null)}>Nueva venta</Boton>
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

  async function consultarDni() {
    setAvisoDni(null);
    try {
      const r = await ok(api.GET("/consultas/dni/{numero}", { params: { path: { numero: dni } } }));
      setNombre(r.nombre_razon_social);
      setAvisoDni(`RENIEC: ${r.nombre_razon_social}`);
    } catch (e) {
      setAvisoDni(e instanceof ErrorApi ? e.message : "No se pudo consultar DNI");
    }
  }

  async function guardarNuevo(e: React.FormEvent) {
    e.preventDefault();
    setCreando(true);
    setErrCrear(null);
    try {
      const c = await ok(
        api.POST("/clientes", {
          params: { header: cabecera },
          body: {
            id: uuidv7(),
            tipo_documento: dni ? "1" : "0",
            numero_documento: dni || undefined,
            nombre_razon_social: nombre.trim(),
            telefono: tel.trim() || undefined,
            fuente_datos: avisoDni?.startsWith("RENIEC") ? "RENIEC" : "MANUAL",
          },
        }),
      );
      onElegir(c);
    } catch (err) {
      setErrCrear(err);
    } finally {
      setCreando(false);
    }
  }

  return (
    <Modal titulo={crear ? "Nuevo cliente rápido" : "Seleccionar cliente"} onCerrar={onCerrar}>
      {crear ? (
        <form onSubmit={guardarNuevo} className="space-y-4">
          <Campo etiqueta="DNI (opcional)">
            <div className="flex gap-2">
              <input value={dni} onChange={(e) => setDni(e.target.value)} maxLength={8} inputMode="numeric" className={campo} placeholder="8 dígitos" />
              <Boton type="button" variante="secundario" disabled={!/^\d{8}$/.test(dni)} onClick={consultarDni}>RENIEC</Boton>
            </div>
          </Campo>
          {avisoDni && <p className="text-xs text-tenue">{avisoDni}</p>}
          <Campo etiqueta="Nombre completo"><input required minLength={2} value={nombre} onChange={(e) => setNombre(e.target.value)} className={campo} /></Campo>
          <Campo etiqueta="WhatsApp / Teléfono (opcional)"><input value={tel} onChange={(e) => setTel(e.target.value)} className={campo} /></Campo>
          {errCrear ? <p className="text-xs text-red-600">{errCrear instanceof Error ? errCrear.message : "Error"}</p> : null}
          <div className="flex justify-end gap-2">
            <Boton type="button" variante="secundario" onClick={() => setCrear(false)}>Volver</Boton>
            <Boton type="submit" disabled={creando}>Guardar y usar</Boton>
          </div>
        </form>
      ) : (
        <div className="space-y-4">
          <div className="flex gap-2">
            <input value={q} onChange={(e) => setQ(e.target.value)} placeholder="Buscar por nombre o documento…" className={`${campo} flex-1`} />
            <Boton type="button" variante="secundario" onClick={() => setCrear(true)}><UserPlus className="size-4" /> Nuevo</Boton>
          </div>
          {lista.isPending ? (
            <Cargando />
          ) : (lista.data?.data.length ?? 0) === 0 ? (
            <Vacio texto="Sin clientes encontrados" />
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
