# F07.04 — Ausencias administrativas

En /account/shifts/absences, dueño, administrador y supervisor de instalación registran declaraciones por turno (permiso, incapacidad sin diagnóstico, otra ausencia, falta sin justificar solo tras finalizar). Solo dueño/administrador retira la declaración, sin borrar historial. No hay datos médicos adjuntos ni texto libre. Auditoría sin categoría. No se escriben marcas de asistencia ni se cancela automáticamente el turno.

El calendario semanal excluye turnos con declaración activa sin marca oficial; la asistencia confirmada prevalece. La vista de ausencias alerta sobre declaraciones abiertas o con evidencia posterior; ofrece enlace al flujo de sustitución para turnos futuros. No se envía correo, SMS ni push. Una sustitución programada no certifica cobertura real. El resumen cuenta declaraciones por turno, no personas únicas ni tasas disciplinarias. La ventana se filtra por inicio UTC (máximo 31 días; hasta 200 filas; resumen completo). Las cancelaciones o retiradas conservan trazabilidad. El tablero de cobertura actual conserva su comportamiento; la proyección semanal incorpora ausencias.

Migración 028 tras 027. Validar en staging antes de uso real; no se conectan servicios externos. Las pruebas SQL verifican declaración, restricciones, aislamiento, proyección, retirada y sustitución.
