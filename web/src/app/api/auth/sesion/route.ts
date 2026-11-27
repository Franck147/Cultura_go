import { NextResponse, type NextRequest } from "next/server";
import {
  API_INTERNA,
  COOKIE_ACCESS,
  COOKIE_REFRESH,
  fijarCookiesSesion,
  leerEmpresasCookie,
  limpiarCookiesSesion,
  refrescarTokensBackend,
} from "@/lib/bff";

export async function GET(req: NextRequest) {
  let access = req.cookies.get(COOKIE_ACCESS)?.value;
  const refresh = req.cookies.get(COOKIE_REFRESH)?.value;
  let renovados: Awaited<ReturnType<typeof refrescarTokensBackend>> = null;

  if (!access && refresh) {
    renovados = await refrescarTokensBackend(refresh);
    access = renovados?.access_token;
  }
  if (!access) {
    return NextResponse.json({ perfil: null }, { status: 401 });
  }

  let r = await fetch(`${API_INTERNA}/auth/me`, {
    headers: { Authorization: `Bearer ${access}` },
    cache: "no-store",
  }).catch(() => null);

  if (r?.status === 401 && refresh && !renovados) {
    renovados = await refrescarTokensBackend(refresh);
    if (renovados) {
      access = renovados.access_token;
      r = await fetch(`${API_INTERNA}/auth/me`, {
        headers: { Authorization: `Bearer ${access}` },
        cache: "no-store",
      }).catch(() => null);
    }
  }

  if (!r || !r.ok) {
    const res = NextResponse.json({ perfil: null }, { status: 401 });
    limpiarCookiesSesion(res);
    return res;
  }

  const perfil = await r.json();
  const empresas = leerEmpresasCookie(req);
  const res = NextResponse.json({
    perfil,
    empresas: empresas.length > 0 ? empresas : [perfil.empresa],
  });
  if (renovados) {
    fijarCookiesSesion(res, { tokens: renovados }, req);
  }
  return res;
}
