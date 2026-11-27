import { Insignia } from "@/components/ui";

export function InsigniaVenta({ estado, pago }: { estado: string; pago?: string }) {
  if (estado === "ANULADA") return <Insignia tono="rojo">Anulada</Insignia>;
  if (pago === "PENDIENTE") return <Insignia tono="ambar">Crédito</Insignia>;
  if (pago === "PARCIAL") return <Insignia tono="ambar">Pago parcial</Insignia>;
  return <Insignia tono="verde">Pagada</Insignia>;
}

export const TIPOS_COMPROBANTE: Record<string, string> = { TICKET: "Ticket", BOLETA: "Boleta", FACTURA: "Factura" };
