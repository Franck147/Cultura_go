import { NextResponse, type NextRequest } from "next/server";
import { API_INTERNA, COOKIE_ACCESS, fijarCookiesSesion } from "@/lib/bff";

export async function POST(req: NextRequest) {
  const access = req.cookies.get(COOKIE_ACCESS)?.value;
  if (!access) {
    return NextResponse.json({ code: "NO_AUTENTICADO", detail: "Sesión requerida" }, { status: 401 });
  }
  const body = await req.text();
  const upstream = await fetch(`${API_INTERNA}/auth/contexto`, {
    method: "POST",
    headers: { "Content-Type": "application/json", Authorization: `Bearer ${access}` },
    body,
    cache: "no-store",
  }).catch(() => null);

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
