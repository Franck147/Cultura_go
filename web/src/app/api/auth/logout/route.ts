import { NextResponse, type NextRequest } from "next/server";
import {
  API_INTERNA,
  COOKIE_ACCESS,
  COOKIE_REFRESH,
  limpiarCookiesSesion,
  olvidarRenovaciones,
  rechazarOrigenAjeno,
  refrescarTokensBackend,
} from "@/lib/bff";

/**
 * Cierra la sesión también en el servidor. El backend exige un access token
 * válido: si venció (o ya no está la cookie) se renueva con el refresh token
 * antes de revocar, para que la sesión no quede viva hasta que expire.
 */
export async function POST(req: NextRequest) {
  const rechazo = rechazarOrigenAjeno(req);
  if (rechazo) return rechazo;

  let access = req.cookies.get(COOKIE_ACCESS)?.value;
  let refresh = req.cookies.get(COOKIE_REFRESH)?.value;
  const refreshOriginal = refresh;

  const revocar = (tok: string, ref?: string) =>
    fetch(`${API_INTERNA}/auth/logout`, {
      method: "POST",
      headers: { "Content-Type": "application/json", Authorization: `Bearer ${tok}` },
      body: JSON.stringify({ refresh_token: ref, todas_las_sesiones: false }),
      cache: "no-store",
    }).catch(() => null);

  let r = access ? await revocar(access, refresh) : null;
  if ((!r || r.status === 401) && refresh) {
    const renovados = await refrescarTokensBackend(refresh);
    if (renovados) {
      access = renovados.access_token;
      refresh = renovados.refresh_token;
      r = await revocar(access, refresh);
    }
  }

  olvidarRenovaciones(refreshOriginal, refresh);
  const res = new NextResponse(null, { status: 204 });
  limpiarCookiesSesion(res);
  // Si el servidor no confirmó la revocación, se informa (las cookies se borran igual)
  if (r && !r.ok && r.status !== 401) res.headers.set("x-logout-servidor", String(r.status));
  return res;
}
