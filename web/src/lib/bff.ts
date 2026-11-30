import { NextResponse, type NextRequest } from "next/server";

export const COOKIE_ACCESS = "cf_access_token";
export const COOKIE_REFRESH = "cf_refresh_token";
export const COOKIE_EMPRESAS = "cf_empresas";

export const API_INTERNA = (
  process.env.API_INTERNAL_URL ??
  process.env.NEXT_PUBLIC_API_URL ??
  "http://localhost:8080/api/v1"
).replace(/\/+$/, "");

/**
 * Cabecera X-Forwarded-For para el backend: el BFF es un proxy más y, sin ella,
 * el límite de intentos (login, recuperación) vería a todos los usuarios como
 * la IP del contenedor web.
 */
export function ipCliente(req: NextRequest): Record<string, string> {
  const xff = req.headers.get("x-forwarded-for") ?? req.headers.get("x-real-ip");
  return xff ? { "x-forwarded-for": xff } : {};
}

export function origenBackend(): string {
  try {
    return new URL(API_INTERNA).origin;
  } catch {
    return "http://localhost:8080";
  }
}

function esCookieSegura(req?: NextRequest): boolean {
  const env = process.env.COOKIE_SECURE;
  if (env === "true") return true;
  if (env === "false") return false;
  if (req) {
    const proto = req.headers.get("x-forwarded-proto") ?? new URL(req.url).protocol.replace(":", "");
    return proto === "https";
  }
  return process.env.NODE_ENV === "production";
}

export function fijarCookiesSesion(
  res: NextResponse,
  datos: {
    tokens: { access_token: string; refresh_token: string; expires_in?: number; refresh_expires_in?: number };
    empresas?: unknown;
  },
  req?: NextRequest,
) {
  const secure = esCookieSegura(req);
  const accessMax = datos.tokens.expires_in ?? 900;
  const refreshMax = datos.tokens.refresh_expires_in ?? 60 * 60 * 24 * 30;

  res.cookies.set(COOKIE_ACCESS, datos.tokens.access_token, {
    httpOnly: true,
    sameSite: "lax",
    secure,
    path: "/",
    maxAge: accessMax,
  });
  res.cookies.set(COOKIE_REFRESH, datos.tokens.refresh_token, {
    httpOnly: true,
    sameSite: "lax",
    secure,
    path: "/",
    maxAge: refreshMax,
  });
  if (datos.empresas !== undefined) {
    res.cookies.set(COOKIE_EMPRESAS, JSON.stringify(datos.empresas), {
      httpOnly: true,
      sameSite: "lax",
      secure,
      path: "/",
      maxAge: refreshMax,
    });
  }
}

export function limpiarCookiesSesion(res: NextResponse) {
  res.cookies.set(COOKIE_ACCESS, "", { httpOnly: true, path: "/", maxAge: 0 });
  res.cookies.set(COOKIE_REFRESH, "", { httpOnly: true, path: "/", maxAge: 0 });
  res.cookies.set(COOKIE_EMPRESAS, "", { httpOnly: true, path: "/", maxAge: 0 });
}

type TokensRefresco = {
  access_token: string;
  refresh_token: string;
  expires_in?: number;
  refresh_expires_in?: number;
};

const renovacionesEnCurso = new Map<string, Promise<TokensRefresco | null>>();
// Resultado de renovaciones recientes por refresh token anterior. Varias pestañas
// (o peticiones en paralelo) que llegan con el mismo token viejo reciben el mismo
// par nuevo en lugar de rotarlo otra vez: con rotaciones encadenadas, una
// respuesta que llega tarde dejaba en la cookie un token ya reemplazado y la
// sesión se cerraba al vencer la gracia del backend (30 s).
const renovacionesRecientes = new Map<string, { tokens: TokensRefresco; vence: number }>();
const VIGENCIA_RENOVACION_MS = 25_000;

function limpiarRecientes(ahora: number) {
  for (const [k, v] of renovacionesRecientes) if (v.vence <= ahora) renovacionesRecientes.delete(k);
}

export function refrescarTokensBackend(refreshToken: string): Promise<TokensRefresco | null> {
  const ahora = Date.now();
  limpiarRecientes(ahora);
  const reciente = renovacionesRecientes.get(refreshToken);
  if (reciente) return Promise.resolve(reciente.tokens);
  const existente = renovacionesEnCurso.get(refreshToken);
  if (existente) return existente;

  const promesa = (async () => {
    try {
      const r = await fetch(`${API_INTERNA}/auth/refresh`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ refresh_token: refreshToken }),
        cache: "no-store",
      });
      if (!r.ok) return null;
      const tokens = (await r.json()) as TokensRefresco;
      renovacionesRecientes.set(refreshToken, { tokens, vence: Date.now() + VIGENCIA_RENOVACION_MS });
      return tokens;
    } catch {
      return null;
    } finally {
      renovacionesEnCurso.delete(refreshToken);
    }
  })();

  renovacionesEnCurso.set(refreshToken, promesa);
  return promesa;
}

/** Olvida las renovaciones guardadas de una sesión (al cerrarla ya no deben reutilizarse). */
export function olvidarRenovaciones(...tokens: (string | undefined)[]) {
  const quitar = new Set(tokens.filter(Boolean) as string[]);
  for (const [k, v] of renovacionesRecientes) {
    if (quitar.has(k) || quitar.has(v.tokens.refresh_token)) renovacionesRecientes.delete(k);
  }
}

const METODOS_SEGUROS = new Set(["GET", "HEAD", "OPTIONS"]);

/** Orígenes válidos: el del propio panel (según el host de la petición) y los de ORIGENES_PERMITIDOS. */
function origenesPermitidos(req: NextRequest): Set<string> {
  const permitidos = new Set<string>();
  const host = req.headers.get("x-forwarded-host") ?? req.headers.get("host");
  if (host) {
    const proto = req.headers.get("x-forwarded-proto") ?? new URL(req.url).protocol.replace(":", "");
    permitidos.add(`${proto}://${host}`);
  }
  permitidos.add(new URL(req.url).origin);
  for (const o of (process.env.ORIGENES_PERMITIDOS ?? "").split(",")) {
    if (o.trim()) permitidos.add(o.trim().replace(/\/+$/, ""));
  }
  return permitidos;
}

/**
 * Protección CSRF: toda mutación debe venir del propio panel. Los navegadores
 * envían Origin en POST/PUT/PATCH/DELETE; si falta se usa Referer. Devuelve la
 * respuesta 403 a enviar o null si el origen es válido.
 */
export function rechazarOrigenAjeno(req: NextRequest): NextResponse | null {
  if (METODOS_SEGUROS.has(req.method)) return null;
  let origen = req.headers.get("origin");
  if (!origen || origen === "null") {
    const referer = req.headers.get("referer");
    try {
      origen = referer ? new URL(referer).origin : null;
    } catch {
      origen = null;
    }
  }
  if (origen && origenesPermitidos(req).has(origen.replace(/\/+$/, ""))) return null;
  return NextResponse.json(
    { code: "ORIGEN_NO_PERMITIDO", title: "Origen no permitido", detail: "La petición no proviene del panel" },
    { status: 403 },
  );
}

export function leerEmpresasCookie(req: NextRequest): unknown[] {
  const raw = req.cookies.get(COOKIE_EMPRESAS)?.value;
  if (!raw) return [];
  try {
    const parsed = JSON.parse(raw);
    return Array.isArray(parsed) ? parsed : [];
  } catch {
    return [];
  }
}
