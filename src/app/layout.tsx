import type { Metadata } from "next";
import "./globals.css";
export const metadata: Metadata = {
  title: "Seguridad Vorantheus",
  description: "Gestión operativa de empresas de seguridad privada",
};
export default function RootLayout({ children }: Readonly<{ children: React.ReactNode }>) {
  return <html lang="es-MX"><body>{children}</body></html>;
}
