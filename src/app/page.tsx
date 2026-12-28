import Link from "next/link";
import { redirect } from "next/navigation";
import { authConfig } from "../lib/config";
import { serverSupabase } from "../lib/supabase";
import { login, signUp } from "./actions";
import { SessionSignal } from "./session-signal";
export const dynamic = "force-dynamic";
const messages: Record<string,string> = {
  login: "No se pudo iniciar sesión. Verifica tus credenciales y tu correo.",
  session: "Inicia sesión con una cuenta de correo verificada.",
  signup: "Escribe un correo válido y una contraseña de 12 a 128 caracteres.",
  "check-email": "Si puedes registrar esa dirección, recibirás un correo de confirmación. Revisa tu bandeja de entrada.",
  confirm: "El enlace no es válido o ha caducado.",
  unavailable: "El servicio no está disponible. Intenta más tarde.",
  config: "La conexión con Supabase todavía no está configurada.",
  "password-updated": "Contraseña actualizada. Inicia sesión con la nueva.",
};
export default async function LoginPage({ searchParams }: {searchParams: Promise<{status?: string}>}) {
  const configured = Boolean(authConfig());
  if (configured) {
    const supabase = await serverSupabase();
    const { data } = await supabase.auth.getUser();
    if (data.user?.email_confirmed_at) redirect("/account");
  }
  const {status} = await searchParams;
  const message = typeof status === "string" && Object.hasOwn(messages,status) ? messages[status] : null;
  return <main className="login-shell"><SessionSignal scope={null}/>
    <section className="brand-panel">
      <div className="brand"><span className="brand-mark">V</span><span>VORANTHEUS</span></div>
      <div className="brand-copy"><span className="eyebrow">SEGURIDAD</span>
        <h1>La operación de seguridad, en un solo lugar.</h1>
        <p>Acceso a tus empresas, instalaciones y equipo de trabajo.</p>
      </div>
      <p className="brand-foot">Seguridad Vorantheus</p>
    </section>
    <section className="auth-panel">
      <div className="auth-content">
        <h2>Iniciar sesión</h2>
        <p className="muted">Ingresa con el correo de tu cuenta.</p>
        {!configured && <div className="notice" role="status">Entorno sin configurar. Contacta al administrador de la plataforma.</div>}
        {message && <div className="notice" role="status">{message}</div>}
        <form action={login} className="form">
          <label>Correo electrónico<input type="email" name="email" autoComplete="email" maxLength={254} required disabled={!configured} placeholder="correo@empresa.com"/></label>
          <label>Contraseña<input type="password" name="password" autoComplete="current-password" maxLength={128} required disabled={!configured}/></label>
          <button disabled={!configured}>Entrar</button>
        </form>
        <p><Link href="/auth/recover">¿Olvidaste tu contraseña o quieres cambiarla?</Link></p>
        <div className="separator"/>
        <details>
          <summary>¿No tienes una cuenta? Regístrate</summary>
          <p className="muted">Confirma tu correo y solicita a tu empresa una invitación. Crear una cuenta no activa una empresa.</p>
          <form action={signUp} className="form">
            <label>Correo electrónico<input type="email" name="email" autoComplete="email" maxLength={254} required disabled={!configured}/></label>
            <label>Contraseña<input type="password" name="password" autoComplete="new-password" minLength={12} maxLength={128} required disabled={!configured}/><span className="hint">Mínimo 12 caracteres.</span></label>
            <button className="secondary" disabled={!configured}>Crear cuenta</button>
          </form>
        </details>
      </div>
    </section>
  </main>;
}
