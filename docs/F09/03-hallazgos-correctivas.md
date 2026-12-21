# F09.03 — Hallazgos y acciones correctivas

F09.02 integrada con [PR #40](https://github.com/CelizD/Seguridad-Vorantheus/pull/40), CI [#166](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50739323462), [#167](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50739337934) y [#168 main](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50739726830) aprobados.

## Reglas
- Un hallazgo por punto marcado como observación de una supervisión (incluye supervisiones de visitas). Propietario y administrador pueden crear desde cualquier registro autorizado; el supervisor solo desde sus propios registros en sitios vigentes. Prioridad baja, media o alta, descripción de hasta 500 caracteres. No registrar datos personales o médicos.
- Propietario y administrador asignan una acción concreta, fecha límite y supervisor activo, verificado y asignado al sitio. Plazo futuro de hasta 180 días, zonas existentes de asistencia y rechazo de horarios ambiguos/inexistentes.
- Supervisores ven sus hallazgos o acciones asignadas en sitios vigentes. Solo el responsable puede enviar su resolución; queda pendiente de verificación. Gestor verifica/cierra o reabre con motivo. Reasignación permitida en estado asignado. El vencimiento no cierra un hallazgo ni sustituye verificación humana.
- Estados abierto, asignado, enviado a verificación, cerrado. Cada transición exige la revisión esperada y bloquea la fila; un reintento exacto conserva su ID y un formulario obsoleto se rechaza. Un evento inmutable por revisión preserva el historial de asignaciones, informes, verificaciones y reaperturas. El panel muestra última nota y estado; la vista completa se reserva para F09.04.
- RLS, privilegios mínimos, aislamiento por empresa y sitio, historial no eliminable desde la API. La auditoría transversal conserva IDs, no descripciones ni notas. No se crean incidentes ni asistencia automáticamente.

## Validación

Migración 035 después de 034. Tests SQL de vínculo al checklist, duplicados, validación y alcance de roles, revisión obsoleta, reasignación, transiciones, revocación, auditoría y privacidad. Smoke web de ruta protegida. CI y staging Auth real pendientes; las pruebas de concurrencia con conexiones independientes se reservan para F09.05.

F09.04 incorporará evidencia e historial detallado. Sin fotos, notificaciones, offline ni autorización de piloto/producción.
