"use client";

import type { ReactNode } from "react";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { ErrorApi } from "@/lib/api/cliente";

let clienteNavegador: QueryClient | undefined;

function crear() {
  return new QueryClient({
    defaultOptions: {
      queries: {
        staleTime: 30_000,
        refetchOnWindowFocus: false,
        // No reintentar errores de negocio o de permisos; sí caídas de red
        retry: (fallos, error) => !(error instanceof ErrorApi && error.status >= 400 && error.status < 500) && fallos < 2,
      },
    },
  });
}

function obtenerCliente() {
  if (typeof window === "undefined") return crear();
  clienteNavegador ??= crear();
  return clienteNavegador;
}

export function Proveedores({ children }: { children: ReactNode }) {
  return <QueryClientProvider client={obtenerCliente()}>{children}</QueryClientProvider>;
}
