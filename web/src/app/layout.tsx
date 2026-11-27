import type { Metadata } from "next";
import { Geist, Geist_Mono } from "next/font/google";
import "./globals.css";
import { Proveedores } from "./proveedores";

const geistSans = Geist({ variable: "--font-geist-sans", subsets: ["latin"] });
const geistMono = Geist_Mono({ variable: "--font-geist-mono", subsets: ["latin"] });

export const metadata: Metadata = {
  title: { default: "Cultura Fit · Panel", template: "%s · Cultura Fit" },
  description: "Panel administrativo de Cultura Fit: ventas, caja, productos, reportes e inventario.",
};

const scriptTema = `try{var t=localStorage.getItem("culturafit.tema");if(t==="oscuro"||(!t&&matchMedia("(prefers-color-scheme:dark)").matches))document.documentElement.classList.add("dark")}catch(e){}`;

export default function RootLayout({ children }: LayoutProps<"/">) {
  return (
    <html lang="es" suppressHydrationWarning className={`${geistSans.variable} ${geistMono.variable} h-full antialiased`}>
      <head>
        <script dangerouslySetInnerHTML={{ __html: scriptTema }} />
      </head>
      <body className="min-h-full bg-fondo text-tinta transition-colors duration-200">
        <Proveedores>{children}</Proveedores>
      </body>
    </html>
  );
}
