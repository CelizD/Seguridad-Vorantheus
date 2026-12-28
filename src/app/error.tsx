"use client";
import Link from "next/link";
export default function ErrorPage({ reset }: { error: Error; reset: () => void }) {
  return <main className="center-layout"><section className="card narrow"><h1>Algo salió mal</h1>
    <p className="muted">No se pudo completar la operación. Antes de repetirla, comprueba si quedó registrada.</p>
    <p><button type="button" onClick={reset}>Volver a intentar</button></p>
    <p><Link href="/">Ir al inicio</Link></p>
  </section></main>;
}
