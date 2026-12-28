import Link from "next/link";
import { isTokenHash } from "../../../password-recovery.mjs";
import { completePasswordReset } from "../../actions";
export const dynamic = "force-dynamic";
const messages: Record<string,string> = {
  weak: "La contraseña debe tener de 12 a 128 caracteres.",
  mismatch: "Las contraseñas no coinciden.",
};
export default async function ResetPage({ searchParams }: {searchParams: Promise<{token_hash?: string; type?: string; status?: string}>}) {
  const params = await searchParams;
  const token = params.type === "recovery" && isTokenHash(params.token_hash) ? params.token_hash : null;
  const message = typeof params.status === "string" && Object.hasOwn(messages,params.status) ? messages[params.status] : null;
  // The GET only renders the form; the single-use token is consumed by the POST.
  return <main className="center-layout"><section className="card narrow"><h1>Contraseña nueva</h1>
  {token ? <>{message && <div className="notice" role="status">{message}</div>}
    <form action={completePasswordReset} className="form">
      <input type="hidden" name="token_hash" value={token}/>
      <label>Contraseña nueva<input type="password" name="password" autoComplete="new-password" minLength={12} maxLength={128} required/><span className="hint">Mínimo 12 caracteres.</span></label>
      <label>Repite la contraseña<input type="password" name="confirmation" autoComplete="new-password" minLength={12} maxLength={128} required/></label>
      <button>Guardar contraseña</button>
    </form></> : <><p>Enlace de recuperación inválido.</p><Link href="/auth/recover">Solicitar un enlace nuevo</Link></>}
  </section></main>;
}
