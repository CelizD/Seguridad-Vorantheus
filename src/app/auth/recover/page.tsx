import Link from "next/link";
import { authConfig } from "../../../lib/config";
import { requestPasswordReset } from "../../actions";
export const dynamic = "force-dynamic";
const messages: Record<string,string> = {
  sent: "Si existe una cuenta con ese correo, recibirás un enlace para elegir una contraseña nueva.",
  email: "Escribe un correo válido.",
  link: "El enlace no es válido o ha caducado. Solicita uno nuevo.",
  rejected: "No se pudo guardar esa contraseña. Solicita un enlace nuevo y usa una distinta.",
};
export default async function RecoverPage({ searchParams }: {searchParams: Promise<{status?: string}>}) {
  const configured = Boolean(authConfig());
  const {status} = await searchParams;
  const message = typeof status === "string" && Object.hasOwn(messages,status) ? messages[status] : null;
  return <main className="center-layout"><section className="card narrow"><h1>Recuperar contraseña</h1>
    {!configured && <div className="notice" role="status">Entorno sin configurar. Contacta al administrador de la plataforma.</div>}
    {message && <div className="notice" role="status">{message}</div>}
    <p className="muted">Te enviaremos un enlace al correo de tu cuenta.</p>
    <form action={requestPasswordReset} className="form">
      <label>Correo electrónico<input type="email" name="email" autoComplete="email" maxLength={254} required disabled={!configured}/></label>
      <button disabled={!configured}>Enviar enlace</button>
    </form>
    <p><Link href="/">Volver al acceso</Link></p>
  </section></main>;
}
