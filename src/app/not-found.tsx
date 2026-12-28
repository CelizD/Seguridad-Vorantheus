import Link from "next/link";
export default function NotFound() {
  return <main className="center-layout"><section className="card narrow"><h1>Página no encontrada</h1>
    <p className="muted">La dirección no existe o ya no está disponible.</p>
    <p><Link href="/">Ir al inicio</Link></p>
  </section></main>;
}
