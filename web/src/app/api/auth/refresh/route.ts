import { NextResponse, type NextRequest } from "next/server";
import { COOKIE_REFRESH, fijarCookiesSesion, limpiarCookiesSesion, refrescarTokensBackend, rechazarOrigenAjeno } from "@/lib/bff";

export async function POST(req: NextRequest) {
  const rechazo = rechazarOrigenAjeno(req);
  if (rechazo) return rechazo;
  const refresh = req.cookies.get(COOKIE_REFRESH)?.value;
  if (!refresh) {
    const res = NextResponse.json({ code: "NO_AUTENTICADO", detail: "Sin sesión" }, { status: 401 });
    limpiarCookiesSesion(res);
    return res;
  }
  const tokens = await refrescarTokensBackend(refresh);
  if (!tokens) {
    const res = NextResponse.json({ code: "TOKEN_EXPIRADO", detail: "Sesión expirada" }, { status: 401 });
    limpiarCookiesSesion(res);
    return res;
  }
  const res = NextResponse.json({ ok: true });
  fijarCookiesSesion(res, { tokens }, req);
  return res;
}
