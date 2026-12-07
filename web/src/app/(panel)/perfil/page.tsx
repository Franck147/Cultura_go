"use client";

import { useState } from "react";
import type { components } from "@/lib/api/esquema";
import { actualizarPerfil } from "@/lib/sesion";
import { Building2, KeyRound, Moon, Shield, Store, User } from "lucide-react";
import { api, ok } from "@/lib/api/cliente";
import { useAccion } from "@/lib/acciones";
import { useAlternarTema, useSucursal } from "@/lib/hooks";
import { PaginaAnimada } from "@/components/animacion";
import { Campo, FormularioAccion, campo } from "@/components/formulario";
import { Boton, Encabezado, Insignia, Interruptor, Tarjeta } from "@/components/ui";

export default function PaginaPerfil() {
  const { sesion } = useSucursal();
  const { oscuro, alternar } = useAlternarTema();
  const [actual, setActual] = useState("");
  const [nueva, setNueva] = useState("");
  const [confirmacion, setConfirmacion] = useState("");
  const [errorLocal, setErrorLocal] = useState<string | null>(null);

  const cambiarPassword = useAccion(
    () => ok(api.POST("/auth/password", { body: { password_actual: actual, password_nueva: nueva } })),
    {
      invalidar: [],
      exito: "Contraseña actualizada y demás sesiones cerradas",
      alTerminar: () => {
        setActual("");
        setNueva("");
        setConfirmacion("");
        setErrorLocal(null);
      },
    },
  );

  if (!sesion) return null;
  const { perfil } = sesion;
  const nombre = [perfil.usuario.nombres, perfil.usuario.apellidos].filter(Boolean).join(" ");

  function enviarPassword() {
    if (nueva.length < 8) {
      setErrorLocal("La nueva contraseña debe tener al menos 8 caracteres.");
      return;
    }
    if (nueva !== confirmacion) {
      setErrorLocal("Las contraseñas nuevas no coinciden.");
      return;
    }
    setErrorLocal(null);
    cambiarPassword.mutate(undefined);
  }

  return (
    <PaginaAnimada>
      <Encabezado titulo="Mi perfil" descripcion="Cuenta personal, preferencias visuales y seguridad de acceso" />

      <div className="grid gap-6 lg:grid-cols-2">
        <Tarjeta titulo="Identidad y contexto">
          <div className="flex items-start gap-4">
            <div className="grid size-12 shrink-0 place-items-center rounded-full bg-marca-suave text-base font-semibold text-marca">
              {(perfil.usuario.nombres?.[0] ?? "U").toUpperCase()}
            </div>
            <div className="min-w-0 flex-1 space-y-1">
              <p className="text-base font-semibold text-tinta">{nombre}</p>
              <p className="truncate text-sm text-tenue">{perfil.usuario.email}</p>
              <div className="flex flex-wrap gap-1.5 pt-1">
                <Insignia tono="verde">{perfil.empleado.rol.nombre}</Insignia>
                {perfil.empleado.cargo && <Insignia>{perfil.empleado.cargo}</Insignia>}
              </div>
            </div>
          </div>

          <dl className="mt-5 grid gap-4 border-t border-borde pt-4 sm:grid-cols-2 text-sm">
            <div className="flex items-start gap-2.5">
              <Building2 className="mt-0.5 size-4 shrink-0 text-tenue" />
              <div>
                <dt className="text-xs text-tenue">Empresa activa</dt>
                <dd className="font-medium text-tinta">{perfil.empresa.nombre_comercial}</dd>
              </div>
            </div>
            <div className="flex items-start gap-2.5">
              <Store className="mt-0.5 size-4 shrink-0 text-tenue" />
              <div>
                <dt className="text-xs text-tenue">Sucursales asignadas</dt>
                <dd className="font-medium text-tinta">{perfil.sucursales.map((s) => s.nombre).join(", ")}</dd>
              </div>
            </div>
            <div className="flex items-start gap-2.5">
              <User className="mt-0.5 size-4 shrink-0 text-tenue" />
              <div>
                <dt className="text-xs text-tenue">Teléfono</dt>
                <dd className="text-tinta">{perfil.usuario.telefono ?? "—"}</dd>
              </div>
            </div>
            <div className="flex items-start gap-2.5">
              <Shield className="mt-0.5 size-4 shrink-0 text-tenue" />
              <div>
                <dt className="text-xs text-tenue">Permisos activos</dt>
                <dd className="tabular-nums text-tinta">{perfil.permisos.length}</dd>
              </div>
            </div>
          </dl>
        </Tarjeta>

        <div className="space-y-6">
          <DatosPersonales perfil={perfil} />

          <Tarjeta titulo="Apariencia">
            <div className="flex items-center gap-3">
              <Moon className="size-4 shrink-0 text-tenue" />
              <div className="flex-1">
                <Interruptor
                  activo={oscuro}
                  onCambiar={(v) => alternar(v)}
                  etiqueta="Modo oscuro"
                  descripcion="Se sincroniza con tus preferencias y se mantiene en web y POS."
                />
              </div>
            </div>
          </Tarjeta>

          <Tarjeta titulo="Cambiar contraseña">
            <FormularioAccion
              onEnviar={enviarPassword}
              onCancelar={() => { setActual(""); setNueva(""); setConfirmacion(""); setErrorLocal(null); }}
              enviando={cambiarPassword.isPending}
              error={errorLocal ? new Error(errorLocal) : cambiarPassword.error}
              textoEnviar="Actualizar contraseña"
            >
              <Campo etiqueta="Contraseña actual">
                <input type="password" required autoComplete="current-password" value={actual} onChange={(e) => setActual(e.target.value)} className={campo} />
              </Campo>
              <div className="grid gap-4 sm:grid-cols-2">
                <Campo etiqueta="Nueva contraseña" ayuda="Mínimo 8 caracteres">
                  <input type="password" required minLength={8} autoComplete="new-password" value={nueva} onChange={(e) => setNueva(e.target.value)} className={campo} />
                </Campo>
                <Campo etiqueta="Confirmar contraseña">
                  <input type="password" required minLength={8} autoComplete="new-password" value={confirmacion} onChange={(e) => setConfirmacion(e.target.value)} className={campo} />
                </Campo>
              </div>
              <p className="flex items-center gap-1.5 text-xs text-tenue">
                <KeyRound className="size-3.5" /> Al cambiar tu contraseña se cerrarán tus otras sesiones abiertas.
              </p>
            </FormularioAccion>
            {!actual && !nueva && <Boton type="button" className="hidden" aria-hidden />}
          </Tarjeta>
        </div>
      </div>
    </PaginaAnimada>
  );
}

type Perfil = components["schemas"]["Perfil"];

/** Nombre, teléfono y correo (usuario de acceso). Cambiar el correo pide la contraseña. */
function DatosPersonales({ perfil }: { perfil: Perfil }) {
  const u = perfil.usuario;
  const inicial = { nombres: u.nombres, apellidos: u.apellidos ?? "", telefono: u.telefono ?? "", email: u.email };
  const [f, setF] = useState(inicial);
  const [clave, setClave] = useState("");
  const cambiaCorreo = f.email.trim().toLowerCase() !== u.email.toLowerCase();
  const sinCambios =
    !cambiaCorreo && f.nombres.trim() === inicial.nombres && f.apellidos.trim() === inicial.apellidos && f.telefono.trim() === inicial.telefono;

  const guardar = useAccion(
    () =>
      ok(
        api.PATCH("/auth/me", {
          body: {
            nombres: f.nombres.trim(),
            apellidos: f.apellidos.trim(),
            telefono: f.telefono.trim(),
            email: f.email.trim(),
            ...(cambiaCorreo ? { password_actual: clave } : {}),
          },
        }),
      ),
    {
      invalidar: ["empleados"],
      exito: cambiaCorreo ? "Datos guardados. Desde ahora ingresa con tu nuevo correo" : "Datos guardados",
      alTerminar: (p) => {
        actualizarPerfil(p);
        setF({ nombres: p.usuario.nombres, apellidos: p.usuario.apellidos ?? "", telefono: p.usuario.telefono ?? "", email: p.usuario.email });
        setClave("");
      },
    },
  );

  return (
    <Tarjeta titulo="Datos personales">
      <FormularioAccion
        onEnviar={() => guardar.mutate(undefined)}
        onCancelar={() => { setF(inicial); setClave(""); }}
        enviando={guardar.isPending}
        error={guardar.error}
        textoEnviar="Guardar datos"
        deshabilitado={sinCambios || !f.nombres.trim() || (cambiaCorreo && clave.length === 0)}
      >
        <div className="grid gap-4 sm:grid-cols-2">
          <Campo etiqueta="Nombres">
            <input required maxLength={120} autoComplete="given-name" value={f.nombres} onChange={(e) => setF({ ...f, nombres: e.target.value })} className={campo} />
          </Campo>
          <Campo etiqueta="Apellidos">
            <input maxLength={120} autoComplete="family-name" value={f.apellidos} onChange={(e) => setF({ ...f, apellidos: e.target.value })} className={campo} />
          </Campo>
          <Campo etiqueta="Correo electrónico" ayuda="Es tu usuario para ingresar">
            <input type="email" required maxLength={160} autoComplete="email" value={f.email} onChange={(e) => setF({ ...f, email: e.target.value })} className={campo} />
          </Campo>
          <Campo etiqueta="Teléfono">
            <input type="tel" maxLength={20} autoComplete="tel" value={f.telefono} onChange={(e) => setF({ ...f, telefono: e.target.value })} className={campo} />
          </Campo>
        </div>
        {cambiaCorreo && (
          <Campo etiqueta="Contraseña actual" ayuda="Necesaria para cambiar el correo. Se cerrarán tus otras sesiones.">
            <input type="password" required autoComplete="current-password" value={clave} onChange={(e) => setClave(e.target.value)} className={campo} />
          </Campo>
        )}
      </FormularioAccion>
    </Tarjeta>
  );
}
