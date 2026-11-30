"use client";

import { useEffect, useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { CreditCard, MapPin, Pencil, Plus, X } from "lucide-react";
import { api, ok } from "@/lib/api/cliente";
import type { components } from "@/lib/api/esquema";
import { useAccion } from "@/lib/acciones";
import { actualizarPerfil } from "@/lib/sesion";
import { Campo, FormularioAccion, Modal, campo } from "@/components/formulario";
import { Boton, Cargando, Insignia, Interruptor, MensajeError, Tarjeta, estiloTabla } from "@/components/ui";

type Sucursal = components["schemas"]["Sucursal"];
type Ubigeo = components["schemas"]["Ubigeo"];

/** Mismo formato que la API usa en `localidad` y en el ticket. */
const localidadDe = (u: Ubigeo) => `${u.distrito} - ${u.provincia} - ${u.departamento}`;

export function SeccionSucursales() {
  const [modal, setModal] = useState<{ item?: Sucursal } | null>(null);
  const [metodosSuc, setMetodosSuc] = useState<Sucursal | null>(null);

  const lista = useQuery({
    queryKey: ["sucursales-admin"],
    queryFn: () => ok(api.GET("/sucursales", { params: { query: { todas: true } } })),
  });
  const filas = lista.data?.data ?? [];

  return (
    <Tarjeta
      titulo="Sucursales de la empresa"
      acciones={<Boton onClick={() => setModal({})}><Plus className="size-4" /> Nueva sucursal</Boton>}
    >
      {lista.isPending ? <Cargando /> : lista.error ? <MensajeError error={lista.error} /> : (
        <div className={estiloTabla.contenedor}>
          <table className={estiloTabla.tabla}>
            <thead>
              <tr>
                <th className={estiloTabla.th}>Código</th>
                <th className={estiloTabla.th}>Sucursal</th>
                <th className={estiloTabla.th}>Dirección / Ubigeo</th>
                <th className={estiloTabla.th}>Contacto</th>
                <th className={estiloTabla.th}>Estado</th>
                <th className={estiloTabla.th}><span className="sr-only">Acciones</span></th>
              </tr>
            </thead>
            <tbody>
              {filas.map((s) => (
                <tr key={s.id} className={estiloTabla.fila}>
                  <td className={`${estiloTabla.td} font-mono text-xs`}>{s.codigo}</td>
                  <td className={estiloTabla.td}>
                    <span className="font-medium text-tinta">{s.nombre}</span>
                    {s.es_principal && <span className="ml-2"><Insignia tono="azul">Principal</Insignia></span>}
                  </td>
                  <td className={estiloTabla.td}>
                    <span>{s.direccion ?? "—"}</span>
                    {s.localidad && <p className="text-xs text-tenue">{s.localidad}</p>}
                  </td>
                  <td className={estiloTabla.td}>
                    <span>{s.telefono ?? "—"}</span>
                    {s.email && <p className="text-xs text-tenue">{s.email}</p>}
                  </td>
                  <td className={estiloTabla.td}><Insignia tono={s.activo ? "verde" : "gris"}>{s.activo ? "Activa" : "Inactiva"}</Insignia></td>
                  <td className={`${estiloTabla.td} text-right`}>
                    <div className="flex justify-end gap-1">
                      <button type="button" onClick={() => setMetodosSuc(s)} className="inline-flex items-center gap-1 rounded-md border border-borde px-2 py-1 text-xs font-medium text-tinta hover:bg-superficie-alt">
                        <CreditCard className="size-3.5" /> Métodos
                      </button>
                      <button type="button" onClick={() => setModal({ item: s })} className="rounded p-1.5 text-tenue hover:bg-superficie-alt hover:text-tinta" aria-label={`Editar ${s.nombre}`}>
                        <Pencil className="size-4" />
                      </button>
                    </div>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}

      {modal && <FormSucursal key={modal.item?.id ?? "nueva"} sucursal={modal.item} onCerrar={() => setModal(null)} />}
      {metodosSuc && <ModalMetodosSucursal key={metodosSuc.id} sucursal={metodosSuc} onCerrar={() => setMetodosSuc(null)} />}
    </Tarjeta>
  );
}

function FormSucursal({ sucursal, onCerrar }: { sucursal?: Sucursal; onCerrar: () => void }) {
  const [f, setF] = useState({
    codigo: sucursal?.codigo ?? "",
    nombre: sucursal?.nombre ?? "",
    direccion: sucursal?.direccion ?? "",
    ubigeo: sucursal?.ubigeo ?? "",
    localidad: sucursal?.localidad ?? "",
    telefono: sucursal?.telefono ?? "",
    email: sucursal?.email ?? "",
    esPrincipal: sucursal?.es_principal ?? false,
    activo: sucursal?.activo ?? true,
  });

  const accion = useAccion(
    () =>
      sucursal
        ? ok(
            api.PATCH("/sucursales/{id}", {
              params: { path: { id: sucursal.id } },
              // Vacío ("") quita el dato: así el ticket deja de mostrarlo
              body: {
                codigo: f.codigo.trim().toUpperCase(),
                nombre: f.nombre.trim(),
                direccion: f.direccion.trim(),
                ubigeo: f.ubigeo,
                telefono: f.telefono.trim(),
                email: f.email.trim(),
                es_principal: f.esPrincipal,
                activo: f.activo,
              },
            }),
          )
        : ok(
            api.POST("/sucursales", {
              body: {
                codigo: f.codigo.trim().toUpperCase(),
                nombre: f.nombre.trim(),
                direccion: f.direccion.trim() || undefined,
                ubigeo: f.ubigeo || undefined,
                telefono: f.telefono.trim() || undefined,
                email: f.email.trim() || undefined,
                es_principal: f.esPrincipal,
              },
            }),
          ),
    {
      invalidar: ["sucursales-admin", "sucursales-lista", "suscripcion", "venta"],
      exito: sucursal ? "Sucursal actualizada: los tickets ya muestran los nuevos datos" : "Sucursal creada con caja y serie inicial",
      alTerminar: async () => {
        const perfil = await ok(api.GET("/auth/me"));
        actualizarPerfil(perfil);
        onCerrar();
      },
    },
  );

  return (
    <Modal titulo={sucursal ? `Editar · ${sucursal.nombre}` : "Nueva sucursal"} descripcion="Nombre, dirección, teléfono y correo salen en el ticket de esta sede" onCerrar={onCerrar} ancho="max-w-2xl">
      <FormularioAccion onEnviar={() => accion.mutate(undefined)} onCancelar={onCerrar} enviando={accion.isPending} error={accion.error} textoEnviar="Guardar">
        <div className="grid gap-4 sm:grid-cols-3">
          <Campo etiqueta="Código"><input required value={f.codigo} onChange={(e) => setF({ ...f, codigo: e.target.value.toUpperCase() })} maxLength={10} pattern="[A-Z0-9]{1,10}" placeholder="S04" className={`${campo} font-mono`} /></Campo>
          <Campo etiqueta="Nombre" className="sm:col-span-2"><input required minLength={2} maxLength={100} value={f.nombre} onChange={(e) => setF({ ...f, nombre: e.target.value })} className={campo} /></Campo>
        </div>
        <Campo etiqueta="Dirección"><input maxLength={300} value={f.direccion} onChange={(e) => setF({ ...f, direccion: e.target.value })} placeholder="Jr. Lima 123" className={campo} /></Campo>
        <SelectorUbigeo
          codigo={f.ubigeo}
          localidad={f.localidad}
          onCambiar={(ubigeo, localidad) => setF({ ...f, ubigeo, localidad })}
        />
        <div className="grid gap-4 sm:grid-cols-2">
          <Campo etiqueta="Teléfono"><input type="tel" maxLength={20} value={f.telefono} onChange={(e) => setF({ ...f, telefono: e.target.value })} className={campo} /></Campo>
          <Campo etiqueta="Correo"><input type="email" maxLength={254} value={f.email} onChange={(e) => setF({ ...f, email: e.target.value })} className={campo} /></Campo>
        </div>
        <label className="flex items-center gap-2 text-sm">
          <input type="checkbox" checked={f.esPrincipal} disabled={sucursal?.es_principal} onChange={(e) => setF({ ...f, esPrincipal: e.target.checked })} className="size-4 accent-marca" />
          {sucursal?.es_principal ? "Sucursal principal (marca otra como principal para cambiarla)" : "Marcar como sucursal principal"}
        </label>
        {sucursal && (
          <label className="flex items-center gap-2 text-sm">
            <input type="checkbox" checked={f.activo} disabled={sucursal.es_principal} onChange={(e) => setF({ ...f, activo: e.target.checked })} className="size-4 accent-marca" /> Sucursal activa
          </label>
        )}

        <div className="rounded-xl border border-dashed border-borde bg-superficie-alt px-4 py-3 text-center font-mono text-xs leading-relaxed text-tinta">
          <p className="mb-1 font-sans text-[11px] font-semibold uppercase tracking-wider text-tenue">Así sale en el ticket</p>
          <p className="font-bold uppercase">{f.nombre.trim() || "Nombre de la sucursal"}</p>
          {f.direccion.trim() && <p>{f.direccion.trim()}</p>}
          {f.localidad && <p>{f.localidad}</p>}
          {f.telefono.trim() && <p>Tel: {f.telefono.trim()}</p>}
          {f.email.trim() && <p>{f.email.trim()}</p>}
        </div>
      </FormularioAccion>
    </Modal>
  );
}

/** Distrito (ubigeo INEI) con búsqueda: el catálogo completo no cabe en un desplegable. */
function SelectorUbigeo({ codigo, localidad, onCambiar }: { codigo: string; localidad: string; onCambiar: (codigo: string, localidad: string) => void }) {
  const [editando, setEditando] = useState(!codigo);
  const [texto, setTexto] = useState("");
  const [buscar, setBuscar] = useState("");
  useEffect(() => {
    const t = setTimeout(() => setBuscar(texto.trim()), 250);
    return () => clearTimeout(t);
  }, [texto]);
  const resultados = useQuery({
    queryKey: ["ubigeos", buscar],
    enabled: editando && buscar.length >= 2,
    queryFn: () => ok(api.GET("/ubigeos", { params: { query: { q: buscar, limit: 20 } } })),
  });
  const lista = resultados.data?.data ?? [];

  function elegir(u: Ubigeo) {
    onCambiar(u.codigo, localidadDe(u));
    setEditando(false);
    setTexto("");
  }

  return (
    <div className="space-y-1.5">
      <span className="text-sm font-medium text-tinta">Distrito (ubigeo)</span>
      {codigo && !editando ? (
        <div className="flex flex-wrap items-center gap-2 rounded-lg border border-borde px-3 py-2 text-sm">
          <MapPin className="size-4 text-marca" />
          <span className="flex-1">{localidad || "Distrito seleccionado"} <span className="font-mono text-xs text-tenue">· {codigo}</span></span>
          <button type="button" onClick={() => setEditando(true)} className="text-xs font-medium text-marca hover:underline">Cambiar</button>
          <button type="button" onClick={() => onCambiar("", "")} className="rounded p-1 text-tenue hover:bg-superficie-alt hover:text-tinta" aria-label="Quitar distrito">
            <X className="size-3.5" />
          </button>
        </div>
      ) : (
        <div className="space-y-1.5">
          <div className="flex gap-2">
            <input
              value={texto}
              onChange={(e) => setTexto(e.target.value)}
              onKeyDown={(e) => {
                if (e.key === "Enter") {
                  e.preventDefault();
                  if (lista[0]) elegir(lista[0]);
                }
              }}
              placeholder="Escribe el distrito, provincia o código (ej.: Huamanga)"
              // Al tocar «Cambiar» el foco pasa a la búsqueda
              autoFocus={Boolean(codigo)}
              className={campo}
              aria-label="Buscar distrito"
            />
            {codigo && <Boton type="button" variante="secundario" onClick={() => setEditando(false)}>Cancelar</Boton>}
          </div>
          {buscar.length >= 2 && (
            <ul className="max-h-48 divide-y divide-borde overflow-y-auto rounded-lg border border-borde text-sm">
              {resultados.isPending ? (
                <li className="px-3 py-2 text-tenue">Buscando…</li>
              ) : lista.length === 0 ? (
                <li className="px-3 py-2 text-tenue">Sin distritos con «{buscar}»</li>
              ) : (
                lista.map((u) => (
                  <li key={u.codigo}>
                    <button type="button" onClick={() => elegir(u)} className="flex w-full items-center justify-between gap-3 px-3 py-2 text-left hover:bg-superficie-alt">
                      <span>{localidadDe(u)}</span>
                      <span className="font-mono text-xs text-tenue">{u.codigo}</span>
                    </button>
                  </li>
                ))
              )}
            </ul>
          )}
        </div>
      )}
    </div>
  );
}

function ModalMetodosSucursal({ sucursal, onCerrar }: { sucursal: Sucursal; onCerrar: () => void }) {
  const metodosQuery = useQuery({
    queryKey: ["sucursal-metodos", sucursal.id],
    queryFn: () => ok(api.GET("/sucursales/{id}/metodos-pago", { params: { path: { id: sucursal.id } } })),
  });
  const lista = metodosQuery.data?.data ?? [];
  const [estado, setEstado] = useState<Record<string, boolean>>({});

  const habilitadoDe = (id: string, defecto: boolean) => (id in estado ? estado[id] : defecto);

  const guardar = useAccion(
    () =>
      ok(
        api.PUT("/sucursales/{id}/metodos-pago", {
          params: { path: { id: sucursal.id } },
          body: { metodos: lista.map((m) => ({ metodo_pago_id: m.id, habilitado: habilitadoDe(m.id, m.habilitado) })) },
        }),
      ),
    { invalidar: ["sucursal-metodos", "metodos-sucursal", "metodos-pago"], exito: `Métodos actualizados en ${sucursal.nombre}`, alTerminar: onCerrar },
  );

  return (
    <Modal titulo={`Métodos de pago · ${sucursal.nombre}`} descripcion="Elige qué métodos acepta el POS en esta sede" onCerrar={onCerrar}>
      {metodosQuery.isPending ? <Cargando /> : (
        <FormularioAccion onEnviar={() => guardar.mutate(undefined)} onCancelar={onCerrar} enviando={guardar.isPending} error={guardar.error} textoEnviar="Guardar selección">
          <div className="divide-y divide-borde rounded-xl border border-borde px-4 py-2">
            {lista.map((m) => (
              <Interruptor
                key={m.id}
                activo={habilitadoDe(m.id, m.habilitado)}
                deshabilitado={m.tipo === "EFECTIVO"}
                onCambiar={(v) => setEstado({ ...estado, [m.id]: v })}
                etiqueta={`${m.nombre} (${m.tipo})`}
                descripcion={m.tipo === "EFECTIVO" ? "Obligatorio del sistema" : undefined}
              />
            ))}
          </div>
        </FormularioAccion>
      )}
    </Modal>
  );
}
