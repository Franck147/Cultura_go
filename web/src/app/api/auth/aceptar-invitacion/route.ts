import { NextResponse, type NextRequest } from "next/server";
import { API_INTERNA, fijarCookiesSesion, ipCliente, rechazarOrigenAjeno } from "@/lib/bff";

export async function POST(req: NextRequest) {
  const rechazo = rechazarOrigenAjeno(req);
  if (rechazo) return rechazo;
  const body = await req.text();
  const upstream = await fetch(`${API_INTERNA}/auth/aceptar-invitacion`, {
    method: "POST",
    headers: { "Content-Type": "application/json", ...ipCliente(req) },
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
