"use client";

import { useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { api, ok } from "@/lib/api/cliente";
import type { components } from "@/lib/api/esquema";
import { useAccion } from "@/lib/acciones";
import { Campo, FormularioAccion, Modal, campo } from "@/components/formulario";
import { Cargando } from "@/components/ui";

type Empleado = components["schemas"]["Empleado"];
type Rol = components["schemas"]["Rol"];
type Permiso = components["schemas"]["Permiso"];

export function FormEmpleado({ empleado, onCerrar }: { empleado?: Empleado; onCerrar: () => void }) {
  const roles = useQuery({ queryKey: ["roles"], queryFn: () => ok(api.GET("/roles")) });
  const sucursales = useQuery({ queryKey: ["sucursales-lista"], queryFn: () => ok(api.GET("/sucursales", { params: { query: { todas: true } } })) });

  const rolesActivos = (roles.data?.data ?? []).filter((r) => r.activo || r.id === empleado?.rol.id);
  const sucs = sucursales.data?.data ?? [];

  const [email, setEmail] = useState(empleado?.usuario.email ?? "");
  const [nombres, setNombres] = useState(empleado?.usuario.nombres ?? "");
  const [apellidos, setApellidos] = useState(empleado?.usuario.apellidos ?? "");
  const [telefono, setTelefono] = useState(empleado?.usuario.telefono ?? "");
  const [password, setPassword] = useState("");
  const [rolId, setRolId] = useState(empleado?.rol.id ?? "");
  const [cargo, setCargo] = useState(empleado?.cargo ?? "");
  const [todas, setTodas] = useState(empleado?.todas_sucursales ?? true);
  const [sucursalesSel, setSucursalesSel] = useState<string[]>(empleado?.sucursales ?? []);
  const [sucursalPred, setSucursalPred] = useState(empleado?.sucursal_predeterminada_id ?? "");
  const [pin, setPin] = useState("");
  const [activo, setActivo] = useState(empleado?.activo ?? true);

  const rolFinal = rolId || rolesActivos[0]?.id || "";

  const accion = useAccion(
    () =>
      empleado
        ? ok(
            api.PATCH("/empleados/{id}", {
              params: { path: { id: empleado.id } },
              body: {
                rol_id: rolFinal || undefined,
                cargo: cargo.trim() || undefined,
                todas_sucursales: todas,
                sucursales: todas ? undefined : sucursalesSel,
                sucursal_predeterminada_id: sucursalPred || undefined,
                pin: pin.trim() || undefined,
                activo: empleado.es_propietario ? true : activo,
              },
            }),
          )
        : ok(
            api.POST("/empleados", {
              body: {
                email: email.trim(),
                nombres: nombres.trim(),
                apellidos: apellidos.trim() || undefined,
                telefono: telefono.trim() || undefined,
                password: password || undefined,
                rol_id: rolFinal,
                cargo: cargo.trim() || undefined,
                todas_sucursales: todas,
                sucursales: todas ? undefined : sucursalesSel,
                sucursal_predeterminada_id: sucursalPred || undefined,
                pin: pin.trim() || undefined,
              },
            }),
          ),
    {
      invalidar: ["empleados", "roles"],
      exito: empleado ? "Empleado actualizado" : "Empleado registrado",
      alTerminar: onCerrar,
    },
  );

  function alternarSucursal(id: string) {
    setSucursalesSel((prev) => (prev.includes(id) ? prev.filter((x) => x !== id) : [...prev, id]));
  }

  return (
    <Modal titulo={empleado ? `Editar · ${empleado.usuario.nombres}` : "Nuevo empleado"} onCerrar={onCerrar} ancho="max-w-2xl">
      {roles.isPending || sucursales.isPending ? (
        <Cargando />
      ) : (
        <FormularioAccion onEnviar={() => accion.mutate(undefined)} onCancelar={onCerrar} enviando={accion.isPending} error={accion.error} textoEnviar="Guardar">
          {!empleado && (
            <div className="grid gap-4 sm:grid-cols-2">
              <Campo etiqueta="Correo"><input type="email" required value={email} onChange={(e) => setEmail(e.target.value)} className={campo} /></Campo>
              <Campo etiqueta="Contraseña" ayuda="Opcional si el usuario ya existe (mín. 8)"><input type="password" minLength={8} value={password} onChange={(e) => setPassword(e.target.value)} className={campo} /></Campo>
              <Campo etiqueta="Nombres"><input required minLength={2} maxLength={80} value={nombres} onChange={(e) => setNombres(e.target.value)} className={campo} /></Campo>
              <Campo etiqueta="Apellidos"><input maxLength={80} value={apellidos} onChange={(e) => setApellidos(e.target.value)} className={campo} /></Campo>
              <Campo etiqueta="Teléfono"><input maxLength={20} value={telefono} onChange={(e) => setTelefono(e.target.value)} className={campo} /></Campo>
            </div>
          )}

          <div className="grid gap-4 sm:grid-cols-2">
            <Campo etiqueta="Rol">
              <select value={rolFinal} disabled={empleado?.es_propietario} onChange={(e) => setRolId(e.target.value)} className={campo}>
                {rolesActivos.map((r) => <option key={r.id} value={r.id}>{r.nombre}</option>)}
              </select>
            </Campo>
            <Campo etiqueta="Cargo (opcional)"><input maxLength={60} value={cargo} onChange={(e) => setCargo(e.target.value)} placeholder="Ej.: Cajero principal" className={campo} /></Campo>
            <Campo etiqueta={empleado?.tiene_pin ? "Nuevo PIN POS (dejar vacío para conservar)" : "PIN rápido POS (4-6 dígitos)"}>
              <input value={pin} onChange={(e) => setPin(e.target.value)} pattern="^[0-9]{4,6}$" maxLength={6} inputMode="numeric" placeholder="Ej.: 1234" className={`${campo} font-mono`} />
            </Campo>
            <Campo etiqueta="Sucursal predeterminada">
              <select value={sucursalPred} onChange={(e) => setSucursalPred(e.target.value)} className={campo}>
                <option value="">Automática</option>
                {sucs.map((s) => <option key={s.id} value={s.id}>{s.nombre}</option>)}
              </select>
            </Campo>
          </div>

          <div className="space-y-2 rounded-xl border border-borde p-3">
            <label className="flex items-center gap-2 text-sm font-medium">
              <input type="checkbox" checked={todas} onChange={(e) => setTodas(e.target.checked)} className="size-4 accent-marca" />
              Acceso a todas las sucursales
            </label>
            {!todas && (
              <div className="grid gap-2 pt-2 sm:grid-cols-2">
                {sucs.map((s) => (
                  <label key={s.id} className="flex items-center gap-2 text-sm">
                    <input type="checkbox" checked={sucursalesSel.includes(s.id)} onChange={() => alternarSucursal(s.id)} className="size-4 accent-marca" />
                    <span>{s.nombre}</span>
                  </label>
                ))}
              </div>
            )}
          </div>

          {empleado && !empleado.es_propietario && (
            <label className="flex items-center gap-2 text-sm">
              <input type="checkbox" checked={activo} onChange={(e) => setActivo(e.target.checked)} className="size-4 accent-marca" /> Empleado activo
            </label>
          )}
        </FormularioAccion>
      )}
    </Modal>
  );
}

export function FormRol({ rol, onCerrar }: { rol?: Rol; onCerrar: () => void }) {
  const permisosQuery = useQuery({ queryKey: ["permisos"], queryFn: () => ok(api.GET("/permisos")) });
  const catalogo = permisosQuery.data?.data ?? [];

  const [codigo, setCodigo] = useState(rol?.codigo ?? "");
  const [nombre, setNombre] = useState(rol?.nombre ?? "");
  const [descripcion, setDescripcion] = useState(rol?.descripcion ?? "");
  const [activo, setActivo] = useState(rol?.activo ?? true);
  const [seleccionados, setSeleccionados] = useState<string[]>(rol?.permisos ?? []);

  const grupos = catalogo.reduce<Record<string, Permiso[]>>((acc, p) => {
    (acc[p.modulo] ??= []).push(p);
    return acc;
  }, {});

  const accion = useAccion(
    () =>
      rol
        ? ok(
            api.PATCH("/roles/{id}", {
              params: { path: { id: rol.id } },
              body: {
                nombre: nombre.trim(),
                descripcion: descripcion.trim() || undefined,
                activo: rol.codigo === "ADMINISTRADOR" ? true : activo,
                permisos: seleccionados,
              },
            }),
          )
        : ok(
            api.POST("/roles", {
              body: {
                codigo: codigo.trim().toUpperCase(),
                nombre: nombre.trim(),
                descripcion: descripcion.trim() || undefined,
                permisos: seleccionados,
              },
            }),
          ),
    {
      invalidar: ["roles", "empleados"],
      exito: rol ? "Rol actualizado" : "Rol creado",
      alTerminar: onCerrar,
    },
  );

  function alternarPermiso(c: string) {
    setSeleccionados((prev) => (prev.includes(c) ? prev.filter((x) => x !== c) : [...prev, c]));
  }

  function alternarGrupo(items: Permiso[]) {
    const codigos = items.map((i) => i.codigo);
    const todosMarcados = codigos.every((c) => seleccionados.includes(c));
    if (todosMarcados) {
      setSeleccionados((prev) => prev.filter((c) => !codigos.includes(c)));
    } else {
      setSeleccionados((prev) => Array.from(new Set([...prev, ...codigos])));
    }
  }

  return (
    <Modal titulo={rol ? `Rol · ${rol.nombre}` : "Nuevo rol"} onCerrar={onCerrar} ancho="max-w-3xl">
      {permisosQuery.isPending ? (
        <Cargando />
      ) : (
        <FormularioAccion onEnviar={() => accion.mutate(undefined)} onCancelar={onCerrar} enviando={accion.isPending} error={accion.error} textoEnviar="Guardar rol">
          <div className="grid gap-4 sm:grid-cols-2">
            <Campo etiqueta="Código" ayuda="Mayúsculas, números y _">
              <input required disabled={!!rol} value={codigo} onChange={(e) => setCodigo(e.target.value.toUpperCase())} className={`${campo} font-mono disabled:opacity-60`} placeholder="CAJERO_SENIOR" />
            </Campo>
            <Campo etiqueta="Nombre"><input required minLength={2} maxLength={60} value={nombre} onChange={(e) => setNombre(e.target.value)} className={campo} /></Campo>
            <Campo etiqueta="Descripción (opcional)" className="sm:col-span-2"><input maxLength={200} value={descripcion} onChange={(e) => setDescripcion(e.target.value)} className={campo} /></Campo>
          </div>

          {rol && rol.codigo !== "ADMINISTRADOR" && (
            <label className="flex items-center gap-2 text-sm">
              <input type="checkbox" checked={activo} onChange={(e) => setActivo(e.target.checked)} className="size-4 accent-marca" /> Rol activo
            </label>
          )}

          <div className="space-y-3">
            <p className="text-sm font-semibold text-tinta">Permisos asignados ({seleccionados.length})</p>
            <div className="grid gap-3 md:grid-cols-2">
              {Object.entries(grupos).map(([modulo, items]) => {
                const todos = items.every((i) => seleccionados.includes(i.codigo));
                return (
                  <div key={modulo} className="rounded-xl border border-borde p-3">
                    <div className="mb-2 flex items-center justify-between border-b border-borde pb-1.5">
                      <span className="text-xs font-semibold uppercase tracking-wide text-tinta">{modulo}</span>
                      <button type="button" onClick={() => alternarGrupo(items)} className="text-xs font-medium text-marca hover:underline">
                        {todos ? "Quitar todos" : "Todos"}
                      </button>
                    </div>
                    <div className="space-y-1.5">
                      {items.map((p) => (
                        <label key={p.codigo} className="flex cursor-pointer items-start gap-2 text-xs">
                          <input
                            type="checkbox"
                            checked={seleccionados.includes(p.codigo)}
                            onChange={() => alternarPermiso(p.codigo)}
                            className="mt-0.5 size-3.5 accent-marca"
                          />
                          <span>
                            <span className="font-medium text-tinta">{p.descripcion}</span>
                            <span className="block font-mono text-[10px] text-tenue">{p.codigo}</span>
                          </span>
                        </label>
                      ))}
                    </div>
                  </div>
                );
              })}
            </div>
          </div>
        </FormularioAccion>
      )}
    </Modal>
  );
}

export function FormInvitarEmpleado({ onCerrar, onCreada }: { onCerrar: () => void; onCreada?: (enlace?: string) => void }) {
  const roles = useQuery({ queryKey: ["roles"], queryFn: () => ok(api.GET("/roles")) });
  const sucursales = useQuery({ queryKey: ["sucursales-lista"], queryFn: () => ok(api.GET("/sucursales", { params: { query: { todas: true } } })) });

  const rolesActivos = (roles.data?.data ?? []).filter((r) => r.activo);
  const sucs = sucursales.data?.data ?? [];

  const [email, setEmail] = useState("");
  const [nombres, setNombres] = useState("");
  const [apellidos, setApellidos] = useState("");
  const [rolId, setRolId] = useState("");
  const [cargo, setCargo] = useState("");
  const [todas, setTodas] = useState(true);
  const [sucursalesSel, setSucursalesSel] = useState<string[]>([]);
  const [sucursalPred, setSucursalPred] = useState("");

  const rolFinal = rolId || rolesActivos[0]?.id || "";

  const accion = useAccion(
    () =>
      ok(
        api.POST("/empleados/invitar", {
          body: {
            email: email.trim(),
            nombres: nombres.trim(),
            apellidos: apellidos.trim() || undefined,
            rol_id: rolFinal,
            cargo: cargo.trim() || undefined,
            todas_sucursales: todas,
            sucursales: todas ? undefined : sucursalesSel,
            sucursal_predeterminada_id: sucursalPred || undefined,
          },
        }),
      ),
    {
      invalidar: ["invitaciones"],
      exito: "Invitación enviada",
      alTerminar: (res) => {
        onCreada?.(res.enlace_dev);
        onCerrar();
      },
    },
  );

  function alternarSucursal(id: string) {
    setSucursalesSel((prev) => (prev.includes(id) ? prev.filter((x) => x !== id) : [...prev, id]));
  }

  return (
    <Modal titulo="Invitar empleado por correo" descripcion="El usuario recibirá un enlace para crear su contraseña (válido 72 h)" onCerrar={onCerrar} ancho="max-w-2xl">
      {roles.isPending || sucursales.isPending ? (
        <Cargando />
      ) : (
        <FormularioAccion onEnviar={() => accion.mutate(undefined)} onCancelar={onCerrar} enviando={accion.isPending} error={accion.error} textoEnviar="Enviar invitación">
          <div className="grid gap-4 sm:grid-cols-2">
            <Campo etiqueta="Correo"><input type="email" required value={email} onChange={(e) => setEmail(e.target.value)} className={campo} /></Campo>
            <Campo etiqueta="Rol">
              <select value={rolFinal} onChange={(e) => setRolId(e.target.value)} className={campo}>
                {rolesActivos.map((r) => <option key={r.id} value={r.id}>{r.nombre}</option>)}
              </select>
            </Campo>
            <Campo etiqueta="Nombres"><input required minLength={2} maxLength={80} value={nombres} onChange={(e) => setNombres(e.target.value)} className={campo} /></Campo>
            <Campo etiqueta="Apellidos"><input maxLength={80} value={apellidos} onChange={(e) => setApellidos(e.target.value)} className={campo} /></Campo>
            <Campo etiqueta="Cargo (opcional)"><input maxLength={60} value={cargo} onChange={(e) => setCargo(e.target.value)} className={campo} /></Campo>
            <Campo etiqueta="Sucursal predeterminada">
              <select value={sucursalPred} onChange={(e) => setSucursalPred(e.target.value)} className={campo}>
                <option value="">Automática</option>
                {sucs.map((s) => <option key={s.id} value={s.id}>{s.nombre}</option>)}
              </select>
            </Campo>
          </div>
          <div className="space-y-2 rounded-xl border border-borde p-3">
            <label className="flex items-center gap-2 text-sm font-medium">
              <input type="checkbox" checked={todas} onChange={(e) => setTodas(e.target.checked)} className="size-4 accent-marca" />
              Acceso a todas las sucursales
            </label>
            {!todas && (
              <div className="grid gap-2 pt-2 sm:grid-cols-2">
                {sucs.map((s) => (
                  <label key={s.id} className="flex items-center gap-2 text-sm">
                    <input type="checkbox" checked={sucursalesSel.includes(s.id)} onChange={() => alternarSucursal(s.id)} className="size-4 accent-marca" />
                    <span>{s.nombre}</span>
                  </label>
                ))}
              </div>
            )}
          </div>
        </FormularioAccion>
      )}
    </Modal>
  );
}
