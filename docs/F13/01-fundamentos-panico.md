# F13.01 — Fundamentos de alertas de pánico (sólo simulacros)

F12 cerrada técnicamente para sandbox. F13.01 no es un servicio de emergencia, no envía alertas, no contacta terceros, no hace seguimiento de ubicación ni pide ayuda. No utilizar como mecanismo de emergencia. No hay endpoint de alerta real. La única modalidad persistible es `simulation`; los recibos dicen `dispatch: not_supported` y la interfaz no emplea un botón de pánico operativo.

## Modelo y permisos
- Migración 052: `panic_drills` opcional/deshabilitado por defecto para empresas existentes y futuras; sólo propietario cambia preferencia. Activarlo habilita únicamente ejercicios, nunca un modo real.
- Ledger privado con RLS y sin grants directos; identificación de empresa, instalación, puesto y actor derivada del turno propio. FK compuesta y registro inmutable. Sin texto libre, coordenadas, teléfonos, nombres ni datos de terceros.
- Guardia/supervisor operativo con personal, asignación vigente, turno abierto y asistencia confirmada; se exige confirmación explícita de simulacro. Un ejercicio por turno, reintento idéntico con mismo UUID devuelve recibo; nuevo UUID en turno ya registrado se rechaza. Bloqueo de turno/membresía/módulo y transacción de evento+auditoría.
- Propietario/administrador o supervisor asignado consulta historial por instalación, paginado 50; sin accesos directos para guardias ni otros roles. Al deshabilitar se bloquean lectura y escritura; se preserva historial. No se utilizan datos personales reales en sandbox.

## Pantallas
`/guard/panic-drills` requiere conexión y módulo habilitado. Pantalla neutral de entrenamiento con confirmación deliberada y recibo emitido por servidor, sin indicar despacho ni ayuda en camino. `/account/panic-drills` consulta histórica. No hay cola offline ni notificación push, SMS, correo, llamada, sirena o integración con monitoreo. Si la red falla no se afirma que el registro llegó; reintentar el mismo ejercicio mientras la pantalla permanece abierta.

## Verificación y puerta de seguridad
SQL: opt-in, rol/turno/ámbito, no modalidad live, confirmación, idempotencia, rechazo de segundo ejercicio, rollback, auditoría, inmutabilidad y grants; smoke web de rutas protegidas. Pendientes validación Auth real, pruebas de pérdida de red, accesibilidad, ergonomía, desempeño, disponibilidad, procedimientos humanos y privacidad. F13.02 propone recepción y reconocimiento de simulacros, no activación de producción. Requisitos de tiempos y escalamiento, responsabilidades, canales alternos, disponibilidad, recuperación, políticas de datos y pruebas de campo deben acordarse y validarse antes de cualquier piloto autorizado. No afirmar recepción humana por un simple recibo de DB.
