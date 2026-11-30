"use client";

import { useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { ChevronDown, ChevronRight, Pencil, Plus, Receipt, Search, SearchCheck, Trash2, Users } from "lucide-react";
import { api, ok, ErrorApi } from "@/lib/api/cliente";
import type { components } from "@/lib/api/esquema";
import { useAccion } from "@/lib/acciones";
import { usePaginado, useSucursal } from "@/lib/hooks";
import { tienePermiso } from "@/lib/sesion";
import { uuidv7 } from "@/lib/uuid";
import { cantidad, fechaHora, soles } from "@/lib/formato";
import { PaginaAnimada } from "@/components/animacion";
import { Campo, FormularioAccion, Modal, aDinero, campo } from "@/components/formulario";
import { Boton, Cargando, EsqueletoTabla, Encabezado, Insignia, Kpi, MensajeError, Tarjeta, Vacio, estiloCampo, estiloTabla } from "@/components/ui";

type Cliente = components["schemas"]["Cliente"];
type TipoDoc = components["schemas"]["TipoDocumentoIdentidad"];
type VentaResumen = components["schemas"]["VentaResumen"];

const TIPOS_DOC: Record<string, string> = { "1": "DNI", "6": "RUC", "4": "Carné de extranjería", "7": "Pasaporte", A: "Cédula diplomática", "0": "Sin documento" };
const INVALIDAR = ["clientes", "clientes-kpis", "dashboard"];

export default function PaginaClientes() {
  const { sesion } = useSucursal();
  const [texto, setTexto] = useState("");
  const [busqueda, setBusqueda] = useState("");
  const [dialogo, setDialogo] = useState<{ cliente?: Cliente } | null>(null);
  const [detalle, setDetalle] = useState<Cliente | null>(null);
  const [eliminar, setEliminar] = useState<Cliente | null>(null);
  const puedeEditar = tienePermiso(sesion, "clientes.editar");

  const kpis = useQuery({ queryKey: ["clientes-kpis"], queryFn: () => ok(api.GET("/clientes/kpis")) });
  const lista = usePaginado(["clientes", busqueda], (cursor) =>
    ok(api.GET("/clientes", { params: { query: { q: busqueda || undefined, limit: 25, cursor } } })));

  return (
    <PaginaAnimada>
      <Encabezado titulo="Clientes" descripcion="Cartera de la empresa con su historial de compras (compartida entre sucursales)"
        acciones={tienePermiso(sesion, "clientes.crear") && <Boton onClick={() => setDialogo({})}><Plus className="size-4" /> Nuevo cliente</Boton>} />
      <div className="mb-6 grid gap-4 sm:grid-cols-3">
        <Kpi etiqueta="Clientes" valor={kpis.data?.total ?? "…"} />
        <Kpi etiqueta="Nuevos este mes" valor={kpis.data?.nuevos_mes ?? "…"} />
        <Kpi etiqueta="Recurrentes" valor={kpis.data?.recurrentes ?? "…"} detalle="Dos o más compras" />
      </div>

      <Tarjeta>
        <form className="mb-5 flex flex-wrap items-end gap-3" onSubmit={(e) => { e.preventDefault(); setBusqueda(texto.trim()); }}>
          <label className="min-w-56 flex-1 space-y-1 text-xs text-tenue">Buscar
            <div className="relative">
              <Search className="pointer-events-none absolute left-3 top-1/2 size-4 -translate-y-1/2 text-tenue" aria-hidden />
              <input value={texto} onChange={(e) => setTexto(e.target.value)} placeholder="Nombre, documento o teléfono" className={`${estiloCampo} block w-full pl-9`} />
            </div>
          </label>
          <Boton type="submit">Buscar</Boton>
        </form>

        {lista.isPending ? <EsqueletoTabla /> : lista.error ? <MensajeError error={lista.error} /> : lista.filas.length === 0 ? (
          busqueda ? (
            <Vacio
              texto="No hay clientes con esos filtros"
              accion={<Boton variante="secundario" onClick={() => { setTexto(""); setBusqueda(""); }}>Limpiar filtros</Boton>}
            />
          ) : (
            <Vacio
              icono={Users}
              titulo="Registra tu primer cliente"
              texto="Guarda sus datos para emitir comprobantes, enviarles el ticket y ver su historial de compras."
              accion={tienePermiso(sesion, "clientes.crear") && <Boton onClick={() => setDialogo({})}><Plus className="size-4" /> Nuevo cliente</Boton>}
            />
          )
        ) : (
          <div className={estiloTabla.contenedor}>
            <table className={estiloTabla.tabla}>
              <thead><tr>
                <th className={estiloTabla.th}>Cliente</th><th className={estiloTabla.th}>Documento</th><th className={estiloTabla.th}>Contacto</th>
                <th className={`${estiloTabla.th} text-right`}>Compras</th><th className={`${estiloTabla.th} text-right`}>Total comprado</th>
                <th className={`${estiloTabla.th} text-right`}>Deuda</th><th className={estiloTabla.th}>Última compra</th>
                {puedeEditar && <th className={`${estiloTabla.th} text-right`}>Acciones</th>}
              </tr></thead>
              <tbody>
                {lista.filas.map((c) => (
                  <tr key={c.id} className={`${estiloTabla.fila} cursor-pointer`} onClick={() => setDetalle(c)} title="Ver sus compras">
                    <td className={estiloTabla.td}>
                      <p className="font-medium">{c.nombre_razon_social}</p>
                      <div className="mt-0.5 flex gap-1">
                        {c.metricas?.es_recurrente && <Insignia tono="verde">Recurrente</Insignia>}
                        {!c.activo && <Insignia>Inactivo</Insignia>}
                      </div>
                    </td>
                    <td className={estiloTabla.td}>{c.numero_documento ? <><span className="text-xs text-tenue">{TIPOS_DOC[c.tipo_documento]}</span> <span className="font-mono">{c.numero_documento}</span></> : <span className="text-tenue">—</span>}</td>
                    <td className={estiloTabla.td}>{c.telefono ?? "—"}{c.email && <p className="text-xs text-tenue">{c.email}</p>}</td>
                    <td className={`${estiloTabla.td} text-right tabular-nums`}>{c.metricas?.compras ?? 0}</td>
                    <td className={`${estiloTabla.td} text-right tabular-nums`}>{soles(c.metricas?.total_comprado)}</td>
                    <td className={`${estiloTabla.td} text-right tabular-nums ${Number(c.metricas?.deuda ?? 0) > 0 ? "font-medium text-red-700 dark:text-red-400" : ""}`}>{soles(c.metricas?.deuda)}</td>
                    <td className={estiloTabla.td}>{fechaHora(c.metricas?.ultima_compra)}</td>
                    {puedeEditar && (
                      <td className={`${estiloTabla.td} text-right`} onClick={(e) => e.stopPropagation()}>
                        <div className="inline-flex gap-1">
                          <button type="button" onClick={() => setDialogo({ cliente: c })} aria-label={`Editar ${c.nombre_razon_social}`}
                            className="rounded-md p-1.5 text-tenue hover:bg-superficie-alt hover:text-tinta"><Pencil className="size-4" /></button>
                          <button type="button" onClick={() => setEliminar(c)} aria-label={`Eliminar ${c.nombre_razon_social}`}
                            className="rounded-md p-1.5 text-tenue hover:bg-red-50 hover:text-red-600 dark:hover:bg-red-950/40"><Trash2 className="size-4" /></button>
                        </div>
                      </td>
                    )}
                  </tr>
                ))}
              </tbody>
            </table>
            {lista.hasNextPage && <div className="flex justify-center p-4"><Boton variante="secundario" onClick={() => lista.fetchNextPage()}>Cargar más</Boton></div>}
          </div>
        )}
      </Tarjeta>

      {dialogo && <FormCliente cliente={dialogo.cliente} onCerrar={() => setDialogo(null)} />}
      {detalle && (
        <DetalleCliente
          cliente={detalle}
          puedeEditar={puedeEditar}
          onEditar={() => { setDialogo({ cliente: detalle }); setDetalle(null); }}
          onEliminar={() => { setEliminar(detalle); setDetalle(null); }}
          onCerrar={() => setDetalle(null)}
        />
      )}
      {eliminar && <EliminarCliente cliente={eliminar} onCerrar={() => setEliminar(null)} />}
    </PaginaAnimada>
  );
}

const ESTADO_VENTA: Record<string, { texto: string; tono: "verde" | "ambar" | "rojo" | "gris" }> = {
  COMPLETADA: { texto: "Completada", tono: "verde" },
  ANULADA: { texto: "Anulada", tono: "rojo" },
  DEVUELTA: { texto: "Devuelta", tono: "gris" },
  DEVUELTA_PARCIAL: { texto: "Dev. parcial", tono: "ambar" },
};

/** Ficha del cliente con sus compras en todas las sucursales a las que tienes acceso. */
function DetalleCliente({ cliente: c, puedeEditar, onEditar, onEliminar, onCerrar }: {
  cliente: Cliente; puedeEditar: boolean; onEditar: () => void; onEliminar: () => void; onCerrar: () => void;
}) {
  const compras = usePaginado(["cliente-compras", c.id], (cursor) =>
    ok(api.GET("/clientes/{id}/compras", { params: { path: { id: c.id }, query: { limit: 20, cursor } } })));
  const [abierta, setAbierta] = useState<string | null>(null);

  return (
    <Modal titulo={c.nombre_razon_social} descripcion="Datos del cliente y sus compras en todas tus sucursales" onCerrar={onCerrar} ancho="max-w-3xl">
      <div className="space-y-5">
        <div className="grid gap-3 rounded-xl border border-borde bg-superficie-alt/40 p-4 text-sm sm:grid-cols-2">
          <Dato etiqueta="Documento" valor={c.numero_documento ? `${TIPOS_DOC[c.tipo_documento]} ${c.numero_documento}` : "—"} />
          <Dato etiqueta="Teléfono" valor={c.telefono ?? "—"} />
          <Dato etiqueta="Correo" valor={c.email ?? "—"} />
          <Dato etiqueta="Dirección" valor={c.direccion ?? "—"} />
          {c.notas && <Dato etiqueta="Notas" valor={c.notas} />}
        </div>
        <div className="grid grid-cols-3 gap-3">
          <Kpi etiqueta="Compras" valor={c.metricas?.compras ?? 0} />
          <Kpi etiqueta="Total comprado" valor={soles(c.metricas?.total_comprado)} />
          <Kpi etiqueta="Deuda" valor={soles(c.metricas?.deuda)} />
        </div>

        <div>
          <h3 className="mb-2 text-sm font-semibold text-tinta">Historial de compras</h3>
          {compras.isPending ? <EsqueletoTabla filas={3} columnas={4} /> : compras.error ? <MensajeError error={compras.error} /> : compras.filas.length === 0 ? (
            <Vacio icono={Receipt} texto="Este cliente aún no tiene compras registradas" />
          ) : (
            <ul className="divide-y divide-borde rounded-xl border border-borde">
              {compras.filas.map((v) => (
                <li key={v.id}>
                  <button type="button" onClick={() => setAbierta(abierta === v.id ? null : v.id)}
                    className="flex w-full items-center gap-3 px-3 py-2.5 text-left text-sm hover:bg-superficie-alt/60">
                    {abierta === v.id ? <ChevronDown className="size-4 shrink-0 text-tenue" /> : <ChevronRight className="size-4 shrink-0 text-tenue" />}
                    <div className="min-w-0 flex-1">
                      <p className="font-medium text-tinta"><span className="font-mono">{v.numero_completo}</span> · {fechaHora(v.fecha_emision)}</p>
                      <p className="text-xs text-tenue">{v.sucursal ?? "—"} · {v.cantidad_items} producto(s) · atendió {v.usuario}</p>
                    </div>
                    <div className="text-right">
                      <p className="font-semibold tabular-nums">{soles(v.total)}</p>
                      {Number(v.saldo_pendiente ?? 0) > 0 && <p className="text-xs text-red-700 dark:text-red-400">Debe {soles(v.saldo_pendiente)}</p>}
                    </div>
                    <Insignia tono={ESTADO_VENTA[v.estado]?.tono ?? "gris"}>{ESTADO_VENTA[v.estado]?.texto ?? v.estado}</Insignia>
                  </button>
                  {abierta === v.id && <LineasCompra venta={v} />}
                </li>
              ))}
            </ul>
          )}
          {compras.hasNextPage && <div className="flex justify-center pt-3"><Boton variante="secundario" onClick={() => compras.fetchNextPage()}>Cargar más</Boton></div>}
        </div>

        <div className="flex flex-wrap justify-between gap-2 border-t border-borde pt-4">
          {puedeEditar ? (
            <div className="flex gap-2">
              <Boton variante="secundario" onClick={onEditar}><Pencil className="size-4" /> Editar</Boton>
              <Boton variante="peligro" onClick={onEliminar}><Trash2 className="size-4" /> Eliminar</Boton>
            </div>
          ) : <span />}
          <Boton variante="secundario" onClick={onCerrar}>Cerrar</Boton>
        </div>
      </div>
    </Modal>
  );
}

function Dato({ etiqueta, valor }: { etiqueta: string; valor: string }) {
  return (
    <div className="min-w-0">
      <p className="text-xs text-tenue">{etiqueta}</p>
      <p className="truncate text-tinta">{valor}</p>
    </div>
  );
}

/** Productos de una compra (se piden a la sucursal donde se hizo la venta). */
function LineasCompra({ venta }: { venta: VentaResumen }) {
  const q = useQuery({
    queryKey: ["venta", venta.id],
    queryFn: () => ok(api.GET("/ventas/{id}", {
      params: { path: { id: venta.id }, header: { "X-Sucursal-Id": venta.sucursal_id ?? "" } },
    })),
  });
  if (q.isPending) return <div className="px-10 pb-3"><Cargando /></div>;
  if (q.error) return <div className="px-10 pb-3"><MensajeError error={q.error} /></div>;
  return (
    <ul className="space-y-1 px-10 pb-3 text-sm">
      {q.data.lineas.map((l) => (
        <li key={l.id} className="flex justify-between gap-3">
          <span className="min-w-0 truncate text-tinta">{cantidad(l.cantidad)} × {l.descripcion}</span>
          <span className="shrink-0 tabular-nums text-tenue">{soles(l.total)}</span>
        </li>
      ))}
    </ul>
  );
}

function EliminarCliente({ cliente, onCerrar }: { cliente: Cliente; onCerrar: () => void }) {
  const accion = useAccion(
    () => ok(api.DELETE("/clientes/{id}", { params: { path: { id: cliente.id } } })),
    { invalidar: INVALIDAR, exito: `Cliente «${cliente.nombre_razon_social}» eliminado`, alTerminar: onCerrar },
  );
  return (
    <Modal titulo={`Eliminar «${cliente.nombre_razon_social}»`} descripcion="Deja de aparecer en la lista y al vender. Sus compras pasadas se conservan en el historial." onCerrar={onCerrar}>
      <FormularioAccion onEnviar={() => accion.mutate(undefined)} onCancelar={onCerrar} enviando={accion.isPending} error={accion.error} textoEnviar="Eliminar" peligro>
        {Number(cliente.metricas?.deuda ?? 0) > 0 ? (
          <p className="text-sm text-red-700 dark:text-red-400">Tiene una deuda de {soles(cliente.metricas?.deuda)}: cóbrala antes de eliminarlo.</p>
        ) : (
          <p className="text-sm">Si solo quieres ocultarlo por un tiempo, edítalo y desmarca «Activo».</p>
        )}
      </FormularioAccion>
    </Modal>
  );
}

function FormCliente({ cliente, onCerrar }: { cliente?: Cliente; onCerrar: () => void }) {
  const { cabecera } = useSucursal();
  const [f, setF] = useState({
    tipo: (cliente?.tipo_documento ?? "1") as TipoDoc, numero: cliente?.numero_documento ?? "", nombre: cliente?.nombre_razon_social ?? "",
    telefono: cliente?.telefono ?? "", email: cliente?.email ?? "", direccion: cliente?.direccion ?? "",
    limite: cliente?.limite_credito ?? "0.00", notas: cliente?.notas ?? "", activo: cliente?.activo ?? true,
    fuente: (cliente?.fuente_datos ?? "MANUAL") as "MANUAL" | "RENIEC",
  });
  const [aviso, setAviso] = useState<string | null>(null);
  const [consultando, setConsultando] = useState(false);
  // Nombre, dirección y notas se guardan en mayúsculas (el backend también lo aplica)
  const MAYUS = new Set<keyof typeof f>(["nombre", "direccion", "notas"]);
  const set = (k: keyof typeof f) => (e: React.ChangeEvent<HTMLInputElement | HTMLSelectElement | HTMLTextAreaElement>) =>
    setF({ ...f, [k]: MAYUS.has(k) ? e.target.value.toUpperCase() : e.target.value });
  const consultable = f.tipo === "1" && /^\d{8}$/.test(f.numero);

  async function consultar() {
    setConsultando(true);
    setAviso(null);
    try {
      const r = await ok(api.GET("/consultas/dni/{numero}", { params: { path: { numero: f.numero } } }));
      setF({ ...f, nombre: r.nombre_razon_social.toUpperCase(), direccion: (r.direccion ?? f.direccion).toUpperCase(), fuente: r.fuente });
      setAviso(`Datos de ${r.fuente}${r.desde_cache ? " (caché)" : ""}`);
    } catch (e) {
      setAviso(e instanceof ErrorApi && e.status === 503 ? "La consulta RENIEC aún no está configurada: escribe los datos a mano." : e instanceof Error ? e.message : "No se pudo consultar");
    } finally {
      setConsultando(false);
    }
  }

  const body = {
    tipo_documento: f.tipo, numero_documento: f.numero || undefined, nombre_razon_social: f.nombre,
    telefono: f.telefono || undefined, email: f.email || undefined, direccion: f.direccion || undefined,
    limite_credito: aDinero(f.limite || "0"), notas: f.notas || undefined, fuente_datos: f.fuente,
  };
  const accion = useAccion(
    () => cliente
      ? ok(api.PATCH("/clientes/{id}", { params: { path: { id: cliente.id } }, body: { ...body, activo: f.activo } }))
      : ok(api.POST("/clientes", { params: { header: cabecera }, body: { ...body, id: uuidv7() } })),
    { invalidar: INVALIDAR, exito: (c) => `Cliente «${c.nombre_razon_social}» ${cliente ? "actualizado" : "guardado"}`, alTerminar: onCerrar },
  );

  return (
    <Modal titulo={cliente ? "Editar cliente" : "Nuevo cliente"} onCerrar={onCerrar} ancho="max-w-2xl">
      <FormularioAccion onEnviar={() => accion.mutate(undefined)} onCancelar={onCerrar} enviando={accion.isPending} error={accion.error} textoEnviar="Guardar">
        <div className="grid gap-4 sm:grid-cols-3">
          <Campo etiqueta="Documento">
            <select value={f.tipo} onChange={set("tipo")} className={campo}>
              {Object.entries(TIPOS_DOC).map(([v, t]) => <option key={v} value={v}>{t}</option>)}
            </select>
          </Campo>
          <Campo etiqueta="Número" className="sm:col-span-2">
            <div className="flex gap-2">
              <input value={f.numero} onChange={set("numero")} maxLength={15} disabled={f.tipo === "0"} className={campo} inputMode={f.tipo === "1" || f.tipo === "6" ? "numeric" : "text"} />
              {f.tipo === "1" && (
                <button type="button" onClick={consultar} disabled={!consultable || consultando}
                  className="inline-flex shrink-0 items-center gap-1.5 rounded-lg border border-borde px-3 text-sm font-medium hover:bg-fondo disabled:opacity-50">
                  <SearchCheck className="size-4" /> RENIEC
                </button>
              )}
            </div>
          </Campo>
        </div>
        {aviso && <p className="rounded-lg bg-fondo px-3 py-2 text-xs text-tenue">{aviso}</p>}
        <Campo etiqueta={f.tipo === "6" ? "Razón social" : "Nombre completo"}><input required minLength={2} maxLength={200} value={f.nombre} onChange={set("nombre")} className={campo} /></Campo>
        <div className="grid gap-4 sm:grid-cols-2">
          <Campo etiqueta="Teléfono / WhatsApp"><input value={f.telefono} onChange={set("telefono")} maxLength={20} inputMode="tel" className={campo} /></Campo>
          <Campo etiqueta="Correo"><input type="email" value={f.email} onChange={set("email")} className={campo} /></Campo>
        </div>
        <Campo etiqueta="Dirección"><input value={f.direccion} onChange={set("direccion")} maxLength={300} className={campo} /></Campo>
        <div className="grid gap-4 sm:grid-cols-2">
          <Campo etiqueta="Notas"><input value={f.notas} onChange={set("notas")} maxLength={500} className={campo} placeholder="Ej.: prefiere Yape" /></Campo>
        </div>
        {cliente && (
          <label className="flex items-center gap-2 text-sm">
            <input type="checkbox" checked={f.activo} onChange={(e) => setF({ ...f, activo: e.target.checked })} className="size-4 accent-marca" /> Activo
          </label>
        )}
      </FormularioAccion>
    </Modal>
  );
}
