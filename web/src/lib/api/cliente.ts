"use client";

// Cliente REST tipado a partir de api/openapi.yaml (npm run api:tipos).
// - Añade Authorization y X-Sucursal-Id (sucursal activa) a cada petición.
// - Ante un 401 renueva el access token con el refresh token una sola vez y
//   reintenta; si no se puede, cierra la sesión local.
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
    const s = obtenerSesion();
    if (s && !RUTAS_PUBLICAS.includes(schemaPath)) {
      request.headers.set("Authorization", `Bearer ${s.accessToken}`);
      if (s.sucursalId) request.headers.set("X-Sucursal-Id", s.sucursalId);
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
    // Solo se reintentan lecturas: el cuerpo de un POST ya se consumió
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

/** Devuelve data o lanza ErrorApi con el Problem Details de la API. */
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
