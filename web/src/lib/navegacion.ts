"use client";

import { useSyncExternalStore } from "react";
import {
  BarChart3,
  Boxes,
  FileSpreadsheet,
  FileText,
  LayoutDashboard,
  Package,
  Receipt,
  Settings,
  ShieldCheck,
  ShoppingBag,
  Truck,
  Users,
  Wallet,
} from "lucide-react";

/**
 * Definición única del menú lateral. El POS Flutter replica la misma estructura
 * (mismos grupos, ids y permisos) en `pos/lib/ui/inicio.dart`.
 */

export type Puede = (permiso: string) => boolean;

export type ItemMenu = {
  href: string;
  etiqueta: string;
  icono: React.ComponentType<{ className?: string }>;
  visible: (puede: Puede) => boolean;
};

export type GrupoMenu = {
  id: string;
  etiqueta: string;
  abiertoPorDefecto: boolean;
  items: ItemMenu[];
};

/** Accesos de uso diario: siempre visibles, fuera del acordeón. */
export const MENU_FIJO: ItemMenu[] = [
  { href: "/inicio", etiqueta: "Inicio", icono: LayoutDashboard, visible: (puede) => puede("dashboard.ver") },
  { href: "/vender", etiqueta: "Vender", icono: ShoppingBag, visible: (puede) => puede("ventas.crear") },
  { href: "/caja", etiqueta: "Caja", icono: Wallet, visible: (puede) => puede("turnos.ver") || puede("jornadas.ver") },
];

export const MENU_GRUPOS: GrupoMenu[] = [
  {
    id: "comercial",
    etiqueta: "Comercial",
    abiertoPorDefecto: true,
    items: [
      { href: "/ventas", etiqueta: "Ventas", icono: Receipt, visible: (puede) => puede("ventas.ver") },
      { href: "/cotizaciones", etiqueta: "Cotizaciones", icono: FileText, visible: (puede) => puede("cotizaciones.ver") },
      { href: "/clientes", etiqueta: "Clientes", icono: Users, visible: (puede) => puede("clientes.ver") },
    ],
  },
  {
    id: "catalogo",
    etiqueta: "Catálogo e inventario",
    abiertoPorDefecto: true,
    items: [
      { href: "/productos", etiqueta: "Productos", icono: Package, visible: (puede) => puede("productos.ver") },
      { href: "/inventario", etiqueta: "Inventario", icono: Boxes, visible: (puede) => puede("inventario.ver") },
    ],
  },
  {
    id: "finanzas",
    etiqueta: "Compras y finanzas",
    abiertoPorDefecto: false,
    items: [
      { href: "/proveedores", etiqueta: "Proveedores", icono: Truck, visible: (puede) => puede("proveedores.gestionar") },
      { href: "/cuentas-por-pagar", etiqueta: "Cuentas por pagar", icono: FileSpreadsheet, visible: (puede) => puede("cxp.ver") },
      {
        href: "/reportes",
        etiqueta: "Reportes",
        icono: BarChart3,
        visible: (puede) => puede("reportes.financieros") || puede("reportes.operativos"),
      },
    ],
  },
  {
    id: "ajustes",
    etiqueta: "Ajustes",
    abiertoPorDefecto: false,
    items: [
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
    ],
  },
];

export const TODOS_LOS_ITEMS: ItemMenu[] = [...MENU_FIJO, ...MENU_GRUPOS.flatMap((g) => g.items)];

export function esRutaActiva(ruta: string, href: string) {
  return ruta === href || ruta.startsWith(href + "/");
}

export function grupoDeRuta(ruta: string): string | null {
  return MENU_GRUPOS.find((g) => g.items.some((i) => esRutaActiva(ruta, i.href)))?.id ?? null;
}

// ---------- Estado de grupos abiertos (persistido por navegador) ----------

const CLAVE = "culturafit.menu-grupos";
type Estado = Record<string, boolean>;

const oyentes = new Set<() => void>();
let estado: Estado = {};
let cargado = false;
const VACIO: Estado = {};

function cargar() {
  if (cargado || typeof window === "undefined") return;
  cargado = true;
  try {
    const crudo = window.localStorage.getItem(CLAVE);
    const valor: unknown = crudo ? JSON.parse(crudo) : null;
    if (valor && typeof valor === "object" && !Array.isArray(valor)) {
      estado = Object.fromEntries(
        Object.entries(valor as Record<string, unknown>).filter(([, v]) => typeof v === "boolean"),
      ) as Estado;
    }
  } catch {
    estado = {};
  }
}

function guardar(nuevo: Estado) {
  estado = nuevo;
  try {
    window.localStorage.setItem(CLAVE, JSON.stringify(estado));
  } catch {
    // sin almacenamiento persistente: el estado vive solo en memoria
  }
  oyentes.forEach((o) => o());
}

function obtener(): Estado {
  cargar();
  return estado;
}

function suscribir(o: () => void) {
  oyentes.add(o);
  return () => oyentes.delete(o);
}

export function useGruposAbiertos(): Estado {
  return useSyncExternalStore(suscribir, obtener, () => VACIO);
}

export function grupoAbierto(estadoActual: Estado, grupo: GrupoMenu) {
  return estadoActual[grupo.id] ?? grupo.abiertoPorDefecto;
}

/** Abre o cierra un grupo. Con `unico`, abrir uno cierra los demás (drawer móvil). */
export function fijarGrupo(id: string, abierto: boolean, unico = false) {
  cargar();
  const nuevo: Estado = { ...estado, [id]: abierto };
  if (unico && abierto) {
    for (const g of MENU_GRUPOS) if (g.id !== id) nuevo[g.id] = false;
  }
  guardar(nuevo);
}

/** Asegura que el grupo de la pantalla actual quede desplegado. */
export function abrirGrupo(id: string) {
  cargar();
  if (estado[id] === true) return;
  const grupo = MENU_GRUPOS.find((g) => g.id === id);
  if (estado[id] === undefined && grupo?.abiertoPorDefecto) return;
  guardar({ ...estado, [id]: true });
}
