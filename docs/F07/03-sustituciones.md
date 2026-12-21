# F07.03 — Sustituciones de turno

Ruta: /account/shifts/substitutions. Requiere módulo de monitoreo activo. Un supervisor puede consultar instalaciones asignadas y proponer; dueño/administrador decide. La solicitud no cambia cobertura, asistencia ni turnos. La aprobación revalida puesto, perfil activo y horario, conserva el original como cancelado y crea otro con mismos datos operativos. Una solicitud pendiente por turno; repetir la misma decisión no genera una segunda sustitución. Registro de auditoría sin nombres ni motivos libres.

La lista muestra hasta 100 turnos futuros sin asistencia ni relevo y hasta 100 candidatos activos asignados al mismo puesto, sin solapamiento. No certifica descanso legal, disponibilidad real o consentimiento, no infiere ausencias ni envía notificaciones. No admite sustitución de turnos comenzados ni reconstruye relevos existentes. Los pendientes obsoletos se pueden rechazar. El historial prioriza pendientes (hasta 100).

Aplicar migración 027 después de 026 solo en entorno autorizado. Pruebas SQL de permisos, conflictos, revalidación, repetición y trazabilidad incluidas en CI; validación de campo pendiente.
