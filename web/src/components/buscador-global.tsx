"use client";

import { useEffect, useState } from "react";
import { useRouter } from "next/navigation";
import { useQuery } from "@tanstack/react-query";
import {
  BarChart3,
  Boxes,
  Building2,
  FileSpreadsheet,
  FileText,
  LayoutDashboard,
  Package,
  Plus,
  Receipt,
  Search,
  Settings,
  ShoppingBag,
  ShieldCheck,
  Truck,
  User,
  Users,
  Wallet,
  X,
} from "lucide-react";
import { AnimatePresence, motion } from "motion/react";
import { api, ok } from "@/lib/api/cliente";
import { useSucursal } from "@/lib/hooks";
import { tienePermiso } from "@/lib/sesion";
import { soles } from "@/lib/formato";
import { CURVA } from "./animacion";

type Destino = {
  id: string;
  titulo: string;
  subtitulo: string;
  href: string;
  icono: React.ComponentType<{ className?: string }>;
  permiso?: string;
};

const DESTINOS: Destino[] = [
  { id: "inicio", titulo: "Inicio", subtitulo: "Dashboard operativo del día", href: "/inicio", icono: LayoutDashboard, permiso: "dashboard.ver" },
  { id: "vender", titulo: "Vender (POS)", subtitulo: "Abrir punto de venta rápido", href: "/vender", icono: ShoppingBag, permiso: "ventas.crear" },
  { id: "ventas", titulo: "Ventas", subtitulo: "Historial, devoluciones y abonos", href: "/ventas", icono: Receipt, permiso: "ventas.ver" },
  { id: "cotizaciones", titulo: "Cotizaciones", subtitulo: "Presupuestos, WhatsApp y conversión a venta", href: "/cotizaciones", icono: FileText, permiso: "cotizaciones.ver" },
  { id: "caja", titulo: "Caja y turnos", subtitulo: "Jornadas, arqueos e ingresos/egresos", href: "/caja", icono: Wallet, permiso: "turnos.ver" },
  { id: "productos", titulo: "Productos y catálogo", subtitulo: "Precios, variantes, marcas y categorías", href: "/productos", icono: Package, permiso: "productos.ver" },
  { id: "inventario", titulo: "Inventario y compras", subtitulo: "Stock, Kardex, ajustes y transferencias", href: "/inventario", icono: Boxes, permiso: "inventario.ver" },
  { id: "clientes", titulo: "Clientes", subtitulo: "Cartera, créditos y consulta DNI", href: "/clientes", icono: Users, permiso: "clientes.ver" },
  { id: "cxp", titulo: "Cuentas por pagar", subtitulo: "Saldos con proveedores y abonos", href: "/cuentas-por-pagar", icono: FileSpreadsheet, permiso: "cxp.ver" },
  { id: "proveedores", titulo: "Proveedores", subtitulo: "Directorio de proveedores", href: "/proveedores", icono: Truck, permiso: "proveedores.gestionar" },
  { id: "reportes", titulo: "Reportes", subtitulo: "11 reportes financieros y operativos con CSV", href: "/reportes", icono: BarChart3, permiso: "reportes.operativos" },
  { id: "equipo", titulo: "Equipo y roles", subtitulo: "Empleados, permisos y PIN", href: "/equipo", icono: ShieldCheck, permiso: "empleados.gestionar" },
  { id: "config", titulo: "Configuración", subtitulo: "Empresa, sucursales, pagos e impresoras", href: "/configuracion", icono: Settings, permiso: "empresa.configurar" },
  { id: "suscripcion", titulo: "Suscripción y límites", subtitulo: "Plan activo y consumo", href: "/configuracion?tab=suscripcion", icono: Building2, permiso: "suscripcion.gestionar" },
  { id: "perfil", titulo: "Mi perfil", subtitulo: "Preferencias, tema oscuro y contraseña", href: "/perfil", icono: User },
];

export function BuscadorGlobal({ abierto, onAbrir, onCerrar }: { abierto: boolean; onAbrir: () => void; onCerrar: () => void }) {
  const router = useRouter();
  const { id: sucursalId, cabecera, sesion } = useSucursal();
  const [texto, setTexto] = useState("");
  const [debounced, setDebounced] = useState("");

  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === "k") {
        e.preventDefault();
        if (abierto) onCerrar();
        else onAbrir();
      } else if (e.key === "Escape" && abierto) {
        onCerrar();
      }
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [abierto, onAbrir, onCerrar]);

  useEffect(() => {
    const t = setTimeout(() => setDebounced(texto.trim()), 220);
    return () => clearTimeout(t);
  }, [texto]);

  const productos = useQuery({
    queryKey: ["global-productos", sucursalId, debounced],
    enabled: abierto && debounced.length >= 2 && tienePermiso(sesion, "productos.ver"),
    queryFn: () => ok(api.GET("/productos", { params: { header: cabecera, query: { q: debounced, limit: 5 } } })),
  });

  const clientes = useQuery({
    queryKey: ["global-clientes", debounced],
    enabled: abierto && debounced.length >= 2 && tienePermiso(sesion, "clientes.ver"),
    queryFn: () => ok(api.GET("/clientes", { params: { query: { q: debounced, limit: 5 } } })),
  });

  const destinosVisibles = DESTINOS.filter((d) => {
    if (d.permiso && !tienePermiso(sesion, d.permiso) && !(d.id === "reportes" && tienePermiso(sesion, "reportes.financieros")) && !(d.id === "equipo" && tienePermiso(sesion, "roles.gestionar")) && !(d.id === "config" && (tienePermiso(sesion, "sucursales.gestionar") || tienePermiso(sesion, "metodos_pago.gestionar") || tienePermiso(sesion, "series.gestionar") || tienePermiso(sesion, "impresoras.configurar")))) {
      return false;
    }
    if (!debounced) return true;
    const q = debounced.toLowerCase();
    return d.titulo.toLowerCase().includes(q) || d.subtitulo.toLowerCase().includes(q);
  });

  function ir(href: string) {
    setTexto("");
    setDebounced("");
    onCerrar();
    router.push(href);
  }

  return (
    <AnimatePresence>
      {abierto && (
        <div className="fixed inset-0 z-50 flex items-start justify-center p-4 pt-[10vh]" role="dialog" aria-modal="true" aria-label="Buscador global">
          <motion.div
            initial={{ opacity: 0 }}
            animate={{ opacity: 1 }}
            exit={{ opacity: 0 }}
            transition={{ duration: 0.16 }}
            className="absolute inset-0 bg-black/50 backdrop-blur-[1px]"
            onClick={onCerrar}
          />
          <motion.div
            initial={{ opacity: 0, y: -12, scale: 0.98 }}
            animate={{ opacity: 1, y: 0, scale: 1 }}
            exit={{ opacity: 0, y: -8, scale: 0.98 }}
            transition={{ duration: 0.18, ease: CURVA }}
            className="relative w-full max-w-xl overflow-hidden rounded-2xl border border-borde bg-superficie shadow-2xl"
          >
            <div className="flex items-center gap-3 border-b border-borde px-4 py-3">
              <Search className="size-4 shrink-0 text-tenue" aria-hidden />
              <input
                autoFocus
                value={texto}
                onChange={(e) => setTexto(e.target.value)}
                placeholder="Buscar módulos, productos o clientes…"
                className="w-full bg-transparent text-sm text-tinta placeholder:text-tenue focus:outline-none"
              />
              {texto && (
                <button type="button" onClick={() => setTexto("")} className="rounded p-1 text-tenue hover:bg-superficie-alt" aria-label="Limpiar">
                  <X className="size-4" />
                </button>
              )}
              <kbd className="hidden rounded border border-borde bg-superficie-alt px-1.5 py-0.5 text-[10px] font-medium text-tenue sm:inline">ESC</kbd>
            </div>

            <div className="max-h-[60vh] overflow-y-auto p-2">
              {destinosVisibles.length > 0 && (
                <div className="mb-2">
                  <p className="px-3 py-1.5 text-[11px] font-semibold uppercase tracking-wide text-tenue">Módulos y acciones</p>
                  <ul>
                    {destinosVisibles.slice(0, debounced ? 5 : 8).map((d) => (
                      <li key={d.id}>
                        <button
                          type="button"
                          onClick={() => ir(d.href)}
                          className="flex w-full items-center gap-3 rounded-lg px-3 py-2 text-left text-sm transition-colors hover:bg-superficie-alt"
                        >
                          <d.icono className="size-4 shrink-0 text-marca" aria-hidden />
                          <span className="min-w-0 flex-1">
                            <span className="block font-medium text-tinta">{d.titulo}</span>
                            <span className="block truncate text-xs text-tenue">{d.subtitulo}</span>
                          </span>
                        </button>
                      </li>
                    ))}
                  </ul>
                </div>
              )}

              {debounced.length >= 2 && productos.data && productos.data.data.length > 0 && (
                <div className="mb-2">
                  <p className="px-3 py-1.5 text-[11px] font-semibold uppercase tracking-wide text-tenue">Productos</p>
                  <ul>
                    {productos.data.data.map((p) => {
                      const principal = p.variantes.find((v) => v.es_principal) ?? p.variantes[0];
                      return (
                        <li key={p.id}>
                          <button
                            type="button"
                            onClick={() => ir(`/productos?q=${encodeURIComponent(p.nombre)}`)}
                            className="flex w-full items-center justify-between gap-3 rounded-lg px-3 py-2 text-left text-sm transition-colors hover:bg-superficie-alt"
                          >
                            <span className="flex min-w-0 items-center gap-3">
                              <Package className="size-4 shrink-0 text-tenue" aria-hidden />
                              <span className="truncate font-medium text-tinta">{p.nombre}</span>
                            </span>
                            {principal && <span className="shrink-0 text-xs tabular-nums text-tenue">{soles(principal.precio_sucursal ?? principal.precio_venta)}</span>}
                          </button>
                        </li>
                      );
                    })}
                  </ul>
                </div>
              )}

              {debounced.length >= 2 && clientes.data && clientes.data.data.length > 0 && (
                <div className="mb-2">
                  <p className="px-3 py-1.5 text-[11px] font-semibold uppercase tracking-wide text-tenue">Clientes</p>
                  <ul>
                    {clientes.data.data.map((c) => (
                      <li key={c.id}>
                        <button
                          type="button"
                          onClick={() => ir(`/clientes?q=${encodeURIComponent(c.numero_documento ?? c.nombre_razon_social)}`)}
                          className="flex w-full items-center justify-between gap-3 rounded-lg px-3 py-2 text-left text-sm transition-colors hover:bg-superficie-alt"
                        >
                          <span className="flex min-w-0 items-center gap-3">
                            <Users className="size-4 shrink-0 text-tenue" aria-hidden />
                            <span className="truncate font-medium text-tinta">{c.nombre_razon_social}</span>
                          </span>
                          {c.numero_documento && <span className="shrink-0 font-mono text-xs text-tenue">{c.numero_documento}</span>}
                        </button>
                      </li>
                    ))}
                  </ul>
                </div>
              )}

              {debounced.length >= 2 && destinosVisibles.length === 0 && (productos.data?.data.length ?? 0) === 0 && (clientes.data?.data.length ?? 0) === 0 && !productos.isPending && !clientes.isPending && (
                <p className="px-3 py-6 text-center text-sm text-tenue">No se encontraron coincidencias para «{debounced}».</p>
              )}

              {!debounced && tienePermiso(sesion, "ventas.crear") && (
                <div className="border-t border-borde pt-2">
                  <button
                    type="button"
                    onClick={() => ir("/vender")}
                    className="flex w-full items-center gap-2 rounded-lg px-3 py-2 text-sm font-medium text-marca hover:bg-marca-suave"
                  >
                    <Plus className="size-4" aria-hidden /> Ir directo a Nueva Venta
                  </button>
                </div>
              )}
            </div>
          </motion.div>
        </div>
      )}
    </AnimatePresence>
  );
}
