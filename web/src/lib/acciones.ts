"use client";

import { useMutation, useQueryClient } from "@tanstack/react-query";
import { avisar } from "./avisos";

/**
 * Acción de escritura: ejecuta fn, invalida las consultas afectadas (por el
 * primer elemento de su clave) y muestra un aviso. El error queda en `error`
 * para mostrarlo dentro del formulario.
 */
export function useAccion<A, R>(
  fn: (args: A) => Promise<R>,
  opciones: { invalidar: string[]; exito?: string | ((r: R) => string); alTerminar?: (r: R) => void },
) {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: fn,
    onSuccess: async (r) => {
      await Promise.all(opciones.invalidar.map((k) => qc.invalidateQueries({ queryKey: [k] })));
      const texto = typeof opciones.exito === "function" ? opciones.exito(r) : opciones.exito;
      if (texto) avisar(texto);
      opciones.alTerminar?.(r);
    },
  });
}
