"use client";
import { useActionState, useState } from "react";
import { createInvitation, type InviteState } from "../actions";
import { INVITABLE_ROLES } from "../../identity.mjs";
import { roleLabels } from "../../lib/labels";
export function InviteForm({ organizationId }: { organizationId: string }) {
  const [state, action, pending] = useActionState<InviteState, FormData>(createInvitation, {});
  const [copied, setCopied] = useState(false);
  return <form action={action} className="form" onSubmit={() => setCopied(false)}>
    <input type="hidden" name="organization" value={organizationId}/>
    <label>Correo del colaborador<input name="email" type="email" maxLength={254} required placeholder="guardia@empresa.com"/></label>
    <label>Rol<select name="role" defaultValue="guard">{INVITABLE_ROLES.map(role => <option key={role} value={role}>{roleLabels[role]}</option>)}</select></label>
    <button disabled={pending}>{pending ? "Generando…" : "Generar invitación"}</button>
    {state.error && <p role="alert" className="notice">{state.error}</p>}
    {state.code && <div className="code-panel"><strong>Código de acceso único</strong><p>Compártelo de forma privada con el destinatario. Caduca en 72 horas y no volverá a mostrarse.</p>
      <input readOnly value={state.code} aria-label="Código de invitación"/>
      <button type="button" className="secondary" onClick={async()=>{try { await navigator.clipboard.writeText(state.code!); setCopied(true); } catch { setCopied(false); }}}>{copied ? "Copiado" : "Copiar código"}</button>
    </div>}
  </form>;
}
