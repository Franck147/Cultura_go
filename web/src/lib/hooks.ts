"use client";

import { useInfiniteQuery } from "@tanstack/react-query";
import { useSesion } from "./sesion";

/** Sucursal activa y la cabecera que exige el contrato en las operaciones por sucursal. */
export function useSucursal() {
  const sesion = useSesion();
  const id = sesion?.sucursalId ?? "";
  return { id, cabecera: { "X-Sucursal-Id": id }, sesion };
}

type Pagina<T> = { data: T[]; next_cursor?: string | null };

/** Listado paginado por cursor (next_cursor) con "Cargar más". */
export function usePaginado<T>(clave: unknown[], cargar: (cursor?: string) => Promise<Pagina<T>>, habilitado = true) {
  const q = useInfiniteQuery({
    queryKey: clave,
    queryFn: ({ pageParam }) => cargar(pageParam),
    initialPageParam: undefined as string | undefined,
    getNextPageParam: (p) => p.next_cursor ?? undefined,
    enabled: habilitado,
  });
  return { ...q, filas: q.data?.pages.flatMap((p) => p.data) ?? [] };
}
