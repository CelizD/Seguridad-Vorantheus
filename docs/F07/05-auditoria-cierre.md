# F07.05 — Auditoría integral y puerta de cierre de cobertura

Estado: candidato de sandbox en validación. F07.04 está integrada en main (commit `102f59134487c080a1bd7dd661480448d2be16a4`); [CI del PR #32, ejecución #137](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50731407548) y [CI de main #138](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50731641204) aprobados. No se declara cierre hasta acreditar el CI de este PR y el CI posterior de main.

## Matriz de aceptación automatizada

| Caso | Evidencia prevista |
| --- | --- |
| RLS y privilegios | f07_contract.sql: 4 tablas privadas con RLS, 12 RPC con SECURITY DEFINER/search_path vacío, 4 helpers sin acceso directo |
| Cobertura actual y semanal | coverage.sql, coverage_forecast.sql, f07_integral.sql: metas, regla semanal, mínimo de personal y faltantes; la proyección no acredita asistencia |
| Ausencia y asistencia oficial | shift_absences.sql, f07_integral.sql: declaración no fabrica una marca; llegada posterior genera conflicto y restaura elegibilidad de proyección |
| Sustitución | shift_substitutions.sql, f07_integral.sql: solicitud, aprobación, reemplazo y nuevo faltante si el reemplazo tiene ausencia activa |
| Acceso y revocación | f07_integral.sql: dueño, dueño ajeno, guardias, supervisor y monitor; revocación del sitio y deshabilitación del módulo |
| Privacidad y trazabilidad | f07_integral.sql: cantidad exacta de eventos oficiales y auditoría de declaraciones sin categoría ni diagnóstico |

Ambas suites se ejecutan en PostgreSQL del CI y en el arnés local PGlite. No contienen datos de personas reales y revierten su transacción. Las pruebas preexistentes cubren también validación de fechas, zona horaria, idempotencia y restricciones. No se introducen nuevas migraciones en este candidato.

## Pendientes y límites

- Validar sesiones Supabase reales, UI autenticada, asignaciones y permisos revocados en staging separado; usar identidades sintéticas.
- Validar concurrencia real de declaración, asistencia, sustitución, retirada y revocación con sesiones independientes. La suite transaccional no demuestra ausencia de carreras.
- Medir latencia de consultas con datos representativos y revisar índices; no se ha medido capacidad de producción.
- La cobertura semanal usa el mínimo durante la hora y excluye declaraciones activas sin marca oficial; el panel actual conserva su semántica previa. Una sustitución programada no prueba presencia real.
- No usar declaraciones como diagnóstico, sanción automática ni prenómina. No se envían avisos externos ni se asignan guardias automáticamente.
- Completar las puertas de F06 y staging: restauración, aceptación de cliente, dispositivos y privacidad. No conectar servicios externos desde este bloque.

## Puerta de cierre técnico

1. Aprobar ambos jobs del CI del PR (domain y postgres), sin omitir tests.
2. Integrar a main únicamente con autorización y repetir CI.
3. Registrar SHA, ejecuciones y pendientes; entonces cerrar F07 para sandbox, no producción.
