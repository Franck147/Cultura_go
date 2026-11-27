"use client";

import { useEffect, useState } from "react";
import Link from "next/link";
import { usePathname, useRouter } from "next/navigation";
import { useQueryClient } from "@tanstack/react-query";
import { Boxes, Dumbbell, LayoutDashboard, LogOut, Menu, Package, Receipt, Store, Users, Wallet, X } from "lucide-react";
import { api } from "@/lib/api/cliente";
import { cambiarSucursal, cerrarSesionLocal, tienePermiso, useSesion } from "@/lib/sesion";
import { Cargando } from "@/components/ui";
import { Avisos } from "@/components/formulario";

const MENU = [
  { href: "/inicio", etiqueta: "Inicio", icono: LayoutDashboard, permiso: "dashboard.ver" },
  { href: "/ventas", etiqueta: "Ventas", icono: Receipt, permiso: "ventas.ver" },
  { href: "/caja", etiqueta: "Caja", icono: Wallet, permiso: "turnos.ver" },
  { href: "/clientes", etiqueta: "Clientes", icono: Users, permiso: "clientes.ver" },
  { href: "/productos", etiqueta: "Productos", icono: Package, permiso: "productos.ver" },
  { href: "/inventario", etiqueta: "Inventario", icono: Boxes, permiso: "inventario.ver" },
] as const;

export function MarcoPanel({ children }: { children: React.ReactNode }) {
  const sesion = useSesion();
  const router = useRouter();
  const ruta = usePathname();
  const queryClient = useQueryClient();
  const [menuAbierto, setMenuAbierto] = useState(false);

  useEffect(() => {
    if (sesion === null) router.replace("/login");
  }, [sesion, router]);

  if (!sesion) {
    return (
      <div className="grid min-h-screen place-items-center">
        <Cargando />
      </div>
    );
  }

  const { perfil } = sesion;
  const nombre = [perfil.usuario.nombres, perfil.usuario.apellidos].filter(Boolean).join(" ");

  async function salir() {
    try {
      await api.POST("/auth/logout", { body: { refresh_token: sesion?.refreshToken, todas_las_sesiones: false } });
    } finally {
      cerrarSesionLocal();
      queryClient.clear();
      router.replace("/login");
    }
  }

  const barra = (
    <nav className="flex h-full flex-col bg-barra text-white">
      <div className="flex items-center gap-2 px-5 py-5 text-base font-semibold">
        <Dumbbell className="size-5 text-emerald-400" aria-hidden />
        {perfil.empresa.nombre_comercial}
      </div>
      <ul className="flex-1 space-y-1 px-3">
        {MENU.filter((m) => !m.permiso || tienePermiso(sesion, m.permiso)).map((m) => {
          const activo = ruta.startsWith(m.href);
          return (
            <li key={m.href}>
              <Link href={m.href} onClick={() => setMenuAbierto(false)} aria-current={activo ? "page" : undefined}
                className={`flex items-center gap-3 rounded-lg px-3 py-2 text-sm transition-colors ${activo ? "bg-white/10 font-medium text-white" : "text-white/70 hover:bg-white/5 hover:text-white"}`}>
                <m.icono className="size-4" aria-hidden /> {m.etiqueta}
              </Link>
            </li>
          );
        })}
      </ul>
      <div className="border-t border-white/10 p-4 text-sm">
        <p className="truncate font-medium">{nombre}</p>
        <p className="truncate text-xs text-white/50">{perfil.empleado.rol.nombre}</p>
        <button onClick={salir} className="mt-3 flex items-center gap-2 text-xs text-white/70 hover:text-white">
          <LogOut className="size-3.5" aria-hidden /> Cerrar sesión
        </button>
      </div>
    </nav>
  );

  return (
    <div className="min-h-screen lg:grid lg:grid-cols-[240px_1fr]">
      <aside className="hidden lg:sticky lg:top-0 lg:block lg:h-screen">{barra}</aside>
      {menuAbierto && (
        <div className="fixed inset-0 z-40 lg:hidden">
          <div className="absolute inset-0 bg-black/40" onClick={() => setMenuAbierto(false)} />
          <aside className="absolute inset-y-0 left-0 w-64">{barra}</aside>
        </div>
      )}
      <div className="min-w-0">
        <header className="sticky top-0 z-30 flex items-center gap-3 border-b border-borde bg-superficie/90 px-4 py-3 backdrop-blur sm:px-6">
          <button className="rounded-md p-1.5 hover:bg-fondo lg:hidden" onClick={() => setMenuAbierto(!menuAbierto)} aria-label="Menú">
            {menuAbierto ? <X className="size-5" /> : <Menu className="size-5" />}
          </button>
          <div className="ml-auto flex items-center gap-2 text-sm">
            <Store className="size-4 text-tenue" aria-hidden />
            <label htmlFor="sucursal" className="sr-only">Sucursal activa</label>
            <select id="sucursal" value={sesion.sucursalId}
              onChange={(e) => cambiarSucursal(e.target.value)}
              className="rounded-lg border border-borde bg-superficie px-2.5 py-1.5 text-sm focus:border-marca focus:outline-none">
              {perfil.sucursales.map((s) => (
                <option key={s.id} value={s.id}>{s.nombre}</option>
              ))}
            </select>
          </div>
        </header>
        <main className="mx-auto max-w-7xl px-4 py-6 sm:px-6">{children}</main>
      </div>
      <Avisos />
    </div>
  );
}
