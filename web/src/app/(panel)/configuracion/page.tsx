"use client";

import { Suspense, useState } from "react";
import { useSearchParams } from "next/navigation";
import { Building2, Cloud, CreditCard, KeyRound, Printer, Sliders, Store } from "lucide-react";
import { useSucursal } from "@/lib/hooks";
import { tienePermiso } from "@/lib/sesion";
import { PaginaAnimada } from "@/components/animacion";
import { Cargando, Encabezado, Vacio } from "@/components/ui";
import { SeccionEmpresa, SeccionReglas } from "./empresa";
import { SeccionSucursales } from "./sucursales";
import { SeccionPagos } from "./pagos";
import { SeccionOperacion } from "./operacion";
import { SeccionIntegraciones, SeccionSuscripcion } from "./integraciones";

type SeccionId = "empresa" | "reglas" | "sucursales" | "pagos" | "operacion" | "integraciones" | "suscripcion";

function ConfiguracionContenido() {
  const sp = useSearchParams();
  const { sesion } = useSucursal();
  const puede = (p: string) => tienePermiso(sesion, p);

  const todasSecciones: { id: SeccionId; etiqueta: string; icono: React.ComponentType<{ className?: string }>; visible: boolean }[] = [
    { id: "empresa", etiqueta: "Mi empresa", icono: Building2, visible: puede("empresa.configurar") },
    { id: "reglas", etiqueta: "Reglas operativas", icono: Sliders, visible: puede("empresa.configurar") },
    { id: "sucursales", etiqueta: "Sucursales", icono: Store, visible: puede("sucursales.gestionar") },
    { id: "pagos", etiqueta: "Métodos y cuentas", icono: CreditCard, visible: puede("metodos_pago.gestionar") },
    { id: "operacion", etiqueta: "Series e impresoras", icono: Printer, visible: puede("series.gestionar") || puede("impresoras.configurar") },
    { id: "integraciones", etiqueta: "Integraciones", icono: KeyRound, visible: puede("empresa.integraciones") },
    { id: "suscripcion", etiqueta: "Suscripción", icono: Cloud, visible: puede("suscripcion.gestionar") },
  ];
  const secciones = todasSecciones.filter((s) => s.visible);

  const tabUrl = sp.get("tab") as SeccionId | null;
  const [seleccionada, setSeleccionada] = useState<SeccionId | null>(null);
  const activa = (seleccionada && secciones.some((s) => s.id === seleccionada) ? seleccionada : tabUrl && secciones.some((s) => s.id === tabUrl) ? tabUrl : secciones[0]?.id) ?? "empresa";

  if (secciones.length === 0) {
    return (
      <PaginaAnimada>
        <Encabezado titulo="Configuración" />
        <Vacio texto="Tu rol no tiene acceso a las opciones de configuración" />
      </PaginaAnimada>
    );
  }

  return (
    <PaginaAnimada>
      <Encabezado titulo="Configuración" descripcion="Empresa, reglas de negocio, sucursales, métodos de cobro, impresión e integraciones" />

      <div className="grid gap-6 lg:grid-cols-[220px_1fr]">
        <nav aria-label="Secciones de configuración" className="flex gap-1.5 overflow-x-auto pb-2 lg:flex-col lg:pb-0">
          {secciones.map((s) => {
            const esActiva = activa === s.id;
            return (
              <button
                key={s.id}
                type="button"
                onClick={() => setSeleccionada(s.id)}
                className={`flex shrink-0 items-center gap-2.5 rounded-lg px-3 py-2 text-left text-sm font-medium transition-colors ${
                  esActiva
                    ? "bg-marca-suave text-marca"
                    : "text-tenue hover:bg-superficie-alt hover:text-tinta"
                }`}
              >
                <s.icono className="size-4 shrink-0" aria-hidden />
                <span>{s.etiqueta}</span>
              </button>
            );
          })}
        </nav>

        <div className="min-w-0">
          {activa === "empresa" && <SeccionEmpresa />}
          {activa === "reglas" && <SeccionReglas />}
          {activa === "sucursales" && <SeccionSucursales />}
          {activa === "pagos" && <SeccionPagos />}
          {activa === "operacion" && <SeccionOperacion />}
          {activa === "integraciones" && <SeccionIntegraciones />}
          {activa === "suscripcion" && <SeccionSuscripcion />}
        </div>
      </div>
    </PaginaAnimada>
  );
}

export default function PaginaConfiguracion() {
  return (
    <Suspense fallback={<Cargando />}>
      <ConfiguracionContenido />
    </Suspense>
  );
}
