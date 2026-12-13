"use client";

import { useEffect, useRef, useState } from "react";
import Link from "next/link";
import { usePathname, useRouter } from "next/navigation";
import { useQueryClient } from "@tanstack/react-query";
import {
  Building2,
  ChevronDown,
  CreditCard,
  LogOut,
  Menu,
  Moon,
  Search,
  Settings,
  ShieldAlert,
  Store,
  Sun,
  User,
  X,
} from "lucide-react";
import { AnimatePresence, motion } from "motion/react";
import { cambiarContextoBff, logoutBff } from "@/lib/api/cliente";
import { cambiarSucursal, cerrarSesionLocal, establecerSesion, tienePermiso, useSesion } from "@/lib/sesion";
import { useAlternarTema } from "@/lib/hooks";
import { TODOS_LOS_ITEMS, esRutaActiva, puedeVerRuta, type ItemMenu } from "@/lib/navegacion";
import { CURVA } from "@/components/animacion";
import { BuscadorGlobal } from "@/components/buscador-global";
import { Avisos } from "@/components/formulario";
import { MenuLateral } from "@/components/menu-lateral";
import { Cargando, ImagenSegura, Vacio } from "@/components/ui";

export function MarcoPanel({ children }: { children: React.ReactNode }) {
  const sesion = useSesion();
  const router = useRouter();
  const ruta = usePathname();
  const queryClient = useQueryClient();
  const { oscuro, alternar } = useAlternarTema();

  const [menuAbierto, setMenuAbierto] = useState(false);
  const [buscadorAbierto, setBuscadorAbierto] = useState(false);
  const [avatarAbierto, setAvatarAbierto] = useState(false);
  const [cambiandoEmpresa, setCambiandoEmpresa] = useState(false);
  const avatarRef = useRef<HTMLDivElement>(null);

  useEffect(() => {
    if (sesion === null) {
      // Sesión expirada o cerrada en otra pestaña: no deben quedar datos en caché
      queryClient.clear();
      const siguiente = window.location.pathname + window.location.search;
      router.replace(siguiente && siguiente !== "/" ? `/login?siguiente=${encodeURIComponent(siguiente)}` : "/login");
    }
  }, [sesion, router, queryClient]);

  // Otro usuario o empresa: se descarta todo; otra sucursal: se recargan los datos
  const claveUsuario = sesion ? `${sesion.perfil.usuario.id}|${sesion.perfil.empresa.id}` : null;
  const claveSucursal = sesion?.sucursalId ?? null;
  const anterior = useRef<{ usuario: string | null; sucursal: string | null }>({ usuario: null, sucursal: null });
  useEffect(() => {
    const previo = anterior.current;
    if (previo.usuario && claveUsuario && previo.usuario !== claveUsuario) {
      queryClient.clear();
    } else if (previo.sucursal && claveSucursal && previo.sucursal !== claveSucursal) {
      void queryClient.resetQueries();
    }
    anterior.current = { usuario: claveUsuario, sucursal: claveSucursal };
  }, [claveUsuario, claveSucursal, queryClient]);

  // Quien no tiene Dashboard (p. ej. el almacenero) entra directo a su primer módulo
  const destinoInicio =
    sesion && ruta === "/inicio" && !tienePermiso(sesion, "dashboard.ver")
      ? TODOS_LOS_ITEMS.find((i) => i.href !== "/inicio" && i.visible((p) => tienePermiso(sesion, p)))?.href
      : undefined;
  useEffect(() => {
    if (destinoInicio) router.replace(destinoInicio);
  }, [destinoInicio, router]);

  useEffect(() => {
    const fuera = (e: MouseEvent) => {
      if (avatarRef.current && !avatarRef.current.contains(e.target as Node)) {
        setAvatarAbierto(false);
      }
    };
    document.addEventListener("mousedown", fuera);
    return () => document.removeEventListener("mousedown", fuera);
  }, []);

  if (!sesion) {
    return (
      <div className="grid min-h-screen place-items-center bg-fondo">
        <Cargando />
      </div>
    );
  }

  const { perfil } = sesion;
  const puede = (p: string) => tienePermiso(sesion, p);
  const nombre = [perfil.usuario.nombres, perfil.usuario.apellidos].filter(Boolean).join(" ");
  const iniciales = (perfil.usuario.nombres?.[0] ?? "U").toUpperCase();
  const empresas = sesion.empresas && sesion.empresas.length > 0 ? sesion.empresas : [perfil.empresa];

  async function salir() {
    setAvatarAbierto(false);
    try {
      await logoutBff();
    } finally {
      cerrarSesionLocal();
      queryClient.clear();
      router.replace("/login");
    }
  }

  async function cambiarEmpresa(empresaId: string) {
    if (!empresaId || empresaId === perfil.empresa.id || cambiandoEmpresa) return;
    setCambiandoEmpresa(true);
    try {
      const r = await cambiarContextoBff(empresaId);
      establecerSesion(r.perfil, r.empresas);
      queryClient.clear();
    } finally {
      setCambiandoEmpresa(false);
    }
  }

  const selectorSucursal = (id: string) => (
    <select
      id={id}
      value={sesion.sucursalId}
      onChange={(e) => cambiarSucursal(e.target.value)}
      className="w-full rounded-lg border border-borde bg-superficie-alt/60 px-2.5 py-1.5 text-sm font-medium text-tinta focus:border-marca focus:outline-none"
    >
      {perfil.sucursales.map((s) => (
        <option key={s.id} value={s.id}>{s.nombre}</option>
      ))}
    </select>
  );

  const barra = () => (
    <nav className="flex h-full flex-col border-r border-borde bg-superficie">
      <div className="flex items-center gap-2 px-4 pb-3 pt-4">
        <Link href="/inicio" onClick={() => setMenuAbierto(false)} className="block min-w-0 flex-1" aria-label={`${perfil.empresa.nombre_comercial} · inicio`}>
          {perfil.empresa.logo_url ? (
            <ImagenSegura url={perfil.empresa.logo_url} alt={perfil.empresa.nombre_comercial} className="h-12 w-full rounded-xl object-contain" />
          ) : (
            // eslint-disable-next-line @next/next/no-img-element
            <img src="/marca/logo-cultura-fit.webp" alt={perfil.empresa.nombre_comercial} className="h-12 w-full rounded-xl object-cover shadow-sm" />
          )}
        </Link>
        <button
          type="button"
          onClick={() => setMenuAbierto(false)}
          className="rounded-md p-1 text-tenue hover:bg-superficie-alt hover:text-tinta lg:hidden"
          aria-label="Cerrar menú"
        >
          <X className="size-5" />
        </button>
      </div>

      <div className="mx-3 space-y-3 border-b border-borde pb-3">
        <Link href="/perfil" onClick={() => setMenuAbierto(false)} className="flex items-center gap-2.5 rounded-lg p-1.5 transition-colors hover:bg-superficie-alt">
          <span className="grid size-9 shrink-0 place-items-center rounded-full bg-marca text-sm font-semibold text-white">{iniciales}</span>
          <span className="min-w-0">
            <span className="block truncate text-sm font-semibold text-tinta">{nombre}</span>
            <span className="mt-0.5 inline-block rounded-md bg-marca-suave px-1.5 py-px text-[10px] font-semibold uppercase tracking-wide text-marca">
              {perfil.empleado.rol.nombre}
            </span>
          </span>
        </Link>
        <div className="px-1.5">
          <label htmlFor="sucursal-lateral" className="mb-1 flex items-center gap-1.5 text-[10px] font-semibold uppercase tracking-wider text-tenue">
            <Store className="size-3" aria-hidden /> Sucursal activa
          </label>
          {selectorSucursal("sucursal-lateral")}
        </div>
      </div>

      <div className="flex-1 overflow-y-auto px-3 py-4">
        <MenuLateral ruta={ruta} puede={puede} onNavegar={() => setMenuAbierto(false)} />
      </div>

      <div className="border-t border-borde p-3">
        <button
          type="button"
          onClick={salir}
          className="flex w-full cursor-pointer items-center justify-center gap-2 rounded-xl border border-red-300 px-3 py-2 text-sm font-medium text-red-600 transition-colors hover:bg-red-50 dark:border-red-900 dark:text-red-400 dark:hover:bg-red-950/40"
        >
          <LogOut className="size-4" aria-hidden /> Cerrar sesión
        </button>
      </div>
    </nav>
  );

  const navInferior = ["/inicio", "/vender", "/ventas", "/inventario"]
    .map((href) => TODOS_LOS_ITEMS.find((m) => m.href === href && m.visible(puede)))
    .filter((m): m is ItemMenu => Boolean(m));

  return (
    <div className="min-h-screen lg:grid lg:grid-cols-[256px_minmax(0,1fr)]">
      <aside className="ocultar-impresion hidden lg:sticky lg:top-0 lg:block lg:h-screen">{barra()}</aside>

      <AnimatePresence>
        {menuAbierto && (
          <div className="ocultar-impresion fixed inset-0 z-40 lg:hidden">
            <motion.div
              initial={{ opacity: 0 }}
              animate={{ opacity: 1 }}
              exit={{ opacity: 0 }}
              transition={{ duration: 0.18 }}
              className="absolute inset-0 bg-black/50 backdrop-blur-[1px]"
              onClick={() => setMenuAbierto(false)}
            />
            <motion.aside
              initial={{ x: "-100%" }}
              animate={{ x: 0 }}
              exit={{ x: "-100%" }}
              transition={{ duration: 0.22, ease: CURVA }}
              className="absolute inset-y-0 left-0 w-72 shadow-2xl"
            >
              {barra()}
            </motion.aside>
          </div>
        )}
      </AnimatePresence>

      <div className="min-w-0">
        <header className="ocultar-impresion sticky top-0 z-30 flex flex-wrap items-center gap-2.5 border-b border-borde bg-superficie/90 px-4 py-2.5 backdrop-blur sm:px-6">
          <button
            type="button"
            className="rounded-lg p-1.5 text-tinta hover:bg-superficie-alt lg:hidden"
            onClick={() => setMenuAbierto(!menuAbierto)}
            aria-label="Menú"
          >
            {menuAbierto ? <X className="size-5" /> : <Menu className="size-5" />}
          </button>

          <button
            type="button"
            aria-label="Buscar módulo o producto (Ctrl+K)"
            onClick={() => setBuscadorAbierto(true)}
            className="flex min-w-0 flex-1 items-center justify-between gap-2 rounded-lg border border-borde bg-superficie-alt/70 px-3 py-1.5 text-sm text-tenue transition-colors hover:border-marca/40 hover:text-tinta sm:max-w-xs"
          >
            <span className="flex min-w-0 items-center gap-2">
              <Search className="size-4 shrink-0" aria-hidden />
              <span className="truncate">Buscar módulo, producto…</span>
            </span>
            <kbd className="hidden rounded border border-borde bg-superficie px-1.5 py-0.5 text-[10px] font-medium text-tenue md:inline">
              Ctrl K
            </kbd>
          </button>

          <div className="ml-auto flex items-center gap-2 text-sm">
            {empresas.length > 1 && (
              <div className="hidden items-center gap-1.5 md:flex">
                <Building2 className="size-4 text-tenue" aria-hidden />
                <label htmlFor="empresa-activa" className="sr-only">Empresa activa</label>
                <select
                  id="empresa-activa"
                  value={perfil.empresa.id}
                  disabled={cambiandoEmpresa}
                  onChange={(e) => cambiarEmpresa(e.target.value)}
                  className="max-w-44 rounded-lg border border-borde bg-superficie px-2.5 py-1.5 text-sm text-tinta focus:border-marca focus:outline-none"
                >
                  {empresas.map((emp) => (
                    <option key={emp.id} value={emp.id}>{emp.nombre_comercial}</option>
                  ))}
                </select>
              </div>
            )}

            <div className="flex items-center gap-1.5 lg:hidden">
              <Store className="size-4 shrink-0 text-tenue" aria-hidden />
              <label htmlFor="sucursal" className="sr-only">Sucursal activa</label>
              <select
                id="sucursal"
                value={sesion.sucursalId}
                onChange={(e) => cambiarSucursal(e.target.value)}
                className="max-w-36 rounded-lg border border-borde bg-superficie px-2.5 py-1.5 text-sm text-tinta focus:border-marca focus:outline-none sm:max-w-48"
              >
                {perfil.sucursales.map((s) => (
                  <option key={s.id} value={s.id}>{s.nombre}</option>
                ))}
              </select>
            </div>

            <div ref={avatarRef} className="relative">
              <button
                type="button"
                onClick={() => setAvatarAbierto((v) => !v)}
                aria-expanded={avatarAbierto}
                aria-haspopup="menu"
                className="flex cursor-pointer items-center gap-2 rounded-lg border border-borde bg-superficie px-2 py-1 text-sm transition-colors hover:bg-superficie-alt"
              >
                <span className="grid size-7 place-items-center rounded-full bg-marca-suave text-xs font-semibold text-marca">
                  {iniciales}
                </span>
                <span className="hidden max-w-28 truncate font-medium text-tinta md:inline">{perfil.usuario.nombres}</span>
                <ChevronDown className="size-3.5 text-tenue" aria-hidden />
              </button>

              <AnimatePresence>
                {avatarAbierto && (
                  <motion.div
                    role="menu"
                    initial={{ opacity: 0, y: 6, scale: 0.97 }}
                    animate={{ opacity: 1, y: 0, scale: 1 }}
                    exit={{ opacity: 0, y: 4, scale: 0.97 }}
                    transition={{ duration: 0.15, ease: CURVA }}
                    className="absolute right-0 mt-2 w-60 rounded-xl border border-borde bg-superficie p-1.5 shadow-xl"
                  >
                    <div className="border-b border-borde px-3 py-2">
                      <p className="truncate text-sm font-medium text-tinta">{nombre}</p>
                      <p className="truncate text-xs text-tenue">{perfil.empleado.rol.nombre}</p>
                    </div>
                    <div className="py-1">
                      <Link href="/perfil" onClick={() => setAvatarAbierto(false)} role="menuitem"
                        className="flex items-center gap-2.5 rounded-lg px-3 py-2 text-sm text-tinta hover:bg-superficie-alt">
                        <User className="size-4 text-tenue" /> Mi perfil
                      </Link>
                      {puede("suscripcion.gestionar") && (
                        <Link href="/configuracion?tab=suscripcion" onClick={() => setAvatarAbierto(false)} role="menuitem"
                          className="flex items-center gap-2.5 rounded-lg px-3 py-2 text-sm text-tinta hover:bg-superficie-alt">
                          <CreditCard className="size-4 text-tenue" /> Suscripción
                        </Link>
                      )}
                      {puede("empresa.configurar") && (
                        <Link href="/configuracion" onClick={() => setAvatarAbierto(false)} role="menuitem"
                          className="flex items-center gap-2.5 rounded-lg px-3 py-2 text-sm text-tinta hover:bg-superficie-alt">
                          <Settings className="size-4 text-tenue" /> Configuración
                        </Link>
                      )}
                    </div>
                    <div className="border-t border-borde py-1">
                      <button
                        type="button"
                        role="menuitem"
                        onClick={() => alternar()}
                        className="flex w-full cursor-pointer items-center justify-between rounded-lg px-3 py-2 text-sm text-tinta hover:bg-superficie-alt"
                      >
                        <span className="flex items-center gap-2.5">
                          {oscuro ? <Sun className="size-4 text-amber-400" /> : <Moon className="size-4 text-tenue" />}
                          Modo oscuro
                        </span>
                        <span className={`inline-flex h-5 w-9 items-center rounded-full p-0.5 transition-colors ${oscuro ? "bg-marca" : "bg-borde"}`}>
                          <span className={`size-4 rounded-full bg-white shadow transition-transform ${oscuro ? "translate-x-4" : "translate-x-0"}`} />
                        </span>
                      </button>
                    </div>
                    <div className="border-t border-borde pt-1">
                      <button
                        type="button"
                        role="menuitem"
                        onClick={salir}
                        className="flex w-full cursor-pointer items-center gap-2.5 rounded-lg px-3 py-2 text-sm text-red-600 hover:bg-red-50 dark:text-red-400 dark:hover:bg-red-950/40"
                      >
                        <LogOut className="size-4" /> Cerrar sesión
                      </button>
                    </div>
                  </motion.div>
                )}
              </AnimatePresence>
            </div>
          </div>
        </header>

        <main className="mx-auto max-w-7xl px-4 pb-24 pt-6 sm:px-6 sm:pb-8">
          {destinoInicio ? (
            <Cargando />
          ) : puedeVerRuta(ruta, puede) ? (
            children
          ) : (
            <div className="grid min-h-[50vh] place-items-center">
              <Vacio
                icono={ShieldAlert}
                titulo="Sin acceso"
                texto="Tu rol no tiene permiso para abrir esta pantalla. Pide acceso a un administrador."
                accion={<Link href="/inicio" className="text-sm font-medium text-marca hover:underline">Ir al inicio</Link>}
              />
            </div>
          )}
        </main>
      </div>

      <nav
        aria-label="Navegación rápida móvil"
        className="ocultar-impresion fixed inset-x-0 bottom-0 z-30 flex items-center justify-around border-t border-borde bg-superficie/95 px-2 py-1.5 backdrop-blur sm:hidden"
      >
        {navInferior.map((m) => {
          const activo = esRutaActiva(ruta, m.href);
          return (
            <Link
              key={m.href}
              href={m.href}
              className={`flex min-w-0 flex-1 flex-col items-center gap-0.5 rounded-lg py-1 text-[11px] font-medium ${
                activo ? "text-marca" : "text-tenue"
              }`}
            >
              <m.icono className="size-4" aria-hidden />
              <span className="truncate">{m.etiqueta}</span>
            </Link>
          );
        })}
        <button
          type="button"
          onClick={() => setMenuAbierto(true)}
          className="flex min-w-0 flex-1 flex-col items-center gap-0.5 rounded-lg py-1 text-[11px] font-medium text-tenue"
        >
          <Menu className="size-4" aria-hidden />
          <span>Más</span>
        </button>
      </nav>

      <BuscadorGlobal
        abierto={buscadorAbierto}
        onAbrir={() => setBuscadorAbierto(true)}
        onCerrar={() => setBuscadorAbierto(false)}
      />
      <Avisos />
    </div>
  );
}
