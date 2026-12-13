import { NextResponse, type NextRequest } from "next/server";

// Mismos nombres que en lib/bff.ts (el proxy no comparte módulos con el resto de la app)
const COOKIE_ACCESS = "cf_access_token";
const COOKIE_REFRESH = "cf_refresh_token";

/** Pantallas que no requieren sesión. */
const PUBLICAS = ["/login", "/recuperar-clave", "/invitacion", "/t"];

/**
 * Sin cookies de sesión, cualquier pantalla del panel redirige al login y
 * recuerda a dónde se quería ir. La validez real de la sesión y los permisos
 * los decide la API; desde /login no se redirige al panel para no entrar en
 * bucle cuando la cookie quedó vieja.
 */
export function proxy(req: NextRequest) {
  const { pathname, search } = req.nextUrl;
  if (PUBLICAS.some((p) => pathname === p || pathname.startsWith(`${p}/`))) return NextResponse.next();

  const conSesion = req.cookies.has(COOKIE_ACCESS) || req.cookies.has(COOKIE_REFRESH);
  if (conSesion) return NextResponse.next();

  const login = new URL("/login", req.url);
  if (pathname !== "/") login.searchParams.set("siguiente", `${pathname}${search}`);
  return NextResponse.redirect(login);
}

export const config = {
  // Todo menos la API/BFF, los recursos de Next y los archivos estáticos (con extensión)
  matcher: ["/((?!api/|_next/static|_next/image|favicon.ico|.*\\.[a-zA-Z0-9]+$).*)"],
};
