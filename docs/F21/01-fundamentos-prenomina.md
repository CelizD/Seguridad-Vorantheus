# F21.01 — Fundamentos de Prenómina

Estado: integrado mediante PR #101, CI #403/#404 aprobados; únicamente sandbox. No se trata de nómina fiscal ni de un cálculo salarial, y no se autorizan pagos, CFDI, dispersión bancaria ni integraciones externas.

## Contrato

- Módulo `prepayroll` deshabilitado por defecto tanto para empresas existentes como futuras. Solo un propietario activo puede habilitarlo mediante la administración de módulos ya existente.
- Periodo borrador administrativo por empresa, con fechas civiles ISO `starts_on` inclusiva y `ends_before` exclusiva. Límites técnicos: fechas entre 2000-01-01 y 2101-01-01; duración de 1 a 31 días. No se interpreta el periodo como calendario fiscal ni como jornada pagadera.
- No se permite solapar dos periodos borrador en una empresa: una clave primaria por empresa y día de calendario lo impide incluso ante escrituras concurrentes; la transacción reserva todas las fechas o ninguna. Periodos contiguos y periodos iguales en empresas diferentes sí se permiten.
- RPCs `create_prepayroll_period(org,start,end,request)`, `list_prepayroll_periods(org,after,state)` y `retire_prepayroll_period(org,period)`. El listado acepta all/draft/retired, cursor UUID, límite 51; no expone actor, solicitud ni reservas internas.
- Creación idempotente por actor y empresa; reintento modificado genera conflicto. Retiro idempotente, conserva la referencia inmutable y libera las reservas; una nueva referencia requiere otra solicitud. Evento de auditoría dentro de la misma transacción.
- Acceso efectivo solo propietario/administrador activo de la empresa y módulo habilitado. Se conserva el rol HR existente sin concederle acceso todavía; revisar delegación específica antes de incluir datos de personal. No se permite acceso directo a tablas para anon, authenticated o service_role.
- No se captura salario, RFC, CURP, NSS, cuenta bancaria, asistencia individual ni datos personales nuevos. Las fechas son referencias administrativas, no certificación de horas, incidencias o remuneración.

## Validación

Migración 088 tras 087. Pruebas SQL con datos ficticios: activación, roles y permisos, aislamiento, rangos inválidos, no solapamiento, contigüidad, reintentos, historial, suspensión, desactivación, minimización, rollback de auditoría y reservas. Catálogo y etiquetas de módulo, pruebas del dominio y verificación de esquema actualizadas. CI #403 del PR y #404 posterior a fusión aprobados (143/143 pruebas, regresión SQL y verificación de permisos); las pruebas de carreras dedicadas y de integración de datos operativos deberán acreditarse en incrementos posteriores.

## Secuencia propuesta

- F21.02 — Consolidación de asistencia, turnos e incidencias operativas con manejo de faltantes.
- F21.03 — Validación, revisión y autorización de prenómina exclusivamente preliminar.
- F21.04 — Historial, privacidad y reportes autorizados, sin dispersión.
- F21.05 — Auditoría integral y cierre técnico para sandbox.

Antes de cualquier uso real, validar normativa laboral/fiscal aplicable con responsables especializados, reglas horarias y de corte, bases de cálculo, autorización de HR, privacidad, retención, control de exportaciones y pruebas de carga. No habilitar datos reales ni pagos por este incremento.
