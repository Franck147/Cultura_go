import { NextResponse, type NextRequest } from "next/server";
import {
  API_INTERNA,
  COOKIE_ACCESS,
  COOKIE_REFRESH,
  fijarCookiesSesion,
  ipCliente,
  limpiarCookiesSesion,
  rechazarOrigenAjeno,
  refrescarTokensBackend,
} from "@/lib/bff";

// Rutas que entregan o invalidan tokens: solo se usan por /api/auth/* (cookies
// httpOnly). Por el proxy genérico expondrían los tokens al JavaScript del
// navegador. El resto de /auth (me, password, recuperar-clave…) sí pasa.
const RUTAS_BLOQUEADAS = new Set(["auth/login", "auth/refresh", "auth/logout", "auth/contexto", "auth/aceptar-invitacion"]);

async function reenviar(req: NextRequest, context: { params: Promise<{ path: string[] }> }) {
  const { path } = await context.params;
  if (RUTAS_BLOQUEADAS.has(path.join("/").replace(/\/+$/, ""))) {
    return NextResponse.json({ code: "NO_ENCONTRADO", detail: "Ruta no disponible" }, { status: 404 });
  }
  const rechazo = rechazarOrigenAjeno(req);
  if (rechazo) return rechazo;
  const search = req.nextUrl.search;
  const destino = `${API_INTERNA}/${path.join("/")}${search}`;

  let access = req.cookies.get(COOKIE_ACCESS)?.value;
  const refresh = req.cookies.get(COOKIE_REFRESH)?.value;
  let renovados: Awaited<ReturnType<typeof refrescarTokensBackend>> = null;

  const cuerpo = req.method === "GET" || req.method === "HEAD" ? undefined : await req.arrayBuffer();

  const enviarConToken = async (tok?: string) => {
    const h = new Headers();
    const ct = req.headers.get("content-type");
    if (ct) h.set("content-type", ct);
    const accept = req.headers.get("accept");
    if (accept) h.set("accept", accept);
    const suc = req.headers.get("x-sucursal-id");
    if (suc) h.set("x-sucursal-id", suc);
    for (const [k, v] of Object.entries(ipCliente(req))) h.set(k, v);
    if (tok) h.set("authorization", `Bearer ${tok}`);
    return fetch(destino, {
      method: req.method,
      headers: h,
      body: cuerpo,
      cache: "no-store",
    });
  };

  let upstream: Response;
  try {
    upstream = await enviarConToken(access);
  } catch {
    return NextResponse.json(
      { code: "SIN_CONEXION", title: "Sin conexión", detail: "No se pudo conectar con la API" },
      { status: 502 },
    );
  }

  if (upstream.status === 401 && refresh) {
    renovados = await refrescarTokensBackend(refresh);
    if (renovados) {
      access = renovados.access_token;
      upstream = await enviarConToken(access);
    }
  }

  const outHeaders = new Headers();
  const resCt = upstream.headers.get("content-type");
  if (resCt) outHeaders.set("content-type", resCt);
  const resDisp = upstream.headers.get("content-disposition");
  if (resDisp) outHeaders.set("content-disposition", resDisp);

  const bytes = upstream.status === 204 ? null : await upstream.arrayBuffer();
  const res = new NextResponse(bytes, { status: upstream.status, headers: outHeaders });
  if (renovados) {
    fijarCookiesSesion(res, { tokens: renovados }, req);
  } else if (upstream.status === 401 && !refresh) {
    limpiarCookiesSesion(res);
  }
  return res;
}

export const GET = reenviar;
export const POST = reenviar;
export const PUT = reenviar;
export const PATCH = reenviar;
export const DELETE = reenviar;
