"use client";

import { useInfiniteQuery } from "@tanstack/react-query";
import { api } from "./api/cliente";
import { actualizarPreferenciasLocal, obtenerSesion, useSesion } from "./sesion";
import { aplicarTema, useTema } from "./tema";

export function useSucursal() {
  const sesion = useSesion();
  const id = sesion?.sucursalId ?? "";
  return { id, cabecera: { "X-Sucursal-Id": id }, sesion };
}

type Pagina<T> = { data: T[]; next_cursor?: string | null };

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

export function useAlternarTema() {
  const tema = useTema();
  const oscuro = tema === "oscuro";
  function alternar(nuevo?: boolean) {
    const destino = nuevo ?? !oscuro;
    aplicarTema(destino);
    const s = obtenerSesion();
    if (s) {
      actualizarPreferenciasLocal(destino);
      void api.PATCH("/auth/me/preferencias", { body: { modo_oscuro: destino } }).catch(() => {});
    }
  }
  return { oscuro, alternar };
}
