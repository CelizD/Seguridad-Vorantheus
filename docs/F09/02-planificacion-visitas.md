# F09.02 — Planificación y seguimiento de visitas

F09.01 integrada con [PR #39](https://github.com/CelizD/Seguridad-Vorantheus/pull/39), CI [#163](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50738765014), [#164](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50738780797) y [#165 main](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50738986438) aprobados.

## Reglas

- El módulo sigue siendo opt-in. Propietario y administrador planifican y cancelan; asignan únicamente a un supervisor activo, con correo verificado y asignación vigente a la instalación.
- Ventana hasta 24 h, máximo 180 días hacia delante y hasta cinco minutos de tolerancia hacia atrás para registrar una visita inmediata. Se reutilizan las zonas admitidas en asistencia, con rechazo explícito de horas locales ambiguas o inexistentes.
- Dos ventanas pendientes de un mismo supervisor no se traslapan en la empresa, incluso si corresponden a distintos sitios. Serialización por fila de membresía; no se acredita aún con dos conexiones reales en esta fase.
- El supervisor solo consulta sus visitas programadas en sitios asignados. Los gestores ven el historial del sitio. Estado derivado de hora oficial: programada, en ventana, vencida, cancelada, completada o completada fuera de ventana.
- El supervisor asignado completa una visita después de su inicio; el checklist inmutable y el enlace se crean en una sola transacción. Acepta reintento exacto; rechaza reutilización de solicitudes y no permite vincular un registro anterior. Las finalizaciones tardías se identifican sin ocultarlas.
- La cancelación conserva historia y no admite visitas completadas. Para cambiar una ventana, se cancela y crea otra. No genera asistencia ni incidentes y no acredita presencia física.

## Validación

Migración 034 después de 033. Pruebas de ventana, horario, traslape, scope por actor y sitio, idempotencia, revocación, cancelación, cierre y auditoría. PostgreSQL y PGlite; smoke web de acceso sin configuración. CI de este PR y validación Auth real pendientes.

Sin recurrencias automáticas, notificaciones, ruta GPS, fotos, modo offline ni gestión de hallazgos. No autoriza piloto ni producción.
