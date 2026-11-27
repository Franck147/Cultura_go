import { Insignia } from "@/components/ui";

export function InsigniaStock({ estado }: { estado?: string }) {
  if (estado === "SIN_STOCK") return <Insignia tono="rojo">Sin stock</Insignia>;
  if (estado === "BAJO") return <Insignia tono="ambar">Stock bajo</Insignia>;
  if (estado === "OK") return <Insignia tono="verde">Con stock</Insignia>;
  return <Insignia>—</Insignia>;
}
