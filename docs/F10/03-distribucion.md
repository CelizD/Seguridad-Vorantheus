# F10.03 — Asignación y distribución
F10.02 integrada mediante PR #45, CI #187 y #188 aprobados.

- Owner/admin asignan individualmente una versión publicada a guardia o supervisor con membresía activa, correo confirmado y asignación vigente a la instalación. Se admite reasignar explícitamente la misma versión mediante un nuevo UUID; no hay asignación masiva ni programada.
- Bandeja online del operador, paginada, solo de su identidad y empresa seleccionada. En caso de revocación de sitio, rol, membresía o módulo no se permite leer ni responder. No requiere turno abierto: la asignación identifica la instalación y el destinatario, no un puesto o turno.
- Cada asignación fija la versión, permite una única respuesta inmutable y genera recibo. Reintento de los mismos datos devuelve el mismo folio; variantes generan conflicto. Se bloquea la fila de asignación para serializar envío y cancelación; se bloquea el alcance vigente antes de cada escritura.
- Owner/admin consultan pendientes, completadas, canceladas y sin acceso; pueden cancelar pendientes, nunca completadas. Se audita asignación, cancelación y envío sin almacenar respuestas en auditoría. La consulta de contenido, evidencias y exportación se reserva para F10.04.
- Tabla privada con RLS y sin grants directos, FK compuesta entre respuesta y destinatario/versión/alcance, siete RPC autenticadas. Captura directa de F10.02 se conserva para owner/admin/supervisor; guardia únicamente por asignación. No hay push, chat, email ni almacenamiento offline.

## Evidencia
Migración 039 tras 038; pruebas SQL y PGlite de versionado, destinatarios, aislamiento, revocación, repetición, cancelación y auditoría; smoke de rutas protegidas. CI #191 y #192 aprobados; integrada por PR #46. Pruebas de carrera independientes y staging con Auth real reservadas para cierre F10.05. No autoriza piloto o producción.
