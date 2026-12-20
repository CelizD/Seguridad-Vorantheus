import { confirmEmail } from "../../actions";
import Link from "next/link";
export const dynamic = "force-dynamic";
export default async function ConfirmPage({ searchParams }: {searchParams: Promise<{token_hash?: string; type?: string}>}) {
  const params = await searchParams;
  const token = typeof params.token_hash === "string" && params.token_hash.length <= 512 && /^[a-zA-Z0-9_-]+$/.test(params.token_hash) && params.type === "email" ? params.token_hash : null;
  return <main className="center-layout"><section className="card narrow"><h1>Confirmar correo</h1>
  {token ? <><p className="muted">Confirma tu dirección para continuar a Seguridad Vorantheus.</p><form action={confirmEmail}><input type="hidden" name="token_hash" value={token}/><button>Confirmar mi correo</button></form></> : <><p>Enlace de confirmación inválido.</p><Link href="/">Volver al acceso</Link></>}
  </section></main>;
}
