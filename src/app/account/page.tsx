import { redirect } from "next/navigation";
import Link from "next/link";
import { SessionSignal } from "../session-signal";
import { canUseGuardWorkspace,makeScope } from "../../guard-queue.mjs";
import { canManagePersonnel,canVerifyPersonnel,isPersonnelRole } from "../../personnel.mjs";
import { canMarkAttendance,canSuperviseShifts } from "../../attendance.mjs";
import {canViewTeamLogbook,canWriteLogbook} from "../../logbook.mjs";
import { canSuperviseInstructions, canReadInstructions } from "../../instructions.mjs";
import { canViewMonitoring } from "../../monitoring.mjs";
import { canViewPatrols } from "../../patrol.mjs";
import { staffRole } from "../../lib/staff";
import { canAdministerCompany,canAuditCompany } from "../../administration.mjs";
import { authConfig } from "../../lib/config";
import { loadContext } from "../../lib/context";
import { roleLabels, inviteLabels } from "../../lib/labels";
import { acceptInvitation, chooseOrganization, logout, revokeInvitation } from "../actions";
import { InviteForm } from "./invite-form";
export const dynamic = "force-dynamic";
const messages: Record<string,string> = {
  forbidden: "No tienes acceso a ese panel.",
  selection: "Empresa no disponible. Selecciona una empresa a la que pertenezcas.",
  invite: "No se pudo canjear el código. Confirma que corresponde a tu correo verificado y sigue vigente.",
  accepted: "Invitación aceptada. Ya puedes acceder a la empresa.",
  revoked: "Invitación revocada.",
  revoke: "No se pudo revocar la invitación.",
};
type Invitation = { invitation_id: string; email: string; role: string; status: string; expires_at: string };
export default async function AccountPage({searchParams}: {searchParams: Promise<{status?: string}>}) {
  if (!authConfig()) redirect("/?status=config");
  const { supabase, user, memberships, selected } = await loadContext();
  const platformRole = await staffRole(supabase);
  const { status } = await searchParams;
  const message = typeof status === "string" && Object.hasOwn(messages,status) ? messages[status] : null;
  let monitoringEnabled=false;
  if(selected&&canViewMonitoring(selected.role)){
    const m=await supabase.from("organization_modules").select("enabled").eq("organization_id",selected.id).eq("module_key","monitoring").maybeSingle();
    monitoringEnabled=!m.error&&m.data?.enabled===true;
  }
  let equipmentEnabled=false;
  if(selected&&["owner","admin","supervisor"].includes(selected.role)){
    const m=await supabase.from("organization_modules").select("enabled").eq("organization_id",selected.id).eq("module_key","equipment").maybeSingle();
    equipmentEnabled=!m.error&&m.data?.enabled===true;
  }
  let supervisionEnabled=false;
  if(selected&&["owner","admin","supervisor"].includes(selected.role)){
    const m=await supabase.from("organization_modules").select("enabled").eq("organization_id",selected.id).eq("module_key","supervision").maybeSingle();
    supervisionEnabled=!m.error&&m.data?.enabled===true;
  }
  let goodsEnabled=false;
  if(selected&&["owner","admin","supervisor"].includes(selected.role)){
    const m=await supabase.from("organization_modules").select("enabled").eq("organization_id",selected.id).eq("module_key","asset_goods").maybeSingle();
    goodsEnabled=!m.error&&m.data?.enabled===true;
  }
  let parcelsEnabled=false;
  if(selected&&["owner","admin","supervisor"].includes(selected.role)){
    const m=await supabase.from("organization_modules").select("enabled").eq("organization_id",selected.id).eq("module_key","parcels").maybeSingle();
    parcelsEnabled=!m.error&&m.data?.enabled===true;
  }
  let emergenciesEnabled=false;
  if(selected&&["owner","admin","supervisor"].includes(selected.role)){
    const m=await supabase.from("organization_modules").select("enabled").eq("organization_id",selected.id).eq("module_key","emergencies").maybeSingle();
    emergenciesEnabled=!m.error&&m.data?.enabled===true;
  }
  let indicatorsEnabled=false;
  if(selected&&["owner","admin"].includes(selected.role)){
    const m=await supabase.from("organization_modules").select("enabled").eq("organization_id",selected.id).eq("module_key","indicators").maybeSingle();
    indicatorsEnabled=!m.error&&m.data?.enabled===true;
  }
  let integrationsEnabled=false;
  if(selected&&["owner","admin"].includes(selected.role)){
    const m=await supabase.from("organization_modules").select("enabled").eq("organization_id",selected.id).eq("module_key","integrations").maybeSingle();
    integrationsEnabled=!m.error&&m.data?.enabled===true;
  }
  let automationEnabled=false;
  if(selected&&["owner","admin","supervisor"].includes(selected.role)){
    const m=await supabase.from("organization_modules").select("enabled").eq("organization_id",selected.id).eq("module_key","automation").maybeSingle();
    automationEnabled=!m.error&&m.data?.enabled===true;
  }
  let communicationEnabled=false;
  if(selected&&["owner","admin","supervisor","monitor","guard"].includes(selected.role)){
    const m=await supabase.from("organization_modules").select("enabled").eq("organization_id",selected.id).eq("module_key","communication").maybeSingle();
    communicationEnabled=!m.error&&m.data?.enabled===true;
  }
  let panicDrillsEnabled=false;
  if(selected&&["owner","admin","supervisor","monitor"].includes(selected.role)){
    const m=await supabase.from("organization_modules").select("enabled").eq("organization_id",selected.id).eq("module_key","panic_drills").maybeSingle();
    panicDrillsEnabled=!m.error&&m.data?.enabled===true;
  }
  let vehiclesEnabled=false;
  if(selected&&["owner","admin","supervisor"].includes(selected.role)){
    const m=await supabase.from("organization_modules").select("enabled").eq("organization_id",selected.id).eq("module_key","vehicles").maybeSingle();
    vehiclesEnabled=!m.error&&m.data?.enabled===true;
  }
  let preregistrationEnabled=false;
  if(selected&&["owner","admin","supervisor"].includes(selected.role)){
    const m=await supabase.from("organization_modules").select("enabled").eq("organization_id",selected.id).eq("module_key","preregistration").maybeSingle();
    preregistrationEnabled=!m.error&&m.data?.enabled===true;
  }
  let formsEnabled=false;
  if(selected&&["owner","admin","supervisor"].includes(selected.role)){
    const m=await supabase.from("organization_modules").select("enabled").eq("organization_id",selected.id).eq("module_key","forms").maybeSingle();
    formsEnabled=!m.error&&m.data?.enabled===true;
  }
  let invitations: Invitation[] = [];
  let invitationsError = false;
  if (selected?.role === "owner") {
    const { data, error } = await supabase.rpc("list_organization_invitations", { p_org: selected.id });
    invitationsError = Boolean(error);
    invitations = data ?? [];
  }
  return <main className="account-shell"><SessionSignal scope={selected&&canMarkAttendance(selected.role)?makeScope(user.id,selected.id).key:null}/>
    <header className="topbar"><div className="brand"><span className="brand-mark">V</span><span>Seguridad Vorantheus</span></div><div className="account-user"><span>{user.email}</span><form action={logout}><button className="secondary">Cerrar sesión</button></form></div></header>
    <div className="account-content">
      <div className="heading"><div><p className="eyebrow">ESPACIO DE TRABAJO</p><h1>{selected ? selected.name : "Tus empresas"}</h1><p className="muted">{selected ? roleLabels[selected.role] : "Selecciona una empresa o acepta una invitación."}</p></div></div>
      <nav className="section-nav" aria-label="Paneles disponibles">
        <Link className="nav-link" href="/client" prefetch={false}>Portal del cliente</Link>
        {goodsEnabled&&<Link className="nav-link" href="/account/goods" prefetch={false}>Activos y mercancías</Link>}
        {parcelsEnabled&&<Link className="nav-link" href="/account/parcels" prefetch={false}>Paquetería</Link>}
        {emergenciesEnabled&&<Link className="nav-link" href="/account/emergencies" prefetch={false}>Emergencias (simulación)</Link>}
        {indicatorsEnabled&&<Link className="nav-link" href="/account/indicators" prefetch={false}>Indicadores</Link>}
        {integrationsEnabled&&<Link className="nav-link" href="/account/integrations" prefetch={false}>Integraciones (sin conexión)</Link>}
        {automationEnabled&&<Link className="nav-link" href="/account/automation" prefetch={false}>Automatización (simulación)</Link>}
        {communicationEnabled&&<Link className="nav-link" href="/account/communication" prefetch={false}>Comunicación</Link>}
        {panicDrillsEnabled&&<Link className="nav-link" href="/account/panic-drills" prefetch={false}>Gestión de simulacros</Link>}
        {vehiclesEnabled&&<Link className="nav-link" href="/account/vehicles" prefetch={false}>Control de vehículos</Link>}
        {preregistrationEnabled&&<Link className="nav-link" href="/account/visitors/preregistration" prefetch={false}>Prerregistro de visitantes</Link>}
        {formsEnabled&&<Link className="nav-link" href="/account/forms" prefetch={false}>Formularios configurables</Link>}
        {supervisionEnabled&&<Link className="nav-link" href="/account/supervisions" prefetch={false}>Supervisiones</Link>}
        {equipmentEnabled&&<Link className="nav-link" href="/account/equipment" prefetch={false}>Equipo y activos</Link>}
        {monitoringEnabled&&<Link className="nav-link" href="/account/monitoring" prefetch={false}>Centro de monitoreo</Link>}
        {selected&&canUseGuardWorkspace(selected.role)&&<Link className="nav-link" href="/guard" prefetch={false}>Aplicación del guardia</Link>}
        {selected&&canManagePersonnel(selected.role)&&<Link className="nav-link" href="/account/personnel" prefetch={false}>Personal y credenciales</Link>}
        {selected&&isPersonnelRole(selected.role)&&<Link className="nav-link" href="/account/personnel/card" prefetch={false}>Mi credencial</Link>}
        {selected&&canVerifyPersonnel(selected.role)&&<Link className="nav-link" href="/account/personnel/verify" prefetch={false}>Verificar credencial</Link>}
        {selected&&canSuperviseShifts(selected.role)&&<Link className="nav-link" href="/account/shifts" prefetch={false}>Turnos y asistencia</Link>}
        {selected&&canMarkAttendance(selected.role)&&<Link className="nav-link" href="/account/shifts/mine" prefetch={false}>Mis turnos</Link>}
        {selected&&canViewPatrols(selected.role)&&<Link className="nav-link" href="/account/patrols" prefetch={false}>Puntos y recorridos QR</Link>}{selected&&canViewPatrols(selected.role)&&<Link className="nav-link" href="/account/patrols/runs" prefetch={false}>Historial de rondines</Link>}{selected&&canUseGuardWorkspace(selected.role)&&<Link className="nav-link" href="/guard/patrols" prefetch={false}>Mis rondines</Link>}
        {selected&&canSuperviseInstructions(selected.role)&&<Link className="nav-link" href="/account/instructions" prefetch={false}>Consignas operativas</Link>}
        {selected&&canViewTeamLogbook(selected.role)&&<Link className="nav-link" href="/account/logbook" prefetch={false}>Bitácora digital</Link>}
        {selected&&canWriteLogbook(selected.role)&&<Link className="nav-link" href="/guard/logbook" prefetch={false}>Mi bitácora</Link>}
        {selected&&canViewTeamLogbook(selected.role)&&<Link className="nav-link" href="/account/visitors" prefetch={false}>Control de visitantes</Link>}
        {selected&&canWriteLogbook(selected.role)&&<Link className="nav-link" href="/guard/visitors" prefetch={false}>Registro de visitantes</Link>}
        {selected&&canViewTeamLogbook(selected.role)&&<Link className="nav-link" href="/account/incidents" prefetch={false}>Gestión de incidentes</Link>}
        {selected&&canWriteLogbook(selected.role)&&<Link className="nav-link" href="/guard/incidents" prefetch={false}>Mis incidentes</Link>}
        {selected&&canViewTeamLogbook(selected.role)&&<Link className="nav-link" href="/account/handovers" prefetch={false}>Seguimiento de relevos</Link>}
        {selected&&canWriteLogbook(selected.role)&&<Link className="nav-link" href="/guard/handovers" prefetch={false}>Entrega y recepción</Link>}
        {selected&&canReadInstructions(selected.role)&&<Link className="nav-link" href="/guard/instructions" prefetch={false}>Mis consignas</Link>}
        {platformRole&&<Link className="nav-link" href="/staff">Vorantheus Staff</Link>}
        {selected&&canAdministerCompany(selected.role)&&<Link className="nav-link" href="/account/admin">Configuración empresarial</Link>}
        {selected&&canAuditCompany(selected.role)&&<Link className="nav-link" href="/account/audit">Auditoría empresarial</Link>}
      </nav>
      {message && <div className="notice" role="status">{message}</div>}
      <div className="account-grid">
        <section className="card"><h2>Mis empresas</h2>
        {memberships.length ? <div className="org-list">{memberships.map(org => <form key={org.id} action={chooseOrganization}><input type="hidden" name="organization" value={org.id}/><button className={"org-button"+(org.id === selected?.id ? " selected":"")}><span><strong>{org.name}</strong><small>{roleLabels[org.role] ?? org.role}</small></span><span>{org.id === selected?.id ? "Activa" : "Entrar"}</span></button></form>)}</div> : <p className="muted">Tu cuenta todavía no pertenece a una empresa. Solicita una invitación o el alta aprobada por Vorantheus.</p>}
        </section>
        <section className="card"><h2>Aceptar invitación</h2><p className="muted">Introduce el código que te compartió el propietario.</p><form action={acceptInvitation} className="form"><label>Código de invitación<input name="code" required minLength={64} maxLength={64} pattern="[a-fA-F0-9]{64}" autoComplete="off" spellCheck={false}/></label><button>Aceptar invitación</button></form></section>
      </div>
      {selected?.role === "owner" && <div className="account-grid">
        <section className="card"><h2>Invitar a un colaborador</h2><InviteForm key={selected.id} organizationId={selected.id}/></section>
        <section className="card"><h2>Invitaciones recientes</h2>
          {invitationsError ? <p role="alert">No se pudieron cargar las invitaciones.</p> : !invitations.length ? <p className="muted">Todavía no hay invitaciones.</p> : <ul className="inv-list">{invitations.map(i => <li key={i.invitation_id}><div><strong>{i.email}</strong><small>{roleLabels[i.role]} · {inviteLabels[i.status]}</small></div>{i.status === "pending" && <form action={revokeInvitation}><input type="hidden" name="organization" value={selected.id}/><input type="hidden" name="invitation" value={i.invitation_id}/><button className="secondary">Revocar</button></form>}</li>)}</ul>}
        </section>
      </div>}
    </div>
  </main>;
}
