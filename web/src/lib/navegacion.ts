import {
  BarChart3,
  Boxes,
  CakeSlice,
  CupSoda,
  LayoutDashboard,
  Package,
  PackageOpen,
  Receipt,
  Settings,
  ShieldCheck,
  ShoppingCart,
  Truck,
  Users,
  Wallet,
  Wheat,
  WalletCards,
} from "lucide-react";

/**
 * Definición única del menú lateral: secciones siempre visibles, como el panel
 * anterior. El POS Flutter replica la misma estructura (mismas secciones, ids
 * y permisos) en `pos/lib/ui/inicio.dart`.
 */

export type Puede = (permiso: string) => boolean;

/** Catálogo (productos, combos, batidos, postres, insumos): quien vende o gestiona productos. El almacenero solo ve Inventario. */
const veCatalogo: (puede: Puede) => boolean = (puede) =>
  puede("productos.ver") && (puede("ventas.crear") || puede("productos.crear") || puede("productos.editar"));

export type ItemMenu = {
  href: string;
  etiqueta: string;
  icono: React.ComponentType<{ className?: string }>;
  visible: (puede: Puede) => boolean;
};

export type SeccionMenu = {
  id: string;
  etiqueta: string;
  items: ItemMenu[];
};

export const MENU_SECCIONES: SeccionMenu[] = [
  {
    id: "general",
    etiqueta: "General",
    items: [{ href: "/inicio", etiqueta: "Dashboard", icono: LayoutDashboard, visible: (puede) => puede("dashboard.ver") }],
  },
  {
    id: "comercial",
    etiqueta: "Comercial & clientes",
    items: [
      { href: "/clientes", etiqueta: "Clientes", icono: Users, visible: (puede) => puede("clientes.ver") },
    ],
  },
  {
    id: "caja",
    etiqueta: "Caja & facturación",
    items: [
      { href: "/caja", etiqueta: "Control de caja", icono: Wallet, visible: (puede) => puede("jornadas.cerrar") }, // el cajero abre y cierra desde Inicio
      { href: "/vender", etiqueta: "Punto de venta", icono: ShoppingCart, visible: (puede) => puede("ventas.crear") },
      { href: "/ventas", etiqueta: "Historial de ventas", icono: Receipt, visible: (puede) => puede("ventas.ver") },
      { href: "/gastos", etiqueta: "Gastos y salidas", icono: WalletCards, visible: (puede) => puede("turnos.ver") },
    ],
  },
  {
    id: "productos",
    etiqueta: "Productos & preparados",
    items: [
      { href: "/productos", etiqueta: "Productos", icono: Package, visible: veCatalogo },
      { href: "/combos", etiqueta: "Combos", icono: PackageOpen, visible: veCatalogo },
      { href: "/batidos", etiqueta: "Batidos", icono: CupSoda, visible: veCatalogo },
      { href: "/postres", etiqueta: "Postres", icono: CakeSlice, visible: veCatalogo },
      { href: "/insumos", etiqueta: "Insumos", icono: Wheat, visible: (puede) => veCatalogo(puede) && puede("inventario.ver") },
      { href: "/inventario", etiqueta: "Inventario", icono: Boxes, visible: (puede) => puede("inventario.ver") },
    ],
  },
  {
    id: "administracion",
    etiqueta: "Administración",
    items: [
      { href: "/proveedores", etiqueta: "Proveedores", icono: Truck, visible: (puede) => puede("proveedores.gestionar") },
      {
        href: "/reportes",
        etiqueta: "Reportes financieros",
        icono: BarChart3,
        visible: (puede) => puede("reportes.financieros") || puede("reportes.operativos"),
      },
      {
        href: "/equipo",
        etiqueta: "Usuarios y roles",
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

export const TODOS_LOS_ITEMS: ItemMenu[] = MENU_SECCIONES.flatMap((s) => s.items);

export function esRutaActiva(ruta: string, href: string) {
  return ruta === href || ruta.startsWith(href + "/");
}

/** Pantallas fuera del menú con su propio permiso (tienen prioridad sobre la sección padre). */
const RUTAS_EXTRA: { href: string; visible: (puede: Puede) => boolean }[] = [
  { href: "/reportes/productos-sucursales", visible: (puede) => puede("inventario.ver") },
  { href: "/perfil", visible: () => true },
];

/**
 * ¿El rol puede abrir esta ruta? Usa el permiso del ítem de menú (o de la
 * pantalla extra) más específico que la contiene; las rutas que no son del
 * menú quedan permitidas y la API sigue validando cada petición.
 */
export function puedeVerRuta(ruta: string, puede: Puede) {
  const candidatos = [...RUTAS_EXTRA, ...TODOS_LOS_ITEMS].filter((i) => esRutaActiva(ruta, i.href));
  if (candidatos.length === 0) return true;
  const masEspecifico = candidatos.reduce((a, b) => (b.href.length > a.href.length ? b : a));
  return masEspecifico.visible(puede);
}
