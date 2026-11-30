"use client";

import { useMutation, useQueryClient, type QueryClient } from "@tanstack/react-query";
import { avisar } from "./avisos";

/**
 * Datos que cambian junto con otros: invalidar la clave de la izquierda
 * también refresca las de la derecha. Así una venta actualiza caja, stock y
 * clientes aunque cada pantalla use su propia clave.
 */
const RELACIONADAS: Record<string, string[]> = {
  ventas: ["venta", "ventas-resumen", "ventas-ultimas", "cliente-compras", "clientes", "dashboard", "cajas", "stock"],
  cajas: ["cajas-kpis", "turnos", "resumen-turno", "movimientos", "jornada-actual", "dashboard"],
  caja: ["cajas"], // nombre antiguo usado por algunas pantallas
  turnos: ["cajas", "resumen-turno"],
  movimientos: ["cajas", "resumen-turno"],
  stock: ["productos", "pos-productos", "producto-stock-sucursales", "producto-detalle-stock", "reporte-productos-sucursales", "lotes-por-vencer"],
  productos: ["pos-productos", "global-productos", "productos-kpis", "producto-stock-sucursales", "producto-detalle-stock", "reporte-productos-sucursales", "stock"],
  clientes: ["pos-clientes", "global-clientes", "clientes-kpis", "cliente-compras"],
  proveedores: ["proveedores-act", "proveedores-filtro"],
  compras: ["stock", "cxp"],
  cxp: ["cxp-det", "cajas"],
  "metodos-pago": ["metodos-sucursal", "metodos-globales", "metodos-filtro", "sucursal-metodos"],
  empleados: ["empleados-filtro"],
  sucursales: ["sucursales-lista", "sucursales-admin", "empresa"],
  empresa: ["sucursales-lista"],
};

/** Expande las claves con sus relacionadas (transitivamente). */
export function clavesAfectadas(claves: string[]): Set<string> {
  const todas = new Set<string>();
  const pendientes = [...claves];
  while (pendientes.length) {
    const k = pendientes.pop()!;
    if (todas.has(k)) continue;
    todas.add(k);
    pendientes.push(...(RELACIONADAS[k] ?? []));
  }
  return todas;
}

/**
 * Invalida toda consulta cuya clave raíz sea una de las afectadas o derive de
 * ella con guion (p. ej. "proveedores" también refresca "proveedores-act").
 */
export function invalidarRelacionadas(qc: QueryClient, claves: string[]) {
  const afectadas = clavesAfectadas(claves);
  return qc.invalidateQueries({
    predicate: (q) => {
      const raiz = String(q.queryKey[0] ?? "");
      if (afectadas.has(raiz)) return true;
      for (const k of afectadas) if (raiz.startsWith(`${k}-`)) return true;
      return false;
    },
  });
}

/**
 * Acción de escritura: ejecuta fn, invalida las consultas afectadas (por el
 * primer elemento de su clave y sus relacionadas) y muestra un aviso. El error
 * queda en `error` para mostrarlo dentro del formulario.
 */
export function useAccion<A, R>(
  fn: (args: A) => Promise<R>,
  opciones: { invalidar: string[]; exito?: string | ((r: R) => string); alTerminar?: (r: R) => void },
) {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: fn,
    onSuccess: async (r) => {
      await invalidarRelacionadas(qc, opciones.invalidar);
      const texto = typeof opciones.exito === "function" ? opciones.exito(r) : opciones.exito;
      if (texto) avisar(texto);
      opciones.alTerminar?.(r);
    },
  });
}
