"use client";

import { useEffect, useState } from "react";
import { useParams } from "next/navigation";
import { Download, Loader2, Receipt } from "lucide-react";
import type { components } from "@/lib/api/esquema";
import { urlAsset } from "@/lib/api/cliente";
import { cantidad, fechaHora, soles } from "@/lib/formato";
import { generarTicketPdf } from "@/components/ticket-impresion";

type Venta = components["schemas"]["Venta"];
type Empresa = components["schemas"]["Empresa"];

/**
 * Ticket que el cliente abre desde el enlace de WhatsApp: no necesita cuenta.
 * El enlace va firmado por el servidor, así que no se puede adivinar el de otra compra.
 */
export default function TicketPublico() {
  const { token } = useParams<{ token: string }>();
  const [datos, setDatos] = useState<{ venta: Venta; empresa: Empresa } | null>(null);
  const [error, setError] = useState(false);
  const [generando, setGenerando] = useState(false);

  useEffect(() => {
    let vivo = true;
    fetch(`/api/v1/tickets/${encodeURIComponent(token)}`, { cache: "no-store" })
      .then((r) => (r.ok ? r.json() : Promise.reject(new Error(String(r.status)))))
      .then((d) => vivo && setDatos(d))
      .catch(() => vivo && setError(true));
    return () => {
      vivo = false;
    };
  }, [token]);

  async function descargar() {
    if (!datos) return;
    setGenerando(true);
    try {
      await generarTicketPdf(datos.venta, datos.empresa, 80);
    } finally {
      setGenerando(false);
    }
  }

  if (error) {
    return (
      <main className="grid min-h-dvh place-items-center bg-fondo p-6 text-center">
        <div className="max-w-sm space-y-2">
          <Receipt className="mx-auto size-10 text-tenue" />
          <h1 className="text-lg font-semibold text-tinta">Enlace no válido</h1>
          <p className="text-sm text-tenue">Este enlace del ticket no existe o está incompleto. Pide a la tienda que te lo envíe de nuevo.</p>
        </div>
      </main>
    );
  }
  if (!datos) {
    return (
      <main className="grid min-h-dvh place-items-center bg-fondo">
        <Loader2 className="size-6 animate-spin text-tenue" />
      </main>
    );
  }

  const { venta, empresa } = datos;
  const logo = urlAsset(empresa.logo_url);
  const anulada = venta.estado === "ANULADA";
  return (
    <main className="min-h-dvh bg-fondo px-4 py-8">
      <div className="mx-auto max-w-md space-y-4">
        <article className="rounded-2xl border border-borde bg-superficie p-5 shadow-sm">
          <header className="border-b border-dashed border-borde pb-4 text-center">
            {logo && (
              // eslint-disable-next-line @next/next/no-img-element
              <img src={logo} alt="" className="mx-auto mb-2 h-14 w-auto object-contain" />
            )}
            <h1 className="text-lg font-bold uppercase text-tinta">{empresa.nombre_comercial}</h1>
            {venta.sucursal?.nombre && <p className="text-sm font-medium uppercase text-tinta">{venta.sucursal.nombre}</p>}
            {empresa.ruc && <p className="text-xs text-tenue">RUC: {empresa.ruc}</p>}
            {(venta.sucursal?.direccion || empresa.direccion_fiscal) && (
              <p className="text-xs text-tenue">{venta.sucursal?.direccion || empresa.direccion_fiscal}</p>
            )}
          </header>

          <div className="space-y-1 border-b border-dashed border-borde py-3 text-sm">
            <p className="font-mono text-base font-semibold text-tinta">Nota de venta {venta.numero_completo}</p>
            <p className="text-tenue">{fechaHora(venta.fecha_emision)}</p>
            {venta.cliente?.nombre && <p className="text-tinta">Cliente: {venta.cliente.nombre}</p>}
            {anulada && <p className="font-semibold text-red-600">Venta anulada</p>}
          </div>

          <ul className="divide-y divide-borde border-b border-dashed border-borde text-sm">
            {venta.lineas.map((l) => (
              <li key={l.id} className="flex items-start justify-between gap-3 py-2">
                <div className="min-w-0">
                  <p className="text-tinta">{l.descripcion}</p>
                  <p className="text-xs text-tenue">{cantidad(l.cantidad)} × {soles(l.precio_unitario)}</p>
                </div>
                <p className="shrink-0 tabular-nums text-tinta">{soles(l.total)}</p>
              </li>
            ))}
          </ul>

          <dl className="space-y-1 pt-3 text-sm">
            <div className="flex justify-between text-base font-bold text-tinta"><dt>Total</dt><dd className="tabular-nums">{soles(venta.total)}</dd></div>
            {venta.pagos.map((p) => (
              <div key={p.id} className="flex justify-between text-tenue"><dt>{p.metodo}</dt><dd className="tabular-nums">{soles(p.monto)}</dd></div>
            ))}
            {Number(venta.vuelto) > 0 && <div className="flex justify-between text-tenue"><dt>Vuelto</dt><dd className="tabular-nums">{soles(venta.vuelto)}</dd></div>}
            {Number(venta.saldo_pendiente) > 0 && (
              <div className="flex justify-between font-semibold text-amber-700"><dt>Saldo pendiente</dt><dd className="tabular-nums">{soles(venta.saldo_pendiente)}</dd></div>
            )}
          </dl>
          <p className="pt-4 text-center text-xs text-tenue">¡Gracias por tu compra!</p>
        </article>

        <button
          type="button"
          onClick={() => void descargar()}
          disabled={generando}
          className="flex w-full items-center justify-center gap-2 rounded-xl bg-marca px-4 py-3 text-sm font-semibold text-white hover:bg-marca-oscuro disabled:opacity-60"
        >
          {generando ? <Loader2 className="size-4 animate-spin" /> : <Download className="size-4" />}
          Descargar ticket en PDF
        </button>
      </div>
    </main>
  );
}
