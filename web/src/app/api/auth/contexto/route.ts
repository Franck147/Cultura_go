import { NextResponse, type NextRequest } from "next/server";
import { API_INTERNA, COOKIE_ACCESS, COOKIE_REFRESH, fijarCookiesSesion, refrescarTokensBackend, rechazarOrigenAjeno } from "@/lib/bff";

export async function POST(req: NextRequest) {
  const rechazo = rechazarOrigenAjeno(req);
  if (rechazo) return rechazo;
  let access = req.cookies.get(COOKIE_ACCESS)?.value;
  const refresh = req.cookies.get(COOKIE_REFRESH)?.value;
  let renovados: Awaited<ReturnType<typeof refrescarTokensBackend>> = null;

  if (!access && refresh) {
    renovados = await refrescarTokensBackend(refresh);
    access = renovados?.access_token;
  }
  if (!access) {
    return NextResponse.json({ code: "NO_AUTENTICADO", detail: "Sesión requerida" }, { status: 401 });
  }
  const body = await req.text();
  const enviar = (tok: string) =>
    fetch(`${API_INTERNA}/auth/contexto`, {
      method: "POST",
      headers: { "Content-Type": "application/json", Authorization: `Bearer ${tok}` },
      body,
      cache: "no-store",
    }).catch(() => null);

  let upstream = await enviar(access);
  if (upstream && upstream.status === 401 && refresh && !renovados) {
    renovados = await refrescarTokensBackend(refresh);
    if (renovados) {
      upstream = await enviar(renovados.access_token);
    }
  }

  if (!upstream) {
    return NextResponse.json({ code: "SIN_CONEXION", detail: "Error conectando al servidor" }, { status: 502 });
  }
  const data = await upstream.json().catch(() => null);
  if (!upstream.ok) {
    return NextResponse.json(data ?? { code: "ERROR" }, { status: upstream.status });
  }
  const res = NextResponse.json({ perfil: data.perfil, empresas: data.empresas ?? [data.perfil.empresa] });
  fijarCookiesSesion(res, data, req);
  return res;
}
