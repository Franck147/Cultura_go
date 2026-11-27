import { MarcoPanel } from "@/components/marco-panel";

// El panel carga sus datos en el navegador después de verificar la sesión
// (tokens en localStorage), así que sus navegaciones no son "instantáneas"
// en el sentido de Cache Components: se excluye de esa validación.
export const instant = false;

export default function PanelLayout({ children }: { children: React.ReactNode }) {
  return <MarcoPanel>{children}</MarcoPanel>;
}
