"use client";

import createClient, { type Middleware } from "openapi-fetch";
import type { components, paths } from "./esquema";
import { cerrarSesionLocal, obtenerSesion, type EmpresaAcceso, type Perfil } from "../sesion";

export const API_URL = "/api/v1";

export type Problem = components["schemas"]["Problem"];

export class ErrorApi extends Error {
  constructor(
    public status: number,
    public codigo: string,
    mensaje: string,
    public campos: { campo: string; mensaje: string }[] = [],
  ) {
    super(mensaje);
  }
}

const RUTAS_PUBLICAS = ["/auth/login", "/auth/refresh", "/auth/recuperar-clave", "/auth/restablecer-clave", "/auth/aceptar-invitacion"];
let renovando: Promise<boolean> | null = null;

async function renovar(): Promise<boolean> {
  try {
    const r = await fetch("/api/auth/refresh", {
      method: "POST",
      credentials: "include",
      cache: "no-store",
    });
    return r.ok;
  } catch {
    return false;
  }
}

const autenticacion: Middleware = {
  onRequest({ request }) {
    const sinSucursal = request.headers.has("X-Sin-Sucursal");
    if (sinSucursal) {
      request.headers.delete("X-Sin-Sucursal");
      request.headers.delete("X-Sucursal-Id");
    }
    const s = obtenerSesion();
    if (s?.sucursalId && !sinSucursal && !request.headers.get("X-Sucursal-Id")) {
      request.headers.set("X-Sucursal-Id", s.sucursalId);
    }
    return request;
  },
  async onResponse({ request, response, schemaPath }) {
    if (response.status !== 401 || RUTAS_PUBLICAS.includes(schemaPath) || request.headers.get("X-Reintento")) {
      return response;
    }
    renovando ??= renovar().finally(() => (renovando = null));
    if (!(await renovando)) {
      cerrarSesionLocal();
      return response;
    }
    if (request.method !== "GET") return response;
    const reintento = new Request(request, { headers: new Headers(request.headers), credentials: "include" });
    reintento.headers.set("X-Reintento", "1");
    return fetch(reintento);
  },
};

export const api = createClient<paths>({
  baseUrl: API_URL,
  // Listas en query como "a,b" (style: form, explode: false en el contrato, p. ej. sucursal_ids)
  querySerializer: { array: { style: "form", explode: false } },
  fetch: (request: Request) => fetch(new Request(request, { credentials: "include" })),
});
api.use(autenticacion);

export async function ok<T>(p: Promise<{ data?: T; error?: unknown; response: Response }>): Promise<T> {
  let r;
  try {
    r = await p;
  } catch {
    throw new ErrorApi(0, "SIN_CONEXION", "No se pudo conectar con la API.");
  }
  if (r.error !== undefined || !r.response.ok) {
    const e = (r.error ?? {}) as Partial<Problem>;
    throw new ErrorApi(
      r.response.status,
      e.code ?? "ERROR",
      e.detail ?? e.title ?? `Error ${r.response.status}`,
      e.errors ?? [],
    );
  }
  return r.data as T;
}

export type RespuestaSesionBff = {
  perfil: Perfil;
  empresas?: EmpresaAcceso[];
};

async function postBff(ruta: string, body: unknown): Promise<RespuestaSesionBff> {
  let res: Response;
  try {
    res = await fetch(ruta, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      credentials: "include",
      body: JSON.stringify(body),
    });
  } catch {
    throw new ErrorApi(0, "SIN_CONEXION", "No se pudo conectar con el servidor.");
  }
  const datos = await res.json().catch(() => null);
  if (!res.ok) {
    const e = (datos ?? {}) as Partial<Problem>;
    throw new ErrorApi(res.status, e.code ?? "ERROR", e.detail ?? e.title ?? `Error ${res.status}`, e.errors ?? []);
  }
  return datos as RespuestaSesionBff;
}

export const loginBff = (email: string, password: string) => postBff("/api/auth/login", { email, password });
export const cambiarContextoBff = (empresa_id: string) => postBff("/api/auth/contexto", { empresa_id });
export const aceptarInvitacionBff = (body: { token: string; password: string; telefono?: string }) =>
  postBff("/api/auth/aceptar-invitacion", body);
export const logoutBff = () =>
  fetch("/api/auth/logout", { method: "POST", credentials: "include" }).catch(() => {});

export function urlAsset(url?: string | null): string | undefined {
  if (!url) return undefined;
  if (/^https?:\/\//i.test(url) || url.startsWith("data:") || url.startsWith("blob:")) return url;
  if (url.startsWith("/uploads/")) return `/api${url}`;
  return url;
}

async function fetchAutenticado(ruta: string, init: RequestInit, sinSucursal = false): Promise<Response> {
  const construirHeaders = (sucursalId?: string, reintento = false) => {
    const h = new Headers(init.headers);
    if (sucursalId && !sinSucursal) h.set("X-Sucursal-Id", sucursalId);
    if (reintento) h.set("X-Reintento", "1");
    return h;
  };

  let s = obtenerSesion();
  let res: Response;
  try {
    res = await fetch(`${API_URL}${ruta}`, {
      ...init,
      credentials: "include",
      headers: construirHeaders(s?.sucursalId),
    });
  } catch {
    throw new ErrorApi(0, "SIN_CONEXION", "No se pudo conectar con la API.");
  }

  if (res.status === 401) {
    renovando ??= renovar().finally(() => (renovando = null));
    if (await renovando) {
      s = obtenerSesion();
      res = await fetch(`${API_URL}${ruta}`, {
        ...init,
        credentials: "include",
        headers: construirHeaders(s?.sucursalId, true),
      });
    } else {
      cerrarSesionLocal();
    }
  }
  return res;
}

export async function subirArchivo<T>(ruta: string, formData: FormData): Promise<T> {
  const res = await fetchAutenticado(ruta, { method: "POST", body: formData });
  const datos = await res.json().catch(() => null);
  if (!res.ok) {
    const e = (datos ?? {}) as Partial<Problem>;
    throw new ErrorApi(res.status, e.code ?? "ERROR", e.detail ?? e.title ?? `Error ${res.status}`, e.errors ?? []);
  }
  return datos as T;
}

/** Descarga un recurso como texto (p. ej. el CSV completo de un reporte) para procesarlo en el navegador. */
export async function obtenerTexto(ruta: string, opciones?: { sinSucursal?: boolean }): Promise<string> {
  const res = await fetchAutenticado(ruta, { method: "GET" }, opciones?.sinSucursal);
  if (!res.ok) {
    const datos = await res.json().catch(() => null);
    const e = (datos ?? {}) as Partial<Problem>;
    throw new ErrorApi(res.status, e.code ?? "ERROR", e.detail ?? e.title ?? `Error ${res.status}`, e.errors ?? []);
  }
  return res.text();
}

export async function descargarArchivo(ruta: string, nombreArchivo: string, opciones?: { sinSucursal?: boolean }): Promise<void> {
  const res = await fetchAutenticado(ruta, { method: "GET" }, opciones?.sinSucursal);
  if (!res.ok) {
    const datos = await res.json().catch(() => null);
    const e = (datos ?? {}) as Partial<Problem>;
    throw new ErrorApi(res.status, e.code ?? "ERROR", e.detail ?? e.title ?? `Error ${res.status}`, e.errors ?? []);
  }
  const blob = await res.blob();
  const enlace = document.createElement("a");
  const url = URL.createObjectURL(blob);
  enlace.href = url;
  enlace.download = nombreArchivo;
  document.body.appendChild(enlace);
  enlace.click();
  enlace.remove();
  URL.revokeObjectURL(url);
}
