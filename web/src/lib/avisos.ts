"use client";

// Avisos breves ("Turno abierto", "Venta anulada"...) mostrados en la esquina.
import { useSyncExternalStore } from "react";

export type Aviso = { id: number; texto: string; tono: "exito" | "error" };

let avisos: Aviso[] = [];
let siguiente = 1;
const oyentes = new Set<() => void>();
const emitir = () => oyentes.forEach((o) => o());

export function avisar(texto: string, tono: Aviso["tono"] = "exito") {
  const id = siguiente++;
  avisos = [...avisos, { id, texto, tono }];
  emitir();
  setTimeout(() => descartar(id), 4500);
}

export function descartar(id: number) {
  avisos = avisos.filter((a) => a.id !== id);
  emitir();
}

const vacio: Aviso[] = [];

export function useAvisos() {
  return useSyncExternalStore(
    (o) => (oyentes.add(o), () => oyentes.delete(o)),
    () => avisos,
    () => vacio,
  );
}
