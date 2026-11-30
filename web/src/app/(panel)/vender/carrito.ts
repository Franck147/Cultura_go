/**
 * Cálculos del carrito idénticos a los del backend (domain/ventas/totales.go):
 * cada línea = redondeo a 2 decimales de cantidad × precio, menos su descuento;
 * el total es la suma de líneas menos el descuento global. Se trabaja en
 * céntimos enteros para no arrastrar errores de coma flotante.
 */

export type LineaCalculo = { cantidad: number; precioUnitario: number; descuento?: number };

/** Céntimos de un importe con 2 decimales (redondeo mitad hacia arriba, como el backend). */
export const aCentimos = (n: number) => Math.round(Math.round(n * 1000) / 10);

/** Importe neto de una línea en céntimos. */
export function centimosLinea(l: LineaCalculo) {
  const milesimas = Math.round(l.cantidad * 1000); // la cantidad viaja con 3 decimales
  const precio = aCentimos(l.precioUnitario); // el precio viaja con 2 decimales
  const bruto = Math.round((milesimas * precio) / 1000);
  return bruto - aCentimos(l.descuento ?? 0);
}

/** Total de la venta en céntimos. */
export function totalCentimos(lineas: LineaCalculo[], descuentoGlobal = 0) {
  return lineas.reduce((s, l) => s + centimosLinea(l), 0) - aCentimos(descuentoGlobal);
}

/** Datos de stock de una línea del carrito (en la sucursal activa). */
export type StockLinea = {
  clave: string;
  cantidad: number;
  skuId?: string | null;
  factor?: number; // unidades base del SKU por unidad de la variante
  stockBase?: number | null; // unidades base del SKU disponibles; null = sin control
  stockVariante?: number | null; // unidades de la variante disponibles (combos); null = sin control
};

/**
 * Devuelve el máximo de unidades permitido para la línea si `nuevaCantidad`
 * supera el stock, o null si cabe. Varias variantes que comparten SKU
 * (p. ej. unidad y pack) consumen del mismo saldo.
 */
export function limiteStock(lineas: StockLinea[], clave: string, nuevaCantidad: number): number | null {
  const linea = lineas.find((l) => l.clave === clave);
  if (!linea) return null;
  if (linea.skuId && linea.stockBase != null) {
    const grupo = lineas.filter((l) => l.skuId === linea.skuId);
    const saldo = Math.max(...grupo.map((l) => l.stockBase ?? 0));
    const otras = grupo.filter((l) => l.clave !== clave).reduce((s, l) => s + l.cantidad * (l.factor ?? 1), 0);
    const factor = linea.factor ?? 1;
    if (otras + nuevaCantidad * factor <= saldo + 1e-9) return null;
    return Math.max(0, Math.floor(((saldo - otras) / factor) * 1000 + 1e-6) / 1000);
  }
  if (linea.stockVariante != null && nuevaCantidad > linea.stockVariante + 1e-9) return Math.max(0, linea.stockVariante);
  return null;
}
