# F07.05 — Auditoría integral y puerta de cierre de cobertura

**Estado: F07 cerrada técnicamente para sandbox.** F07.01–F07.05 integradas; [PR #33](https://github.com/CelizD/Seguridad-Vorantheus/pull/33), [CI #139 (push)](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50732555930), [CI #140 (PR)](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50732564986) y [CI #141 (main)](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50734056746) completados con domain y postgres aprobados. Commit integrado `01861bdba58d803d79acffcd90de6e395482e0a9`. No autoriza piloto ni producción.

## Matriz de aceptación automatizada

| Caso | Evidencia acreditada por CI #140 y #141 |
| --- | --- |
| RLS y privilegios | f07_contract.sql: 4 tablas privadas con RLS, 12 RPC con SECURITY DEFINER/search_path vacío, 4 helpers sin acceso directo |
| Cobertura actual y semanal | coverage.sql, coverage_forecast.sql, f07_integral.sql: metas, regla semanal, mínimo de personal y faltantes; la proyección no acredita asistencia |
| Ausencia y asistencia oficial | shift_absences.sql, f07_integral.sql: declaración no fabrica una marca; llegada posterior genera conflicto y restaura elegibilidad de proyección |
| Sustitución | shift_substitutions.sql, f07_integral.sql: solicitud, aprobación, reemplazo y nuevo faltante si el reemplazo tiene ausencia activa |
| Acceso y revocación | f07_integral.sql: dueño, dueño ajeno, guardias, supervisor y monitor; revocación del sitio y deshabilitación del módulo |
| Privacidad y trazabilidad | f07_integral.sql: cantidad exacta de eventos oficiales y auditoría de declaraciones sin categoría ni diagnóstico |

Ambas suites se ejecutaron en PostgreSQL del CI; también están incorporadas al arnés local PGlite (sin una ejecución independiente acreditada en esta acta). No contienen datos de personas reales y revierten su transacción. Las pruebas preexistentes cubren también validación de fechas, zona horaria, idempotencia y restricciones. No se introducen nuevas migraciones en este candidato.

## Pendientes y límites

- Validar sesiones Supabase reales, UI autenticada, asignaciones y permisos revocados en staging separado; usar identidades sintéticas.
- Validar concurrencia real de declaración, asistencia, sustitución, retirada y revocación con sesiones independientes. La suite transaccional no demuestra ausencia de carreras.
- Medir latencia de consultas con datos representativos y revisar índices; no se ha medido capacidad de producción.
- La cobertura semanal usa el mínimo durante la hora y excluye declaraciones activas sin marca oficial; el panel actual conserva su semántica previa. Una sustitución programada no prueba presencia real.
- No usar declaraciones como diagnóstico, sanción automática ni prenómina. No se envían avisos externos ni se asignan guardias automáticamente.
- Completar las puertas de F06 y staging: restauración, aceptación de cliente, dispositivos y privacidad. No conectar servicios externos desde este bloque.

## Puerta de cierre técnico

1. ✅ Ambos jobs del CI del PR aprobados (#140).
2. ✅ Integración autorizada a main; ambos jobs posteriores aprobados (#141).
3. ✅ SHA, ejecuciones y pendientes registrados en esta acta. Cierre exclusivamente para sandbox.
