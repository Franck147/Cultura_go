import { NextResponse, type NextRequest } from "next/server";
import { API_INTERNA, COOKIE_ACCESS, COOKIE_REFRESH, limpiarCookiesSesion } from "@/lib/bff";

export async function POST(req: NextRequest) {
  const access = req.cookies.get(COOKIE_ACCESS)?.value;
  const refresh = req.cookies.get(COOKIE_REFRESH)?.value;
  if (access) {
    await fetch(`${API_INTERNA}/auth/logout`, {
      method: "POST",
      headers: { "Content-Type": "application/json", Authorization: `Bearer ${access}` },
      body: JSON.stringify({ refresh_token: refresh, todas_las_sesiones: false }),
      cache: "no-store",
    }).catch(() => {});
  }
  const res = new NextResponse(null, { status: 204 });
  limpiarCookiesSesion(res);
  return res;
}
