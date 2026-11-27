"use client";

import { useSyncExternalStore } from "react";
import type { components } from "./api/esquema";
import { aplicarTema } from "./tema";

export type Perfil = components["schemas"]["Perfil"];
export type EmpresaAcceso = components["schemas"]["EmpresaAcceso"];

export type Sesion = {
  perfil: Perfil;
  sucursalId: string;
  empresas?: EmpresaAcceso[];
};

const CLAVE_SUCURSAL = "culturafit.sucursal_id";
const oyentes = new Set<() => void>();
let actual: Sesion | null | undefined = undefined;
let hidratando: Promise<void> | null = null;

function leerSucursalGuardada(): string {
  if (typeof window === "undefined") return "";
  try {
    return window.localStorage.getItem(CLAVE_SUCURSAL) ?? "";
  } catch {
    return "";
  }
}

function guardarSucursal(sucursalId: string) {
  if (typeof window === "undefined") return;
  try {
    if (sucursalId) window.localStorage.setItem(CLAVE_SUCURSAL, sucursalId);
    else window.localStorage.removeItem(CLAVE_SUCURSAL);
  } catch {
    // sin almacenamiento disponible
  }
}

function notificar() {
  oyentes.forEach((o) => o());
}

function elegirSucursal(perfil: Perfil, preferida?: string): string {
  const act = preferida && perfil.sucursales.some((s) => s.id === preferida) ? preferida : "";
  if (act) return act;
  return (
    perfil.sucursales.find((s) => s.id === perfil.sucursal_predeterminada_id)?.id ??
    perfil.sucursales[0]?.id ??
    ""
  );
}

export async function hidratarSesion(): Promise<void> {
  if (typeof window === "undefined") return;
  if (actual !== undefined) return;
  if (hidratando) return hidratando;
  hidratando = (async () => {
    try {
      const r = await fetch("/api/auth/sesion", { credentials: "include", cache: "no-store" });
      if (!r.ok) {
        actual = null;
        return;
      }
      const d = (await r.json()) as { perfil: Perfil; empresas?: EmpresaAcceso[] };
      establecerSesion(d.perfil, d.empresas);
    } catch {
      actual = null;
    } finally {
      hidratando = null;
      notificar();
    }
  })();
  return hidratando;
}

export function establecerSesion(perfil: Perfil, empresas?: EmpresaAcceso[]) {
  if (typeof perfil.preferencias?.modo_oscuro === "boolean") {
    aplicarTema(perfil.preferencias.modo_oscuro);
  }
  const sucursalId = elegirSucursal(perfil, actual?.sucursalId ?? leerSucursalGuardada());
  guardarSucursal(sucursalId);
  actual = {
    perfil,
    sucursalId,
    empresas: empresas ?? (actual ? actual.empresas : undefined) ?? [perfil.empresa],
  };
  notificar();
}

export function obtenerSesion(): Sesion | null | undefined {
  return actual;
}

export function actualizarPerfil(perfil: Perfil) {
  if (!actual) return;
  const sucursalId = elegirSucursal(perfil, actual.sucursalId);
  guardarSucursal(sucursalId);
  const empresas = actual.empresas?.map((e) => (e.id === perfil.empresa.id ? perfil.empresa : e));
  actual = { ...actual, perfil, sucursalId, empresas };
  notificar();
}

export function actualizarPreferenciasLocal(modoOscuro: boolean) {
  if (!actual) return;
  actual = {
    ...actual,
    perfil: { ...actual.perfil, preferencias: { ...actual.perfil.preferencias, modo_oscuro: modoOscuro } },
  };
  notificar();
}

export function cambiarSucursal(sucursalId: string) {
  if (!actual) return;
  guardarSucursal(sucursalId);
  actual = { ...actual, sucursalId };
  notificar();
}

export function cerrarSesionLocal() {
  actual = null;
  guardarSucursal("");
  notificar();
}

function suscribir(o: () => void) {
  oyentes.add(o);
  if (typeof window !== "undefined" && actual === undefined && !hidratando) {
    void hidratarSesion();
  }
  return () => {
    oyentes.delete(o);
  };
}

export function useSesion(): Sesion | null | undefined {
  return useSyncExternalStore(suscribir, obtenerSesion, () => undefined);
}

export function tienePermiso(s: Sesion | null | undefined, permiso: string) {
  return !!s?.perfil.permisos.includes(permiso);
}
