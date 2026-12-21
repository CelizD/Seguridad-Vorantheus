# F20.01 — Fundamentos de Emergencias
Estado: en desarrollo, sandbox; migración 084. No se autoriza piloto ni producción.

- Módulo opcional `emergencies`, desactivado por defecto en empresas nuevas y existentes. Separado de Incidentes y Simulacros de pánico. No comunica con servicios externos ni desencadena alarmas.
- Referencias administrativas de coordinación por organización, instalación y puesto existente. No son rutas de evacuación, áreas seguras, puntos de reunión certificados ni instrucciones de actuación. Una versión activa por puesto; alta idempotente por actor/solicitud, retiro irreversible y nueva versión al reactivar.
- Propietario/administrador activos gestionan; supervisor activo sólo consulta instalaciones asignadas. Requiere empresa activa, módulo opt-in y ámbito exacto; escrituras bloquean el ámbito, auditan transaccionalmente y preservan versiones.
- RPC `register_emergency_coordination_point`, `retire_emergency_coordination_point`, `list_emergency_coordination_points`. RLS, funciones privadas sin grants directos, proyección de cinco campos (identificador de referencia, puesto, nombre existente y fechas), filtro de estado y cursor UUID (51 filas, 50 visibles).
- Sin contactos, números telefónicos, ubicación GPS, datos de víctimas, documentos, instrucciones médicas, alertas, llamadas, despacho ni seguimiento de emergencias reales. No usar como canal de respuesta real. Los procesos de emergencia externos siguen siendo independientes.
- Pruebas de opt-in, roles, aislamiento, idempotencia, retiro/versionado, proyección, auditoría (incluida reversión de alta y retiro ante fallo), inmutabilidad y grants. CI pendiente.

## Roadmap propuesto
F20.02 — Registro estructurado de eventos simulados y documentación mínima; F20.03 — Seguimiento y coordinación autorizada exclusivamente simulados; F20.04 — Historial, privacidad y reportes autorizados; F20.05 — Auditoría integral y cierre técnico sandbox. Cualquier activación de canales reales requiere una revisión independiente de seguridad, disponibilidad, privacidad, procedimientos y autorización.
