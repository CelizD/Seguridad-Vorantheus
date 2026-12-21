# F21.02 — Consolidación de asistencia, turnos e incidencias operativas con manejo de faltantes

Estado: integrada en sandbox (PR #102, CI #407/#408/#409 aprobados). Migración 089 tras 088. No es cálculo laboral, fiscal, salario ni horas pagaderas.

## Consolidación provisional

RPC `list_prepayroll_consolidation(p_org,p_period,p_after = null)`, de solo lectura, para periodos borrador activos. No crea registros de asistencia, no cierra periodos, no congela datos, no exporta y no altera fuentes. Los datos corresponden al snapshot de la sentencia; pueden cambiar entre consultas y páginas si las fuentes cambian. F21.03 deberá establecer una revisión y autorización con versión e invariantes antes de utilizar una consolidación posterior.

- Una fila por turno programado, filtrado por empresa y fecha local de inicio del turno (`starts_on` inclusiva y `ends_before` exclusiva). Un turno nocturno pertenece completo al periodo de inicio; se marca si cruza su fin. Los turnos que terminan exactamente a medianoche no cruzan el límite. No se redistribuye duración por día, zona o periodo. Esta es una decisión provisional de sandbox que deberá consensuarse antes de cualquier nómina.
- Referencias internas de turno, usuario e instalación, fecha local, minutos planificados y minutos observados, estado e indicadores de ausencia, revisión, conflicto, sustitución pendiente y cruce de periodo.
- Minutos planificados: duración real transcurrida de la programación, redondeada hacia abajo, nula para turnos cancelados o sustituidos. Minutos observados: solo diferencia entre las dos marcas oficiales válidas, redondeada hacia abajo, si no hay bloqueadores. No son minutos pagaderos, no estiman horas sin marcas ni descuentan descansos.
- Estados `confirmed`, `scheduled`, `awaiting_entry`, `in_progress`, `missing_both`, `missing_entry`, `missing_exit`, `review_required`, `absence_declared`, `cancelled`, `replaced`, `inconsistent`. Duración observada NULL en todos excepto confirmed. Un periodo sin turnos devuelve cero filas, nunca cero horas imputadas.
- Una declaración de ausencia activa no demuestra remuneración ni comunica su categoría. Una retirada no sustituye una marca faltante. Una sustitución aprobada conserva el original cancelado como referencia, sin duplicar minutos planificados; el sustituto se evalúa por sus propias marcas.
- Operaciones pendientes, conflictos y solicitudes de sustitución pendientes bloquean la confirmación. Rechazos no aportan asistencia. Una ausencia/cancelación con evidencia incompatible, marcas invertidas, no finitas, futuras o un intervalo superior a 24 horas generan revisión por inconsistencia; no se corrigen automáticamente. La entrega de turno sin asistencia no crea horas; se tiene en cuenta como contradicción ante ausencia declarada.
- Se incluyen incidencias vinculadas a asistencia y programación, no incidentes de seguridad ajenos al cálculo administrativo. No se accede a descripciones, salud, ubicaciones GPS ni motivos de ausencia.

## Seguridad y privacidad

- RPC SECURITY DEFINER con search_path vacío, STABLE, grants únicamente authenticated; autorización efectiva owner/admin activo, empresa activa, módulo opt-in, periodo válido y propio. HR y demás roles no habilitados en este incremento.
- Fuentes privadas sin acceso directo; filtros de organización, turno y usuario. Consulta paginada por UUID, máximo 51 filas, con índices de búsqueda para operaciones sin resolver y sustituciones aprobadas.
- No expone nombres, correos, números de empleado, motivos de incapacidad, coordenadas, marcas crudas, actores, identificadores de operación o importes. Los UUID de usuario siguen siendo datos seudónimos vinculables, no anónimos. Usar solo datos ficticios en sandbox; validar alcance HR, logs de consulta, retención, revocación, carga y prueba de navegador antes de piloto. Consulta sin auditoría de exportación porque no emite archivos; la autorización de reportes y trazabilidad se abordarán después.

## Evidencias

Prueba SQL `tests/sql/prepayroll_consolidation.sql` en ambos runners: estados de fuentes y conflictos sintéticos, límites de fecha local (incluida medianoche), no duplicación entre periodos, falta de datos, paginación 55 filas, privacidad, permisos, suspensión, retiro, desactivación y ausencia de escrituras. Se amplía la verificación de esquema. CI #407/#408/#409 aprobados. No certifica exactitud salarial ni autoriza producción.
