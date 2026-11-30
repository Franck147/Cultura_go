"use client";

import { useEffect, useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { Search } from "lucide-react";
import { api, ok } from "@/lib/api/cliente";
import type { components } from "@/lib/api/esquema";
import { useSucursal } from "@/lib/hooks";
import { cantidad } from "@/lib/formato";
import { estiloCampo } from "./ui";

export type StockVariante = components["schemas"]["StockVariante"];

/**
 * Busca variantes con su stock en la sucursal activa (GET /inventario/stock).
 * `soloConSku` oculta combos y servicios (los ajustes y transferencias son por SKU).
 */
export function BuscadorProducto({ onElegir, soloConSku = false, sucursalId, placeholder = "Buscar producto o SKU…" }: {
  onElegir: (v: StockVariante) => void; soloConSku?: boolean; sucursalId?: string; placeholder?: string;
}) {
  const { id } = useSucursal();
  const sucursalEfectiva = sucursalId || id;
  const cabeceraEfectiva = { "X-Sucursal-Id": sucursalEfectiva };
  const [texto, setTexto] = useState("");
  const [q, setQ] = useState("");
  const [abierto, setAbierto] = useState(false);

  useEffect(() => {
    const t = setTimeout(() => setQ(texto.trim()), 250);
    return () => clearTimeout(t);
  }, [texto]);

  const resultados = useQuery({
    queryKey: ["stock", sucursalEfectiva, "buscador", q],
    enabled: q.length >= 2 && !!sucursalEfectiva,
    gcTime: 0, // el stock cambia con cada operación: sin caché entre búsquedas
    queryFn: () => ok(api.GET("/inventario/stock", { params: { header: cabeceraEfectiva, query: { q, limit: 8 } } })),
  });
  const filas = (resultados.data?.data ?? []).filter((v) => !soloConSku || v.sku_id);

  return (
    <div className="relative">
      <Search className="pointer-events-none absolute left-3 top-2.5 size-4 text-tenue" aria-hidden />
      <input value={texto} placeholder={placeholder} aria-label="Buscar producto"
        onChange={(e) => { setTexto(e.target.value); setAbierto(true); }} onFocus={() => setAbierto(true)}
        onBlur={() => setTimeout(() => setAbierto(false), 150)}
        className={`${estiloCampo} w-full pl-9`} />
      {abierto && q.length >= 2 && (
        <ul className="absolute z-20 mt-1 max-h-64 w-full overflow-y-auto rounded-lg border border-borde bg-superficie shadow-lg" role="listbox">
          {resultados.isPending ? <li className="px-3 py-2 text-sm text-tenue">Buscando…</li> : filas.length === 0 ? (
            <li className="px-3 py-2 text-sm text-tenue">Sin resultados</li>
          ) : filas.map((v) => (
            <li key={v.variante_id} role="option" aria-selected={false}>
              <button type="button" className="flex w-full items-center justify-between gap-3 px-3 py-2 text-left text-sm hover:bg-fondo"
                onMouseDown={(e) => e.preventDefault()}
                onClick={() => { onElegir(v); setTexto(""); setQ(""); setAbierto(false); }}>
                <span className="min-w-0">
                  <span className="block truncate font-medium">{v.producto}{v.variante ? ` · ${v.variante}` : ""}</span>
                  <span className="block font-mono text-xs text-tenue">{v.sku ?? "sin SKU"}</span>
                </span>
                <span className="shrink-0 text-xs text-tenue">{cantidad(v.disponible)} und.</span>
              </button>
            </li>
          ))}
        </ul>
      )}
    </div>
  );
}
