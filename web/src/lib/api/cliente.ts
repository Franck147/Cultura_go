"use client";

import createClient, { type Middleware } from "openapi-fetch";
import type { components, paths } from "./esquema";
import { actualizarTokens, cerrarSesionLocal, obtenerSesion } from "../sesion";

export const API_URL = process.env.NEXT_PUBLIC_API_URL ?? "http://localhost:8080/api/v1";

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

const RUTAS_PUBLICAS = ["/auth/login", "/auth/refresh"];
let renovando: Promise<boolean> | null = null;

async function renovar(): Promise<boolean> {
  const s = obtenerSesion();
  if (!s) return false;
  try {
    const r = await fetch(`${API_URL}/auth/refresh`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ refresh_token: s.refreshToken }),
    });
    if (!r.ok) return false;
    actualizarTokens(await r.json());
    return true;
  } catch {
    return false;
  }
}

const autenticacion: Middleware = {
  onRequest({ request, schemaPath }) {
    const sinSucursal = request.headers.has("X-Sin-Sucursal");
    if (sinSucursal) {
      request.headers.delete("X-Sin-Sucursal");
      request.headers.delete("X-Sucursal-Id");
    }
    const s = obtenerSesion();
    if (s && !RUTAS_PUBLICAS.includes(schemaPath)) {
      request.headers.set("Authorization", `Bearer ${s.accessToken}`);
      if (s.sucursalId && !sinSucursal) {
        request.headers.set("X-Sucursal-Id", s.sucursalId);
      }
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
    const s = obtenerSesion()!;
    const reintento = new Request(request, { headers: new Headers(request.headers) });
    reintento.headers.set("Authorization", `Bearer ${s.accessToken}`);
    reintento.headers.set("X-Reintento", "1");
    return fetch(reintento);
  },
};

export const api = createClient<paths>({ baseUrl: API_URL });
api.use(autenticacion);

export async function ok<T>(p: Promise<{ data?: T; error?: unknown; response: Response }>): Promise<T> {
  let r;
  try {
    r = await p;
  } catch {
    throw new ErrorApi(0, "SIN_CONEXION", "No se pudo conectar con la API. ¿Está corriendo en " + API_URL + "?");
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

export function urlAsset(url?: string | null): string | undefined {
  if (!url) return undefined;
  if (/^https?:\/\//i.test(url) || url.startsWith("data:") || url.startsWith("blob:")) return url;
  if (url.startsWith("/")) {
    try {
      return `${new URL(API_URL).origin}${url}`;
    } catch {
      return url;
    }
  }
  return url;
}

async function fetchAutenticado(ruta: string, init: RequestInit, sinSucursal = false): Promise<Response> {
  const construirHeaders = (token?: string, sucursalId?: string, reintento = false) => {
    const h = new Headers(init.headers);
    if (token) h.set("Authorization", `Bearer ${token}`);
    if (sucursalId && !sinSucursal) h.set("X-Sucursal-Id", sucursalId);
    if (reintento) h.set("X-Reintento", "1");
    return h;
  };

  let s = obtenerSesion();
  let res: Response;
  try {
    res = await fetch(`${API_URL}${ruta}`, { ...init, headers: construirHeaders(s?.accessToken, s?.sucursalId) });
  } catch {
    throw new ErrorApi(0, "SIN_CONEXION", "No se pudo conectar con la API.");
  }

  if (res.status === 401) {
    renovando ??= renovar().finally(() => (renovando = null));
    if (await renovando) {
      s = obtenerSesion();
      res = await fetch(`${API_URL}${ruta}`, { ...init, headers: construirHeaders(s?.accessToken, s?.sucursalId, true) });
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
