"use client";

import { useEffect, useRef, useState } from "react";
import Link from "next/link";
import { usePathname, useRouter } from "next/navigation";
import { useQueryClient } from "@tanstack/react-query";
import {
  BarChart3,
  Boxes,
  Building2,
  ChevronDown,
  CreditCard,
  Dumbbell,
  FileSpreadsheet,
  FileText,
  LayoutDashboard,
  LogOut,
  Menu,
  Moon,
  Package,
  Receipt,
  Search,
  Settings,
  ShieldCheck,
  ShoppingBag,
  Store,
  Sun,
  Truck,
  User,
  Users,
  Wallet,
  X,
} from "lucide-react";
import { AnimatePresence, motion } from "motion/react";
import { cambiarContextoBff, logoutBff } from "@/lib/api/cliente";
import { cambiarSucursal, cerrarSesionLocal, establecerSesion, tienePermiso, useSesion } from "@/lib/sesion";
import { useAlternarTema } from "@/lib/hooks";
import { CURVA } from "@/components/animacion";
import { BuscadorGlobal } from "@/components/buscador-global";
import { Avisos } from "@/components/formulario";
import { Cargando, ImagenSegura } from "@/components/ui";

type ItemMenu = {
  href: string;
  etiqueta: string;
  icono: React.ComponentType<{ className?: string }>;
  visible: (puede: (p: string) => boolean) => boolean;
};

const MENU_PRINCIPAL: ItemMenu[] = [
  { href: "/inicio", etiqueta: "Inicio", icono: LayoutDashboard, visible: (puede) => puede("dashboard.ver") },
  { href: "/vender", etiqueta: "Vender", icono: ShoppingBag, visible: (puede) => puede("ventas.crear") },
  { href: "/ventas", etiqueta: "Ventas", icono: Receipt, visible: (puede) => puede("ventas.ver") },
  { href: "/cotizaciones", etiqueta: "Cotizaciones", icono: FileText, visible: (puede) => puede("cotizaciones.ver") },
  { href: "/inventario", etiqueta: "Inventario", icono: Boxes, visible: (puede) => puede("inventario.ver") },
  { href: "/productos", etiqueta: "Productos", icono: Package, visible: (puede) => puede("productos.ver") },
  { href: "/caja", etiqueta: "Caja", icono: Wallet, visible: (puede) => puede("turnos.ver") || puede("jornadas.ver") },
  { href: "/clientes", etiqueta: "Clientes", icono: Users, visible: (puede) => puede("clientes.ver") },
  {
    href: "/reportes",
    etiqueta: "Reportes",
    icono: BarChart3,
    visible: (puede) => puede("reportes.financieros") || puede("reportes.operativos"),
  },
];

const MENU_GESTION: ItemMenu[] = [
  { href: "/cuentas-por-pagar", etiqueta: "Cuentas por pagar", icono: FileSpreadsheet, visible: (puede) => puede("cxp.ver") },
  { href: "/proveedores", etiqueta: "Proveedores", icono: Truck, visible: (puede) => puede("proveedores.gestionar") },
  {
    href: "/equipo",
    etiqueta: "Equipo y roles",
    icono: ShieldCheck,
    visible: (puede) => puede("empleados.gestionar") || puede("roles.gestionar"),
  },
  {
    href: "/configuracion",
    etiqueta: "Configuración",
    icono: Settings,
    visible: (puede) =>
      puede("empresa.configurar") ||
      puede("empresa.integraciones") ||
      puede("sucursales.gestionar") ||
      puede("metodos_pago.gestionar") ||
      puede("series.gestionar") ||
      puede("impresoras.configurar") ||
      puede("suscripcion.gestionar"),
  },
];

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
    if (sesion === null) router.replace("/login");
  }, [sesion, router]);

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
  const principales = MENU_PRINCIPAL.filter((m) => m.visible(puede));
  const gestion = MENU_GESTION.filter((m) => m.visible(puede));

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

  const renderEnlace = (m: ItemMenu) => {
    const activo = ruta === m.href || ruta.startsWith(m.href + "/");
    return (
      <li key={m.href}>
        <Link
          href={m.href}
          onClick={() => setMenuAbierto(false)}
          aria-current={activo ? "page" : undefined}
          className={`flex items-center gap-3 rounded-lg px-3 py-2 text-sm transition-colors ${
            activo ? "bg-white/12 font-medium text-white" : "text-white/70 hover:bg-white/6 hover:text-white"
          }`}
        >
          <m.icono className="size-4 shrink-0" aria-hidden />
          <span className="truncate">{m.etiqueta}</span>
        </Link>
      </li>
    );
  };

  const barra = (
    <nav className="flex h-full flex-col bg-barra text-white">
      <div className="flex items-center justify-between gap-2 px-5 py-5">
        <div className="flex min-w-0 items-center gap-2.5">
          {perfil.empresa.logo_url ? (
            <ImagenSegura url={perfil.empresa.logo_url} alt={perfil.empresa.nombre_comercial} className="size-8 rounded-lg border-white/15 bg-white" />
          ) : (
            <div className="grid size-8 shrink-0 place-items-center rounded-lg bg-emerald-500/20 text-emerald-400">
              <Dumbbell className="size-4" aria-hidden />
            </div>
          )}
          <div className="min-w-0">
            <p className="truncate text-sm font-semibold leading-tight">{perfil.empresa.nombre_comercial}</p>
            <p className="text-[11px] text-white/50">PEN · S/</p>
          </div>
        </div>
        <button
          type="button"
          onClick={() => setMenuAbierto(false)}
          className="rounded-md p-1 text-white/60 hover:bg-white/10 hover:text-white lg:hidden"
          aria-label="Cerrar menú"
        >
          <X className="size-5" />
        </button>
      </div>

      <div className="flex-1 overflow-y-auto px-3 pb-4">
        <ul className="space-y-1">{principales.map(renderEnlace)}</ul>
        {gestion.length > 0 && (
          <div className="mt-5 border-t border-white/10 pt-4">
            <p className="mb-2 px-3 text-[11px] font-semibold uppercase tracking-wider text-white/45">Más</p>
            <ul className="space-y-1">{gestion.map(renderEnlace)}</ul>
          </div>
        )}
      </div>

      <div className="border-t border-white/10 p-4 text-sm">
        <Link href="/perfil" onClick={() => setMenuAbierto(false)} className="block rounded-lg p-1.5 -m-1.5 transition-colors hover:bg-white/6">
          <p className="truncate font-medium">{nombre}</p>
          <p className="truncate text-xs text-white/55">{perfil.empleado.rol.nombre}</p>
        </Link>
        <button
          type="button"
          onClick={salir}
          className="mt-3 flex cursor-pointer items-center gap-2 text-xs text-white/70 hover:text-white"
        >
          <LogOut className="size-3.5" aria-hidden /> Cerrar sesión
        </button>
      </div>
    </nav>
  );

  const navInferior = [
    principales.find((m) => m.href === "/inicio"),
    principales.find((m) => m.href === "/vender"),
    principales.find((m) => m.href === "/ventas"),
    principales.find((m) => m.href === "/inventario"),
  ].filter((m): m is ItemMenu => Boolean(m));

  return (
    <div className="min-h-screen lg:grid lg:grid-cols-[240px_minmax(0,1fr)]">
      <aside className="ocultar-impresion hidden lg:sticky lg:top-0 lg:block lg:h-screen">{barra}</aside>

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
              {barra}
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

            <div className="flex items-center gap-1.5">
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

        <main className="mx-auto max-w-7xl px-4 pb-24 pt-6 sm:px-6 sm:pb-8">{children}</main>
      </div>

      <nav
        aria-label="Navegación rápida móvil"
        className="ocultar-impresion fixed inset-x-0 bottom-0 z-30 flex items-center justify-around border-t border-borde bg-superficie/95 px-2 py-1.5 backdrop-blur sm:hidden"
      >
        {navInferior.map((m) => {
          const activo = ruta === m.href || ruta.startsWith(m.href + "/");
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
