import { NextResponse, type NextRequest } from "next/server";

export const COOKIE_ACCESS = "cf_access_token";
export const COOKIE_REFRESH = "cf_refresh_token";
export const COOKIE_EMPRESAS = "cf_empresas";

export const API_INTERNA = (
  process.env.API_INTERNAL_URL ??
  process.env.NEXT_PUBLIC_API_URL ??
  "http://localhost:8080/api/v1"
).replace(/\/+$/, "");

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

export async function refrescarTokensBackend(refreshToken: string): Promise<{
  access_token: string;
  refresh_token: string;
  expires_in?: number;
  refresh_expires_in?: number;
} | null> {
  try {
    const r = await fetch(`${API_INTERNA}/auth/refresh`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ refresh_token: refreshToken }),
      cache: "no-store",
    });
    if (!r.ok) return null;
    return await r.json();
  } catch {
    return null;
  }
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
