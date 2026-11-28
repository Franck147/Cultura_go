"use client";

import type { components } from "@/lib/api/esquema";
import { fechaHora, soles } from "@/lib/formato";
import { urlAsset } from "@/lib/api/cliente";

type Venta = components["schemas"]["Venta"];
type Empresa = components["schemas"]["Empresa"];

export function enlaceWhatsAppTicket(venta: Venta, empresaNombre: string, telefono?: string | null) {
  const lineas = [
    `*${empresaNombre}*`,
    `Comprobante: *${venta.numero_completo}*`,
    `Fecha: ${fechaHora(venta.fecha_emision)}`,
    venta.sucursal?.nombre ? `Sucursal: ${venta.sucursal.nombre}` : null,
    venta.cliente?.nombre ? `Cliente: ${venta.cliente.nombre}` : null,
    "",
    "*Detalle:*",
    ...venta.lineas.map((l) => `• ${Number(l.cantidad)}x ${l.descripcion} — ${soles(l.total)}`),
    "",
    `*Total:* ${soles(venta.total)}`,
    Number(venta.saldo_pendiente) > 0 ? `*Saldo pendiente:* ${soles(venta.saldo_pendiente)}` : null,
    Number(venta.vuelto) > 0 ? `Vuelto: ${soles(venta.vuelto)}` : null,
    "",
    "¡Gracias por tu compra!",
  ].filter((x): x is string => x !== null);

  const telCli = (venta.cliente as { telefono?: string | null } | undefined)?.telefono;
  const limpio = (telefono ?? telCli ?? "").replace(/[^\d]/g, "");
  const destino = limpio.length === 9 ? `51${limpio}` : limpio;
  const texto = encodeURIComponent(lineas.join("\n"));
  return destino ? `https://wa.me/${destino}?text=${texto}` : `https://wa.me/?text=${texto}`;
}

export function TicketImpresion({ venta, empresa }: { venta: Venta; empresa?: Empresa | null }) {
  const logo = urlAsset(empresa?.logo_url);
  const cfg = empresa?.configuracion;
  return (
    <div className="solo-impresion ticket-80mm font-mono text-black">
      <div className="border-b border-dashed border-black pb-2 text-center">
        {logo && (
          // eslint-disable-next-line @next/next/no-img-element
          <img src={logo} alt="" className="mx-auto mb-1.5 h-12 w-auto object-contain" />
        )}
        <p className="text-sm font-bold uppercase">{empresa?.nombre_comercial ?? "Cultura Fit"}</p>
        {empresa?.razon_social && <p className="text-[10px]">{empresa.razon_social}</p>}
        {empresa?.ruc && <p className="text-[10px]">RUC: {empresa.ruc}</p>}
        {empresa?.direccion_fiscal && <p className="text-[10px]">{empresa.direccion_fiscal}</p>}
        {empresa?.whatsapp && <p className="text-[10px]">WhatsApp: {empresa.whatsapp}</p>}
      </div>

      <div className="border-b border-dashed border-black py-2 text-[11px]">
        <p className="text-center font-bold">TICKET DE VENTA · {venta.numero_completo}</p>
        <p>Fecha: {fechaHora(venta.fecha_emision)}</p>
        <p>Sucursal: {venta.sucursal.nombre}</p>
        <p>Cajero: {venta.usuario.nombre}</p>
        <p>Cliente: {venta.cliente?.nombre ?? "Público general"}</p>
        {venta.cliente?.numero_documento && <p>Doc.: {venta.cliente.numero_documento}</p>}
      </div>

      <table className="w-full border-b border-dashed border-black py-1.5 text-[11px]">
        <thead>
          <tr className="border-b border-dashed border-black text-left">
            <th className="py-1">Cant. / Producto</th>
            <th className="py-1 text-right">Imp.</th>
          </tr>
        </thead>
        <tbody>
          {venta.lineas.map((l) => (
            <tr key={l.id}>
              <td className="py-1 pr-2">
                {Number(l.cantidad)} × {l.descripcion}
                <span className="block text-[10px] opacity-80">P.U. {soles(l.precio_unitario)}</span>
              </td>
              <td className="py-1 text-right align-top tabular-nums">{soles(l.total)}</td>
            </tr>
          ))}
        </tbody>
      </table>

      <div className="space-y-0.5 border-b border-dashed border-black py-2 text-[11px] tabular-nums">
        <div className="flex justify-between"><span>Subtotal</span><span>{soles(venta.subtotal)}</span></div>
        {Number(venta.descuento_items) > 0 && (
          <div className="flex justify-between"><span>Desc. ítems</span><span>-{soles(venta.descuento_items)}</span></div>
        )}
        {Number(venta.descuento_global) > 0 && (
          <div className="flex justify-between"><span>Desc. global</span><span>-{soles(venta.descuento_global)}</span></div>
        )}
        <div className="flex justify-between pt-1 text-xs font-bold"><span>TOTAL</span><span>{soles(venta.total)}</span></div>
      </div>

      <div className="space-y-0.5 border-b border-dashed border-black py-2 text-[11px] tabular-nums">
        {venta.pagos.map((p) => (
          <div key={p.id} className="flex justify-between">
            <span>{p.metodo}{p.referencia ? ` (${p.referencia})` : ""}</span>
            <span>{soles(p.monto)}</span>
          </div>
        ))}
        {Number(venta.vuelto) > 0 && (
          <div className="flex justify-between font-bold"><span>Vuelto</span><span>{soles(venta.vuelto)}</span></div>
        )}
        {Number(venta.saldo_pendiente) > 0 && (
          <div className="flex justify-between font-bold"><span>Saldo pendiente</span><span>{soles(venta.saldo_pendiente)}</span></div>
        )}
      </div>

      <div className="pt-2 text-center text-[10px]">
        <p>{cfg?.ticket_nota_pie || "¡Gracias por su compra!"}</p>
        {cfg?.ticket_mostrar_terminos && cfg.ticket_terminos && (
          <p className="mt-1 whitespace-pre-line opacity-80">{cfg.ticket_terminos}</p>
        )}
      </div>
    </div>
  );
}
