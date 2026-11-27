import { MarcoPanel } from "@/components/marco-panel";

// El panel hidrata su sesión vía BFF (cookies httpOnly) en el navegador.
export const instant = false;

export default function PanelLayout({ children }: { children: React.ReactNode }) {
  return <MarcoPanel>{children}</MarcoPanel>;
}
