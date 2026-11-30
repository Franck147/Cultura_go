"use client";

import { useEffect, useState } from "react";
import { Download, MessageCircle, Printer, Ruler } from "lucide-react";
import QRCode from "qrcode";
import { jsPDF } from "jspdf";
import type { components } from "@/lib/api/esquema";
import { cantidad, fechaHora, soles } from "@/lib/formato";
import { urlAsset } from "@/lib/api/cliente";
import { Boton } from "@/components/ui";

type Venta = components["schemas"]["Venta"];
type Empresa = components["schemas"]["Empresa"];

export type AnchoTicket = 58 | 80;
const STORAGE_ANCHO = "cf_ticket_ancho";

export function useAnchoTicket(): [AnchoTicket, () => void] {
  const [ancho, setAncho] = useState<AnchoTicket>(80);

  useEffect(() => {
    try {
      if (window.localStorage.getItem(STORAGE_ANCHO) === "58") {
        // eslint-disable-next-line react-hooks/set-state-in-effect
        setAncho(58);
      }
    } catch {
      // Ignorar si localStorage no está disponible
    }
  }, []);

  function alternar() {
    setAncho((prev) => {
      const sig: AnchoTicket = prev === 80 ? 58 : 80;
      try {
        window.localStorage.setItem(STORAGE_ANCHO, String(sig));
      } catch {
        // Ignorar si localStorage no está disponible
      }
      return sig;
    });
  }

  return [ancho, alternar];
}

export function urlConsultaTicket(ventaId: string) {
  if (typeof window === "undefined") return `/ventas?venta=${ventaId}`;
  return `${window.location.origin}/ventas?venta=${ventaId}`;
}

function normalizarTelefonoPeru(telefono?: string | null): string | null {
  const digitos = (telefono ?? "").replace(/[^\d]/g, "");
  if (digitos.length === 9 && digitos.startsWith("9")) return `51${digitos}`;
  if (digitos.length === 11 && digitos.startsWith("519")) return digitos;
  return null;
}

export function enlaceWhatsAppTicket(venta: Venta, empresaNombre: string, telefono?: string | null) {
  const pagosTxt =
    venta.pagos.length > 0
      ? venta.pagos.map((p) => `${p.metodo}${p.referencia ? ` (${p.referencia})` : ""}`).join(", ")
      : "Crédito";
  const descuentoTotal = Number(venta.descuento_items ?? 0) + Number(venta.descuento_global ?? 0);

  const lineas = [
    venta.cliente?.nombre
      ? `Hola ${venta.cliente.nombre}, gracias por tu compra en ${empresaNombre}.`
      : `Gracias por tu compra en ${empresaNombre}.`,
    "",
    `*Nota de venta N° ${venta.numero_completo}*`,
    `Fecha: ${fechaHora(venta.fecha_emision)}`,
    venta.sucursal?.nombre ? `Tienda: ${venta.sucursal.nombre}` : null,
    "",
    ...venta.lineas.map((l) => `- ${cantidad(l.cantidad)} x ${l.descripcion}: ${soles(l.total)}`),
    "",
    descuentoTotal > 0 ? `Descuento: - ${soles(descuentoTotal)}` : null,
    `*Total: ${soles(venta.total)}*`,
    `Forma de pago: ${pagosTxt}`,
    Number(venta.vuelto) > 0 ? `Vuelto: ${soles(venta.vuelto)}` : null,
    Number(venta.saldo_pendiente) > 0 ? `*Saldo pendiente: ${soles(venta.saldo_pendiente)}*` : null,
  ].filter((x): x is string => x !== null);

  const destino = normalizarTelefonoPeru(telefono ?? venta.cliente?.telefono ?? null);
  const texto = encodeURIComponent(lineas.join("\n"));
  return destino ? `https://wa.me/${destino}?text=${texto}` : `https://wa.me/?text=${texto}`;
}

export function tieneTelefonoWhatsApp(venta: Venta, telefono?: string | null) {
  return normalizarTelefonoPeru(telefono ?? venta.cliente?.telefono ?? null) !== null;
}

export async function generarTicketPdf(venta: Venta, empresa?: Empresa | null, anchoMm: AnchoTicket = 80) {
  const anchoUtil = anchoMm - 8;
  const margenX = 4;
  const es58 = anchoMm === 58;
  const fsNormal = es58 ? 7.5 : 8.5;
  const fsChica = es58 ? 6.5 : 7.5;
  const paso = es58 ? 3.5 : 4;

  const direccion = venta.sucursal?.direccion?.trim() || empresa?.direccion_fiscal?.trim() || "";
  const telefono = venta.sucursal?.telefono?.trim() || empresa?.whatsapp?.trim() || "";
  const localidad = venta.sucursal?.localidad?.trim() ?? "";
  const correo = venta.sucursal?.email?.trim() ?? "";
  const cfg = empresa?.configuracion;
  const qrDataUrl = await QRCode.toDataURL(urlConsultaTicket(venta.id), { margin: 1, width: 200 });
  const totalUnidades = venta.lineas.reduce((s, l) => s + Number(l.cantidad), 0);

  const renderizarTicket = (doc: jsPDF): number => {
    let y = 7;
    const centro = anchoMm / 2;

    const escribirCentro = (txt: string, size: number, bold = false) => {
      doc.setFont("courier", bold ? "bold" : "normal");
      doc.setFontSize(size);
      const lineas = doc.splitTextToSize(txt, anchoUtil) as string[];
      for (const l of lineas) {
        doc.text(l, centro, y, { align: "center" });
        y += paso;
      }
    };

    const escribirPar = (izq: string, der: string, size = fsNormal, bold = false) => {
      doc.setFont("courier", bold ? "bold" : "normal");
      doc.setFontSize(size);
      doc.text(izq, margenX, y);
      doc.text(der, anchoMm - margenX, y, { align: "right" });
      y += paso;
    };

    const divisor = () => {
      doc.setLineDashPattern([1, 1], 0);
      doc.line(margenX, y - 1.5, anchoMm - margenX, y - 1.5);
      doc.setLineDashPattern([], 0);
      y += 2;
    };

    escribirCentro((empresa?.nombre_comercial ?? "CULTURA FIT").toUpperCase(), es58 ? 10 : 12, true);
    if (venta.sucursal?.nombre) escribirCentro(venta.sucursal.nombre.toUpperCase(), fsNormal, true);
    if (empresa?.ruc) escribirCentro(`RUC: ${empresa.ruc}`, fsChica);
    if (direccion) escribirCentro(direccion, fsChica);
    if (localidad) escribirCentro(localidad, fsChica);
    if (telefono) escribirCentro(`Tel: ${telefono}`, fsChica);
    if (correo) escribirCentro(correo, fsChica);
    y += 1;
    escribirCentro("NOTA DE VENTA", es58 ? 8.5 : 9.5, true);
    divisor();

    doc.setFont("courier", "normal");
    doc.setFontSize(fsNormal);
    for (const meta of [
      `N°: ${venta.numero_completo}`,
      `FECHA: ${fechaHora(venta.fecha_emision)}`,
      `SUCURSAL: ${venta.sucursal.nombre.toUpperCase()}`,
      `CAJERO: ${venta.usuario.nombre.toUpperCase()}`,
      `CLIENTE: ${(venta.cliente?.nombre ?? "VENTA DIRECTA").toUpperCase()}`,
      venta.cliente?.numero_documento ? `DNI/DOC: ${venta.cliente.numero_documento}` : null,
    ].filter((x): x is string => x !== null)) {
      const ls = doc.splitTextToSize(meta, anchoUtil) as string[];
      for (const l of ls) {
        doc.text(l, margenX, y);
        y += paso;
      }
    }

    divisor();
    escribirPar("DESCRIPCION", "TOTAL", fsChica, true);

    for (const l of venta.lineas) {
      const descLines = doc.splitTextToSize(l.descripcion, anchoUtil * 0.65) as string[];
      doc.setFont("courier", "normal");
      doc.setFontSize(fsNormal);
      doc.text(descLines[0] ?? "", margenX, y);
      doc.text(soles(l.total), anchoMm - margenX, y, { align: "right" });
      y += paso;
      for (let i = 1; i < descLines.length; i++) {
        doc.text(descLines[i], margenX, y);
        y += paso;
      }
      doc.setFontSize(fsChica);
      doc.text(`${cantidad(l.cantidad)} x ${soles(l.precio_unitario)}`, margenX, y);
      y += paso;
    }

    divisor();
    escribirPar("ARTICULOS:", String(totalUnidades), fsNormal, true);
    if (Number(venta.descuento_items) > 0 || Number(venta.descuento_global) > 0) {
      escribirPar("SUBTOTAL:", soles(venta.subtotal), fsNormal);
      const descTotal = Number(venta.descuento_items) + Number(venta.descuento_global);
      escribirPar("DESCUENTO:", `- ${soles(descTotal)}`, fsNormal);
    }
    escribirPar("TOTAL:", soles(venta.total), es58 ? 10.5 : 12, true);

    for (const p of venta.pagos) {
      escribirPar(`${p.metodo.toUpperCase()}:`, soles(p.monto), fsNormal);
      if (p.tipo === "EFECTIVO" && p.monto_recibido && Number(p.monto_recibido) > 0) {
        escribirPar("PAGO CON:", soles(p.monto_recibido), fsChica);
      }
    }
    if (Number(venta.vuelto) > 0) {
      escribirPar("VUELTO:", soles(venta.vuelto), fsNormal, true);
    }
    if (Number(venta.saldo_pendiente) > 0) {
      escribirPar("SALDO PENDIENTE:", soles(venta.saldo_pendiente), fsNormal, true);
    }

    divisor();
    escribirCentro(cfg?.ticket_nota_pie || "¡Gracias por tu compra en Cultura Fit!", fsChica, true);
    if (cfg?.ticket_mostrar_terminos && cfg.ticket_terminos) {
      escribirCentro(cfg.ticket_terminos, fsChica);
    }

    const qrSize = es58 ? 20 : 24;
    doc.addImage(qrDataUrl, "PNG", centro - qrSize / 2, y + 1, qrSize, qrSize);
    y += qrSize + 5;
    escribirCentro(`N° ${venta.numero_completo}`, fsChica);
    return y + 6;
  };

  // Pase 1: medir altura exacta renderizada (especialmente crítico para rollo 58mm con varias líneas largas)
  const docMedida = new jsPDF({ unit: "mm", format: [anchoMm, 420], orientation: "portrait" });
  const altoReal = Math.max(85, Math.ceil(renderizarTicket(docMedida)));

  // Pase 2: generar el PDF con el largo exacto
  const doc = new jsPDF({ unit: "mm", format: [anchoMm, altoReal], orientation: "portrait" });
  renderizarTicket(doc);
  doc.save(`Ticket_${venta.numero_completo}_${anchoMm}mm.pdf`);
}

export function AccionesTicket({
  venta,
  empresa,
  anchoMm,
  onAlternarAncho,
  telefonoExtra,
  mostrarImprimir = true,
}: {
  venta: Venta;
  empresa?: Empresa | null;
  anchoMm: AnchoTicket;
  onAlternarAncho: () => void;
  telefonoExtra?: string | null;
  mostrarImprimir?: boolean;
}) {
  const [generandoPdf, setGenerandoPdf] = useState(false);
  const tieneNumero = tieneTelefonoWhatsApp(venta, telefonoExtra);
  const nombreEmpresa = empresa?.nombre_comercial ?? "Cultura Fit";

  async function descargarPdf() {
    setGenerandoPdf(true);
    try {
      await generarTicketPdf(venta, empresa, anchoMm);
    } finally {
      setGenerandoPdf(false);
    }
  }

  return (
    <div className="flex flex-wrap items-center justify-center gap-2">
      {mostrarImprimir && (
        <Boton type="button" variante="secundario" onClick={() => window.print()}>
          <Printer className="size-4" /> Imprimir ticket
        </Boton>
      )}
      <Boton type="button" variante="secundario" disabled={generandoPdf} onClick={() => void descargarPdf()}>
        <Download className="size-4" /> {generandoPdf ? "Generando PDF…" : "Guardar PDF"}
      </Boton>
      <Boton type="button" variante="secundario" onClick={onAlternarAncho} title="Cambiar ancho del papel térmico">
        <Ruler className="size-4" /> Papel {anchoMm} mm
      </Boton>
      <a
        href={enlaceWhatsAppTicket(venta, nombreEmpresa, telefonoExtra)}
        target="_blank"
        rel="noreferrer"
        title={
          tieneNumero
            ? "Abre el chat del cliente con el resumen de la compra"
            : "El cliente no tiene celular registrado: elige el contacto en WhatsApp"
        }
        className="inline-flex items-center gap-2 rounded-lg border border-borde bg-superficie px-3.5 py-2 text-sm font-medium text-tinta hover:bg-superficie-alt"
      >
        <MessageCircle className="size-4 text-emerald-600" />
        {tieneNumero ? "Enviar por WhatsApp" : "Compartir por WhatsApp"}
      </a>
    </div>
  );
}

export function TicketImpresion({
  venta,
  empresa,
  anchoMm = 80,
}: {
  venta: Venta;
  empresa?: Empresa | null;
  anchoMm?: AnchoTicket;
}) {
  const logo = urlAsset(empresa?.logo_url);
  const cfg = empresa?.configuracion;
  const [qrSvg, setQrSvg] = useState("");
  const direccionTicket = venta.sucursal?.direccion?.trim() || empresa?.direccion_fiscal || "";
  const telefonoTicket = venta.sucursal?.telefono?.trim() || empresa?.whatsapp || "";
  const localidadTicket = venta.sucursal?.localidad?.trim() ?? "";
  const correoTicket = venta.sucursal?.email?.trim() ?? "";
  const totalArticulos = venta.lineas.reduce((s, l) => s + Number(l.cantidad), 0);

  useEffect(() => {
    let cancelado = false;
    QRCode.toString(urlConsultaTicket(venta.id), { type: "svg", margin: 1, width: 110 })
      .then((svg) => {
        if (!cancelado) setQrSvg(svg);
      })
      .catch(() => {
        if (!cancelado) setQrSvg("");
      });
    return () => {
      cancelado = true;
    };
  }, [venta.id]);

  return (
    <div className={`solo-impresion ${anchoMm === 58 ? "ticket-58mm" : "ticket-80mm"} font-mono text-black`}>
      <style>{`@media print { @page { size: ${anchoMm}mm auto; margin: 0; } }`}</style>

      <div className="border-b border-dashed border-black pb-2 text-center">
        {logo && (
          // eslint-disable-next-line @next/next/no-img-element
          <img src={logo} alt="" className="mx-auto mb-1.5 h-12 w-auto object-contain" />
        )}
        <p className="text-sm font-bold uppercase">{empresa?.nombre_comercial ?? "Cultura Fit"}</p>
        {venta.sucursal?.nombre && <p className="text-[11px] font-bold uppercase">{venta.sucursal.nombre}</p>}
        {empresa?.ruc && <p className="text-[10px]">RUC: {empresa.ruc}</p>}
        {direccionTicket && <p className="text-[10px]">{direccionTicket}</p>}
        {localidadTicket && <p className="text-[10px]">{localidadTicket}</p>}
        {telefonoTicket && <p className="text-[10px]">Tel: {telefonoTicket}</p>}
        {correoTicket && <p className="text-[10px]">{correoTicket}</p>}
        <p className="mt-1 text-xs font-bold tracking-wider">NOTA DE VENTA</p>
      </div>

      <div className="border-b border-dashed border-black py-2 text-[11px]">
        <p><strong>N°:</strong> {venta.numero_completo}</p>
        <p><strong>FECHA:</strong> {fechaHora(venta.fecha_emision)}</p>
        <p><strong>SUCURSAL:</strong> {venta.sucursal.nombre.toUpperCase()}</p>
        <p><strong>CAJERO:</strong> {venta.usuario.nombre.toUpperCase()}</p>
        <p><strong>CLIENTE:</strong> {(venta.cliente?.nombre ?? "VENTA DIRECTA").toUpperCase()}</p>
        {venta.cliente?.numero_documento && <p><strong>DNI/DOC:</strong> {venta.cliente.numero_documento}</p>}
      </div>

      <table className="w-full border-b border-dashed border-black py-1.5 text-[11px]">
        <thead>
          <tr className="border-b border-dashed border-black text-left">
            <th className="py-1">DESCRIPCIÓN</th>
            <th className="py-1 text-center">CANT</th>
            <th className="py-1 text-right">TOTAL</th>
          </tr>
        </thead>
        <tbody>
          {venta.lineas.map((l) => (
            <tr key={l.id}>
              <td className="py-1 pr-2">
                {l.descripcion}
                <span className="block text-[10px] opacity-80">
                  {cantidad(l.cantidad)} × {soles(l.precio_unitario)}
                </span>
              </td>
              <td className="py-1 text-center align-top tabular-nums">{cantidad(l.cantidad)}</td>
              <td className="py-1 text-right align-top tabular-nums">{soles(l.total)}</td>
            </tr>
          ))}
        </tbody>
      </table>

      <div className="space-y-0.5 border-b border-dashed border-black py-2 text-[11px] tabular-nums">
        <div className="flex justify-between font-bold">
          <span>ARTÍCULOS:</span>
          <span>{totalArticulos}</span>
        </div>
        {(Number(venta.descuento_items) > 0 || Number(venta.descuento_global) > 0) && (
          <div className="flex justify-between"><span>SUBTOTAL:</span><span>{soles(venta.subtotal)}</span></div>
        )}
        {Number(venta.descuento_items) > 0 && (
          <div className="flex justify-between"><span>DESC. ÍTEMS:</span><span>-{soles(venta.descuento_items)}</span></div>
        )}
        {Number(venta.descuento_global) > 0 && (
          <div className="flex justify-between"><span>DESC. GLOBAL:</span><span>-{soles(venta.descuento_global)}</span></div>
        )}
        <div className="flex justify-between pt-1 text-sm font-bold"><span>TOTAL:</span><span>{soles(venta.total)}</span></div>
      </div>

      <div className="space-y-0.5 border-b border-dashed border-black py-2 text-[11px] tabular-nums">
        {venta.pagos.map((p) => (
          <div key={p.id}>
            <div className="flex justify-between">
              <span className="font-bold">{p.metodo.toUpperCase()}{p.referencia ? ` (${p.referencia})` : ""}</span>
              <span>{soles(p.monto)}</span>
            </div>
            {p.tipo === "EFECTIVO" && p.monto_recibido && Number(p.monto_recibido) > 0 && (
              <div className="flex justify-between text-[10px]">
                <span>PAGÓ CON:</span>
                <span>{soles(p.monto_recibido)}</span>
              </div>
            )}
          </div>
        ))}
        {Number(venta.vuelto) > 0 && (
          <div className="flex justify-between font-bold"><span>VUELTO:</span><span>{soles(venta.vuelto)}</span></div>
        )}
        {Number(venta.saldo_pendiente) > 0 && (
          <div className="flex justify-between font-bold"><span>SALDO PENDIENTE:</span><span>{soles(venta.saldo_pendiente)}</span></div>
        )}
      </div>

      <div className="pt-2 text-center text-[10px]">
        <p className="font-bold">{cfg?.ticket_nota_pie || "¡Gracias por tu compra en Cultura Fit!"}</p>
        {cfg?.ticket_mostrar_terminos && cfg.ticket_terminos && (
          <p className="mt-1 whitespace-pre-line opacity-80">{cfg.ticket_terminos}</p>
        )}
        {qrSvg && (
          <div className="mt-2 flex flex-col items-center">
            <div className="size-24" dangerouslySetInnerHTML={{ __html: qrSvg }} />
            <p className="mt-0.5 font-mono text-[10px]">N° {venta.numero_completo}</p>
          </div>
        )}
      </div>
    </div>
  );
}
