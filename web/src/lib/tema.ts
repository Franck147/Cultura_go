"use client";

import { useSyncExternalStore } from "react";

export type Tema = "claro" | "oscuro";

const CLAVE = "culturafit.tema";
const oyentes = new Set<() => void>();
let actual: Tema = "claro";
let cargado = false;

function cargar() {
  if (cargado || typeof window === "undefined") return;
  cargado = true;
  try {
    const guardado = window.localStorage.getItem(CLAVE);
    if (guardado === "oscuro" || guardado === "claro") {
      actual = guardado;
    } else if (window.matchMedia("(prefers-color-scheme: dark)").matches) {
      actual = "oscuro";
    }
  } catch {
    actual = "claro";
  }
}

export function aplicarTema(oscuro: boolean) {
  actual = oscuro ? "oscuro" : "claro";
  cargado = true;
  if (typeof document !== "undefined") {
    document.documentElement.classList.toggle("dark", oscuro);
  }
  try {
    window.localStorage.setItem(CLAVE, actual);
  } catch {
    // sin almacenamiento persistente
  }
  oyentes.forEach((o) => o());
}

export function temaActual(): Tema {
  cargar();
  return actual;
}

function suscribir(o: () => void) {
  oyentes.add(o);
  return () => oyentes.delete(o);
}

export function useTema(): Tema {
  return useSyncExternalStore(suscribir, temaActual, () => "claro");
}
