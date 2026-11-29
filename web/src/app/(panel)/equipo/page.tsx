"use client";

import { useState } from "react";
import { useQuery, useQueryClient } from "@tanstack/react-query";
import { Copy, Mail, Pencil, Plus, Search, ShieldCheck, XCircle } from "lucide-react";
import { api, ok } from "@/lib/api/cliente";
import type { components } from "@/lib/api/esquema";
import { usePaginado, useSucursal } from "@/lib/hooks";
import { tienePermiso } from "@/lib/sesion";
import { avisar } from "@/lib/avisos";
import { fechaHora } from "@/lib/formato";
import { PaginaAnimada, PestanasAnimadas } from "@/components/animacion";
import { Boton, Cargando, EsqueletoTabla, Encabezado, Insignia, MensajeError, PaginacionCargarMas, Tarjeta, Vacio, estiloCampo, estiloTabla } from "@/components/ui";
import { FormEmpleado, FormInvitarEmpleado, FormRol } from "./formularios";

type Empleado = components["schemas"]["Empleado"];
type Rol = components["schemas"]["Rol"];
type Pestana = "empleados" | "invitaciones" | "roles";

export default function PaginaEquipo() {
  const qc = useQueryClient();
  const { sesion } = useSucursal();
  const puedeEmp = tienePermiso(sesion, "empleados.gestionar");
  const puedeRoles = tienePermiso(sesion, "roles.gestionar");

  const [pestana, setPestana] = useState<Pestana>(puedeEmp ? "empleados" : "roles");
  const [texto, setTexto] = useState("");
  const [busqueda, setBusqueda] = useState("");
  const [modalEmp, setModalEmp] = useState<{ item?: Empleado } | null>(null);
  const [modalInvitar, setModalInvitar] = useState(false);
  const [ultimoEnlace, setUltimoEnlace] = useState<string | null>(null);
  const [modalRol, setModalRol] = useState<{ item?: Rol } | null>(null);

  const listaEmp = usePaginado(
    ["empleados", busqueda],
    (cursor) => ok(api.GET("/empleados", { params: { query: { q: busqueda || undefined, limit: 25, cursor } } })),
    puedeEmp && pestana === "empleados",
  );
  const invitaciones = useQuery({
    queryKey: ["invitaciones"],
    enabled: puedeEmp && pestana === "invitaciones",
    queryFn: () => ok(api.GET("/empleados/invitaciones")),
  });
  const roles = useQuery({
    queryKey: ["roles"],
    enabled: puedeRoles && pestana === "roles",
    queryFn: () => ok(api.GET("/roles")),
  });

  if (!puedeEmp && !puedeRoles) {
    return <PaginaAnimada><Encabezado titulo="Equipo y roles" /><Vacio texto="Tu rol no tiene acceso a la gestión de personal" /></PaginaAnimada>;
  }

  const pestanas: { id: Pestana; etiqueta: string }[] = [
    ...(puedeEmp ? [{ id: "empleados" as const, etiqueta: "Empleados" }, { id: "invitaciones" as const, etiqueta: "Invitaciones" }] : []),
    ...(puedeRoles ? [{ id: "roles" as const, etiqueta: "Roles y permisos" }] : []),
  ];

  async function revocar(id: string) {
    try {
      await ok(api.DELETE("/empleados/invitaciones/{id}", { params: { path: { id } } }));
      setUltimoEnlace(null);
      avisar("Invitación revocada");
      await qc.invalidateQueries({ queryKey: ["invitaciones"] });
    } catch {
      avisar("No se pudo revocar la invitación", "error");
    }
  }

  return (
    <PaginaAnimada>
      <Encabezado
        titulo="Equipo y roles"
        descripcion="Personal por sucursal, invitaciones por correo, PIN de cajero y matriz RBAC"
        acciones={
          pestana === "empleados" && puedeEmp ? (
            <div className="flex gap-2">
              <Boton variante="secundario" onClick={() => setModalInvitar(true)}><Mail className="size-4" /> Invitar</Boton>
              <Boton onClick={() => setModalEmp({})}><Plus className="size-4" /> Nuevo empleado</Boton>
            </div>
          ) : pestana === "invitaciones" && puedeEmp ? (
            <Boton onClick={() => setModalInvitar(true)}><Mail className="size-4" /> Invitar empleado</Boton>
          ) : pestana === "roles" && puedeRoles ? (
            <Boton onClick={() => setModalRol({})}><Plus className="size-4" /> Nuevo rol</Boton>
          ) : undefined
        }
      />

      {pestanas.length > 1 && <PestanasAnimadas pestanas={pestanas} activa={pestana} onCambiar={setPestana} idGrupo="equipo" />}

      {ultimoEnlace && (
        <div className="mb-4 flex flex-wrap items-center justify-between gap-3 rounded-xl border border-marca/40 bg-marca-suave px-4 py-3 text-sm text-tinta">
          <span className="truncate font-mono text-xs">{ultimoEnlace}</span>
          <Boton
            variante="secundario"
            onClick={() => {
              void navigator.clipboard?.writeText(ultimoEnlace);
              avisar("Enlace de invitación copiado");
            }}
          >
            <Copy className="size-4" /> Copiar enlace
          </Boton>
        </div>
      )}

      {pestana === "empleados" && puedeEmp && (
        <Tarjeta>
          <form className="mb-5 flex flex-wrap items-end gap-3" onSubmit={(e) => { e.preventDefault(); setBusqueda(texto.trim()); }}>
            <label className="min-w-56 flex-1 space-y-1 text-xs text-tenue">Buscar
              <div className="relative">
                <Search className="pointer-events-none absolute left-3 top-1/2 size-4 -translate-y-1/2 text-tenue" aria-hidden />
                <input value={texto} onChange={(e) => setTexto(e.target.value)} placeholder="Nombre o correo" className={`${estiloCampo} block w-full pl-9`} />
              </div>
            </label>
            <Boton type="submit">Buscar</Boton>
          </form>

          {listaEmp.isPending ? <EsqueletoTabla /> : listaEmp.error ? <MensajeError error={listaEmp.error} /> : listaEmp.filas.length === 0 ? (
            <Vacio texto="Sin empleados encontrados" />
          ) : (
            <div className={estiloTabla.contenedor}>
              <table className={estiloTabla.tabla}>
                <thead>
                  <tr>
                    <th className={estiloTabla.th}>Empleado</th>
                    <th className={estiloTabla.th}>Rol / Cargo</th>
                    <th className={estiloTabla.th}>Alcance</th>
                    <th className={estiloTabla.th}>PIN POS</th>
                    <th className={estiloTabla.th}>Estado</th>
                    <th className={estiloTabla.th}><span className="sr-only">Editar</span></th>
                  </tr>
                </thead>
                <tbody>
                  {listaEmp.filas.map((e) => (
                    <tr key={e.id} className={estiloTabla.fila}>
                      <td className={estiloTabla.td}>
                        <p className="font-medium text-tinta">{[e.usuario.nombres, e.usuario.apellidos].filter(Boolean).join(" ")}</p>
                        <p className="text-xs text-tenue">{e.usuario.email}</p>
                      </td>
                      <td className={estiloTabla.td}>
                        <Insignia tono={e.es_propietario ? "verde" : "azul"}>{e.rol.nombre}</Insignia>
                        {e.cargo && <p className="mt-0.5 text-xs text-tenue">{e.cargo}</p>}
                      </td>
                      <td className={estiloTabla.td}>{e.todas_sucursales ? "Todas las sedes" : `${e.sucursales.length} sede(s)`}</td>
                      <td className={estiloTabla.td}>{e.tiene_pin ? <Insignia tono="verde">Configurado</Insignia> : <span className="text-xs text-tenue">Sin PIN</span>}</td>
                      <td className={estiloTabla.td}><Insignia tono={e.activo ? "verde" : "gris"}>{e.activo ? "Activo" : "Inactivo"}</Insignia></td>
                      <td className={`${estiloTabla.td} text-right`}>
                        <button type="button" onClick={() => setModalEmp({ item: e })} className="rounded p-1.5 text-tenue hover:bg-superficie-alt hover:text-tinta" aria-label={`Editar ${e.usuario.nombres}`}>
                          <Pencil className="size-4" />
                        </button>
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
              <PaginacionCargarMas visible={listaEmp.hasNextPage} cargando={listaEmp.isFetchingNextPage} onClick={() => listaEmp.fetchNextPage()} />
            </div>
          )}
        </Tarjeta>
      )}

      {pestana === "invitaciones" && puedeEmp && (
        <Tarjeta>
          {invitaciones.isPending ? <EsqueletoTabla /> : invitaciones.error ? <MensajeError error={invitaciones.error} /> : (invitaciones.data?.data ?? []).length === 0 ? (
            <Vacio texto="No hay invitaciones registradas" />
          ) : (
            <div className={estiloTabla.contenedor}>
              <table className={estiloTabla.tabla}>
                <thead>
                  <tr>
                    <th className={estiloTabla.th}>Invitado</th>
                    <th className={estiloTabla.th}>Rol</th>
                    <th className={estiloTabla.th}>Expira</th>
                    <th className={estiloTabla.th}>Estado</th>
                    <th className={estiloTabla.th}><span className="sr-only">Acción</span></th>
                  </tr>
                </thead>
                <tbody>
                  {(invitaciones.data?.data ?? []).map((inv) => (
                    <tr key={inv.id} className={estiloTabla.fila}>
                      <td className={estiloTabla.td}>
                        <p className="font-medium text-tinta">{[inv.nombres, inv.apellidos].filter(Boolean).join(" ")}</p>
                        <p className="text-xs text-tenue">{inv.email}</p>
                      </td>
                      <td className={estiloTabla.td}>{inv.rol.nombre}</td>
                      <td className={`${estiloTabla.td} text-tenue`}>{fechaHora(inv.expira_en)}</td>
                      <td className={estiloTabla.td}>
                        <Insignia tono={inv.estado === "ACEPTADA" ? "verde" : inv.estado === "PENDIENTE" ? "azul" : "gris"}>{inv.estado}</Insignia>
                      </td>
                      <td className={`${estiloTabla.td} text-right`}>
                        {inv.estado === "PENDIENTE" && (
                          <button type="button" onClick={() => void revocar(inv.id)} className="rounded p-1.5 text-tenue hover:bg-red-50 hover:text-red-600" aria-label={`Revocar invitación ${inv.email}`}>
                            <XCircle className="size-4" />
                          </button>
                        )}
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          )}
        </Tarjeta>
      )}

      {pestana === "roles" && puedeRoles && (
        <div className="grid gap-4 md:grid-cols-2 xl:grid-cols-3">
          {roles.isPending ? <Cargando /> : roles.error ? <MensajeError error={roles.error} /> : (roles.data?.data ?? []).map((r) => (
            <div key={r.id} className="flex flex-col rounded-xl border border-borde bg-superficie p-5 shadow-sm">
              <div className="flex items-start justify-between gap-2">
                <div>
                  <div className="flex items-center gap-2">
                    <ShieldCheck className="size-4 text-marca" />
                    <h3 className="font-semibold text-tinta">{r.nombre}</h3>
                  </div>
                  <p className="font-mono text-xs text-tenue">{r.codigo}</p>
                </div>
                <Insignia tono={r.activo ? "verde" : "gris"}>{r.activo ? "Activo" : "Inactivo"}</Insignia>
              </div>
              {r.descripcion && <p className="mt-2 text-xs text-tenue">{r.descripcion}</p>}
              <div className="mt-4 flex items-center justify-between border-t border-borde pt-3 text-xs text-tenue">
                <span>{r.permisos.length} permisos · {r.empleados ?? 0} usuario(s)</span>
                <button type="button" onClick={() => setModalRol({ item: r })} className="font-medium text-marca hover:underline">
                  Editar permisos
                </button>
              </div>
            </div>
          ))}
        </div>
      )}

      {modalEmp && <FormEmpleado key={modalEmp.item?.id ?? "nuevo"} empleado={modalEmp.item} onCerrar={() => setModalEmp(null)} />}
      {modalInvitar && <FormInvitarEmpleado onCerrar={() => setModalInvitar(false)} onCreada={(link) => { if (link) setUltimoEnlace(link); }} />}
      {modalRol && <FormRol key={modalRol.item?.id ?? "nuevo"} rol={modalRol.item} onCerrar={() => setModalRol(null)} />}
    </PaginaAnimada>
  );
}
