"use client";
import "./globals.css";
export default function GlobalError({ reset }: { error: Error; reset: () => void }) {
  return <html lang="es-MX"><body><main className="center-layout"><section className="card narrow"><h1>Algo salió mal</h1>
    <p className="muted">La aplicación no pudo cargar esta pantalla.</p>
    <button type="button" onClick={reset}>Volver a intentar</button>
  </section></main></body></html>;
}
