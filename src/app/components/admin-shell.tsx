import Link from "next/link";
import { logout } from "../actions";
export function AdminShell({title,description,email,back="/account",children}:{
  title:string;description:string;email:string;back?:string;children:React.ReactNode;
}) {
  return <main className="account-shell">
    <header className="topbar"><div className="brand"><span className="brand-mark">V</span><span>Seguridad Vorantheus</span></div>
      <div className="account-user"><Link href={back} className="nav-link">{back==="/account"?"Mis empresas":"Volver al panel anterior"}</Link><span>{email}</span><form action={logout}><button className="secondary">Cerrar sesión</button></form></div>
    </header>
    <div className="account-content"><div className="heading"><h1>{title}</h1><p className="muted">{description}</p></div>{children}</div>
  </main>;
}
