"use client";

import { useSyncExternalStore } from "react";
import type { components } from "./api/esquema";
import { aplicarTema } from "./tema";

export type Perfil = components["schemas"]["Perfil"];
export type TokenPar = components["schemas"]["TokenPar"];
export type EmpresaAcceso = components["schemas"]["EmpresaAcceso"];

export type Sesion = {
  accessToken: string;
  refreshToken: string;
  perfil: Perfil;
  sucursalId: string;
  empresas?: EmpresaAcceso[];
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

export function iniciarSesion(tokens: TokenPar, perfil: Perfil, empresas?: EmpresaAcceso[]) {
  const predeterminada =
    perfil.sucursales.find((s) => s.id === perfil.sucursal_predeterminada_id) ?? perfil.sucursales[0];
  if (typeof perfil.preferencias?.modo_oscuro === "boolean") {
    aplicarTema(perfil.preferencias.modo_oscuro);
  }
  guardar({
    accessToken: tokens.access_token,
    refreshToken: tokens.refresh_token,
    perfil,
    sucursalId: predeterminada?.id ?? "",
    empresas: empresas ?? actual?.empresas ?? [perfil.empresa],
  });
}

export function actualizarTokens(tokens: TokenPar) {
  const s = obtenerSesion();
  if (s) guardar({ ...s, accessToken: tokens.access_token, refreshToken: tokens.refresh_token });
}

export function actualizarPerfil(perfil: Perfil) {
  const s = obtenerSesion();
  if (!s) return;
  const sucursalValida = perfil.sucursales.some((x) => x.id === s.sucursalId)
    ? s.sucursalId
    : (perfil.sucursales.find((x) => x.id === perfil.sucursal_predeterminada_id) ?? perfil.sucursales[0])?.id ?? "";
  const empresas = s.empresas?.map((e) => (e.id === perfil.empresa.id ? perfil.empresa : e));
  guardar({ ...s, perfil, sucursalId: sucursalValida, empresas });
}

export function actualizarPreferenciasLocal(modoOscuro: boolean) {
  const s = obtenerSesion();
  if (!s) return;
  guardar({ ...s, perfil: { ...s.perfil, preferencias: { ...s.perfil.preferencias, modo_oscuro: modoOscuro } } });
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

export function useSesion(): Sesion | null | undefined {
  return useSyncExternalStore(suscribir, obtenerSesion, () => undefined);
}

export function tienePermiso(s: Sesion | null | undefined, permiso: string) {
  return !!s?.perfil.permisos.includes(permiso);
}
