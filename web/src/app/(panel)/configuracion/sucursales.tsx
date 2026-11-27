"use client";

import { useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { CreditCard, Pencil, Plus } from "lucide-react";
import { api, ok } from "@/lib/api/cliente";
import type { components } from "@/lib/api/esquema";
import { useAccion } from "@/lib/acciones";
import { actualizarPerfil } from "@/lib/sesion";
import { Campo, FormularioAccion, Modal, campo } from "@/components/formulario";
import { Boton, Cargando, Insignia, Interruptor, MensajeError, Tarjeta, estiloTabla } from "@/components/ui";

type Sucursal = components["schemas"]["Sucursal"];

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
                    {s.ubigeo && <p className="font-mono text-xs text-tenue">{s.ubigeo}</p>}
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
  const ubigeos = useQuery({ queryKey: ["ubigeos"], queryFn: () => ok(api.GET("/ubigeos")) });
  const [f, setF] = useState({
    codigo: sucursal?.codigo ?? "",
    nombre: sucursal?.nombre ?? "",
    direccion: sucursal?.direccion ?? "",
    ubigeo: sucursal?.ubigeo ?? "",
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
              body: {
                codigo: f.codigo.trim().toUpperCase(),
                nombre: f.nombre.trim(),
                direccion: f.direccion.trim() || undefined,
                ubigeo: f.ubigeo.trim() || undefined,
                telefono: f.telefono.trim() || undefined,
                email: f.email.trim() || undefined,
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
                ubigeo: f.ubigeo.trim() || undefined,
                telefono: f.telefono.trim() || undefined,
                email: f.email.trim() || undefined,
                es_principal: f.esPrincipal,
              },
            }),
          ),
    {
      invalidar: ["sucursales-admin", "sucursales-lista", "suscripcion"],
      exito: sucursal ? "Sucursal actualizada" : "Sucursal creada con caja y serie inicial",
      alTerminar: async () => {
        const perfil = await ok(api.GET("/auth/me"));
        actualizarPerfil(perfil);
        onCerrar();
      },
    },
  );

  return (
    <Modal titulo={sucursal ? `Editar · ${sucursal.nombre}` : "Nueva sucursal"} onCerrar={onCerrar}>
      <FormularioAccion onEnviar={() => accion.mutate(undefined)} onCancelar={onCerrar} enviando={accion.isPending} error={accion.error} textoEnviar="Guardar">
        <div className="grid gap-4 sm:grid-cols-3">
          <Campo etiqueta="Código"><input required value={f.codigo} onChange={(e) => setF({ ...f, codigo: e.target.value.toUpperCase() })} maxLength={10} placeholder="S04" className={`${campo} font-mono`} /></Campo>
          <Campo etiqueta="Nombre" className="sm:col-span-2"><input required minLength={2} maxLength={100} value={f.nombre} onChange={(e) => setF({ ...f, nombre: e.target.value })} className={campo} /></Campo>
        </div>
        <Campo etiqueta="Dirección"><input maxLength={300} value={f.direccion} onChange={(e) => setF({ ...f, direccion: e.target.value })} className={campo} /></Campo>
        <Campo etiqueta="Ubigeo">
          <select value={f.ubigeo} onChange={(e) => setF({ ...f, ubigeo: e.target.value })} className={campo}>
            <option value="">— Seleccionar —</option>
            {(ubigeos.data?.data ?? []).map((u) => <option key={u.codigo} value={u.codigo}>{u.codigo} · {u.distrito} ({u.provincia})</option>)}
          </select>
        </Campo>
        <div className="grid gap-4 sm:grid-cols-2">
          <Campo etiqueta="Teléfono"><input maxLength={20} value={f.telefono} onChange={(e) => setF({ ...f, telefono: e.target.value })} className={campo} /></Campo>
          <Campo etiqueta="Correo"><input type="email" value={f.email} onChange={(e) => setF({ ...f, email: e.target.value })} className={campo} /></Campo>
        </div>
        <label className="flex items-center gap-2 text-sm">
          <input type="checkbox" checked={f.esPrincipal} onChange={(e) => setF({ ...f, esPrincipal: e.target.checked })} className="size-4 accent-marca" /> Marcar como sucursal principal
        </label>
        {sucursal && (
          <label className="flex items-center gap-2 text-sm">
            <input type="checkbox" checked={f.activo} onChange={(e) => setF({ ...f, activo: e.target.checked })} className="size-4 accent-marca" /> Sucursal activa
          </label>
        )}
      </FormularioAccion>
    </Modal>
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
