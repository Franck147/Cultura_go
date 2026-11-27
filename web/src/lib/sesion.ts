"use client";

// Sesión del panel: tokens, perfil y sucursal activa. Vive en memoria y se
// persiste en localStorage para sobrevivir a recargas. Los componentes la leen
// con useSesion() (useSyncExternalStore).
import { useSyncExternalStore } from "react";
import type { components } from "./api/esquema";

export type Perfil = components["schemas"]["Perfil"];
export type TokenPar = components["schemas"]["TokenPar"];

export type Sesion = {
  accessToken: string;
  refreshToken: string;
  perfil: Perfil;
  sucursalId: string;
};

const CLAVE = "culturafit.sesion";
const oyentes = new Set<() => void>();
let actual: Sesion | null = null;
let cargada = false;

function cargar() {
  if (cargada || typeof window === "undefined") return;
  cargada = true;
  try {
    const crudo = window.localStorage.getItem(CLAVE);
    actual = crudo ? (JSON.parse(crudo) as Sesion) : null;
  } catch {
    actual = null;
  }
}

function guardar(s: Sesion | null) {
  actual = s;
  try {
    if (s) window.localStorage.setItem(CLAVE, JSON.stringify(s));
    else window.localStorage.removeItem(CLAVE);
  } catch {
    // modo privado o almacenamiento bloqueado: la sesión queda solo en memoria
  }
  oyentes.forEach((o) => o());
}

export function obtenerSesion(): Sesion | null {
  cargar();
  return actual;
}

export function iniciarSesion(tokens: TokenPar, perfil: Perfil) {
  const predeterminada =
    perfil.sucursales.find((s) => s.id === perfil.sucursal_predeterminada_id) ?? perfil.sucursales[0];
  guardar({
    accessToken: tokens.access_token,
    refreshToken: tokens.refresh_token,
    perfil,
    sucursalId: predeterminada?.id ?? "",
  });
}

export function actualizarTokens(tokens: TokenPar) {
  const s = obtenerSesion();
  if (s) guardar({ ...s, accessToken: tokens.access_token, refreshToken: tokens.refresh_token });
}

export function cambiarSucursal(sucursalId: string) {
  const s = obtenerSesion();
  if (s) guardar({ ...s, sucursalId });
}

export function cerrarSesionLocal() {
  guardar(null);
}

function suscribir(o: () => void) {
  oyentes.add(o);
  return () => oyentes.delete(o);
}

/** undefined mientras se prerenderiza (aún no hay localStorage); null sin sesión. */
export function useSesion(): Sesion | null | undefined {
  return useSyncExternalStore(suscribir, obtenerSesion, () => undefined);
}

export function tienePermiso(s: Sesion | null | undefined, permiso: string) {
  return !!s?.perfil.permisos.includes(permiso);
}
