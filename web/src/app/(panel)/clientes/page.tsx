"use client";

import { useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { Plus, Search, SearchCheck, Users } from "lucide-react";
import { api, ok, ErrorApi } from "@/lib/api/cliente";
import type { components } from "@/lib/api/esquema";
import { useAccion } from "@/lib/acciones";
import { usePaginado, useSucursal } from "@/lib/hooks";
import { tienePermiso } from "@/lib/sesion";
import { uuidv7 } from "@/lib/uuid";
import { fechaHora, soles } from "@/lib/formato";
import { PaginaAnimada } from "@/components/animacion";
import { Campo, FormularioAccion, Modal, aDinero, campo } from "@/components/formulario";
import { Boton, EsqueletoTabla, Encabezado, Insignia, Kpi, MensajeError, Tarjeta, Vacio, estiloCampo, estiloTabla } from "@/components/ui";

type Cliente = components["schemas"]["Cliente"];
type TipoDoc = components["schemas"]["TipoDocumentoIdentidad"];

const TIPOS_DOC: Record<string, string> = { "1": "DNI", "6": "RUC", "4": "Carné de extranjería", "7": "Pasaporte", A: "Cédula diplomática", "0": "Sin documento" };

export default function PaginaClientes() {
  const { sesion } = useSucursal();
  const [texto, setTexto] = useState("");
  const [busqueda, setBusqueda] = useState("");
  const [conDeuda, setConDeuda] = useState(false);
  const [dialogo, setDialogo] = useState<{ cliente?: Cliente } | null>(null);
  const puedeEditar = tienePermiso(sesion, "clientes.editar");

  const kpis = useQuery({ queryKey: ["clientes-kpis"], queryFn: () => ok(api.GET("/clientes/kpis")) });
  const lista = usePaginado(["clientes", busqueda, conDeuda], (cursor) =>
    ok(api.GET("/clientes", { params: { query: { q: busqueda || undefined, con_deuda: conDeuda || undefined, limit: 25, cursor } } })));

  return (
    <PaginaAnimada>
      <Encabezado titulo="Clientes" descripcion="Cartera de la empresa con sus compras y saldos (compartida entre sucursales)"
        acciones={tienePermiso(sesion, "clientes.crear") && <Boton onClick={() => setDialogo({})}><Plus className="size-4" /> Nuevo cliente</Boton>} />
      <div className="mb-6 grid gap-4 sm:grid-cols-2 xl:grid-cols-4">
        <Kpi etiqueta="Clientes" valor={kpis.data?.total ?? "…"} />
        <Kpi etiqueta="Nuevos este mes" valor={kpis.data?.nuevos_mes ?? "…"} />
        <Kpi etiqueta="Recurrentes" valor={kpis.data?.recurrentes ?? "…"} detalle="Dos o más compras" />
        <Kpi etiqueta="Con deuda" valor={kpis.data?.con_deuda ?? "…"} detalle="Ventas al crédito pendientes" />
      </div>

      <Tarjeta>
        <form className="mb-5 flex flex-wrap items-end gap-3" onSubmit={(e) => { e.preventDefault(); setBusqueda(texto.trim()); }}>
          <label className="min-w-56 flex-1 space-y-1 text-xs text-tenue">Buscar
            <div className="relative">
              <Search className="pointer-events-none absolute left-3 top-1/2 size-4 -translate-y-1/2 text-tenue" aria-hidden />
              <input value={texto} onChange={(e) => setTexto(e.target.value)} placeholder="Nombre, documento o teléfono" className={`${estiloCampo} block w-full pl-9`} />
            </div>
          </label>
          <label className="flex items-center gap-2 pb-2 text-sm">
            <input type="checkbox" checked={conDeuda} onChange={(e) => setConDeuda(e.target.checked)} className="size-4 accent-marca" /> Solo con deuda
          </label>
          <Boton type="submit">Buscar</Boton>
        </form>

        {lista.isPending ? <EsqueletoTabla /> : lista.error ? <MensajeError error={lista.error} /> : lista.filas.length === 0 ? (
          busqueda || conDeuda ? (
            <Vacio
              texto="No hay clientes con esos filtros"
              accion={<Boton variante="secundario" onClick={() => { setTexto(""); setBusqueda(""); setConDeuda(false); }}>Limpiar filtros</Boton>}
            />
          ) : (
            <Vacio
              icono={Users}
              titulo="Registra tu primer cliente"
              texto="Guarda sus datos para emitir comprobantes, vender a crédito y ver su historial de compras."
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
              </tr></thead>
              <tbody>
                {lista.filas.map((c) => (
                  <tr key={c.id} className={`${estiloTabla.fila} ${puedeEditar ? "cursor-pointer" : ""}`} onClick={() => puedeEditar && setDialogo({ cliente: c })}>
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
                  </tr>
                ))}
              </tbody>
            </table>
            {lista.hasNextPage && <div className="flex justify-center p-4"><Boton variante="secundario" onClick={() => lista.fetchNextPage()}>Cargar más</Boton></div>}
          </div>
        )}
      </Tarjeta>

      {dialogo && <FormCliente cliente={dialogo.cliente} onCerrar={() => setDialogo(null)} />}
    </PaginaAnimada>
  );
}

function FormCliente({ cliente, onCerrar }: { cliente?: Cliente; onCerrar: () => void }) {
  const { cabecera, sesion } = useSucursal();
  const [f, setF] = useState({
    tipo: (cliente?.tipo_documento ?? "1") as TipoDoc, numero: cliente?.numero_documento ?? "", nombre: cliente?.nombre_razon_social ?? "",
    telefono: cliente?.telefono ?? "", email: cliente?.email ?? "", direccion: cliente?.direccion ?? "",
    limite: cliente?.limite_credito ?? "0.00", notas: cliente?.notas ?? "", activo: cliente?.activo ?? true,
    fuente: (cliente?.fuente_datos ?? "MANUAL") as "MANUAL" | "RENIEC",
  });
  const [aviso, setAviso] = useState<string | null>(null);
  const [consultando, setConsultando] = useState(false);
  const set = (k: keyof typeof f) => (e: React.ChangeEvent<HTMLInputElement | HTMLSelectElement | HTMLTextAreaElement>) => setF({ ...f, [k]: e.target.value });
  const consultable = f.tipo === "1" && /^\d{8}$/.test(f.numero);

  async function consultar() {
    setConsultando(true);
    setAviso(null);
    try {
      const r = await ok(api.GET("/consultas/dni/{numero}", { params: { path: { numero: f.numero } } }));
      setF({ ...f, nombre: r.nombre_razon_social, direccion: r.direccion ?? f.direccion, fuente: r.fuente });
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
    { invalidar: ["clientes", "clientes-kpis", "dashboard"], exito: (c) => `Cliente «${c.nombre_razon_social}» ${cliente ? "actualizado" : "guardado"}`, alTerminar: onCerrar },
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
          {tienePermiso(sesion, "ventas.credito") && (
            <Campo etiqueta="Límite de crédito (S/)" ayuda="0 = sin crédito"><input inputMode="decimal" value={f.limite} onChange={set("limite")} className={campo} /></Campo>
          )}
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
