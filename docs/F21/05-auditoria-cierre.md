# F21.05 — Auditoría integral y puerta de cierre técnico de prenómina

Estado: candidato de cierre en sandbox, pendiente de CI y revisión. Migración 092 después de 091; no cambia los permisos efectivos ni habilita pagos, cálculo salarial/fiscal, horas pagaderas, producción o datos reales.

## Evidencia previa
- F21.01–F21.02: CI #403/#404 y #407/#408/#409.
- F21.03: PR #103 integrado, CI #415/#416 y main #417 aprobados.
- F21.04: PR #104 integrado, CI #421/#422 aprobados. Pruebas de exportación concurrente con versión nueva en repeatable read, suspensión y deshabilitación del módulo.

## Matriz de aceptación
| Control | Evidencia |
| --- | --- |
| Módulo opt-in, periodos, superposición, retiro, roles y auditoría | tests/sql/prepayroll_periods.sql |
| Consolidación sin manipular asistencia, fechas, faltantes, paginación y privacidad | tests/sql/prepayroll_consolidation.sql |
| Versión inmutable, reintentos, revisión independiente, autorización y fuente cambiada | tests/sql/prepayroll_review.sql |
| Historial, privacidad por trabajadores distintos, proyección actual/histórica, exportación auditada | tests/sql/prepayroll_history.sql |
| 11 RPC públicas, 11 auxiliares privados, search_path, grants, RLS, triggers, constraints y FKs | tests/sql/f21_contract.sql |
| Integración del ciclo, defensa de INSERT, bloqueo de exportación obsoleta, más de 1000 filas, rechazo, retiro, módulo off y fuentes sin alteración | tests/sql/f21_integral.sql |
| Seis carreras: versión/autorizar, suspensión/revisor, versión/exportar, suspensión/exportar, exportar/desactivar y retiro/exportar | scripts/test-db-f21-review-concurrency.sh |
| Regresión dominio, compilación, dependencias, navegador y DB | CI habitual |

## Hardening 092
- Constraints finitos para creación y coincidencia de blocker_count con la proyección; los campos de bloqueo ausentes, nulos o de tipo erróneo bloquean por defecto.
- La exportación utiliza la misma observación de fuente para validar y devolver el informe; no hace una segunda comparación en otra instantánea. Mantiene SQLSTATE 54000 para límite y 40001 para cambio.
- Contrato de FK: exige organización y tabla padre correctas, no simplemente cualquier FK.
- Trigger de inserción como defensa en profundidad: actor autenticado, pertenencia vigente, versión propia y actual, periodo activo, secuencia, revisión independiente y cronología. No sustituye las comprobaciones de fuente, locks, idempotencia y auditoría del RPC; DBA privilegiado no es un límite de seguridad.
- get_prepayroll_revision conserva projection_current y ahora indica source_status: current, changed o limit_exceeded. No trunca la fuente ni permite aprobar/exportar si se supera el límite.
- Pruebas integradas en ambos runners; escenarios de sesiones separadas en PostgreSQL real de CI.

## Puerta de cierre
1. Confirmar SHA y aprobación domain/postgres del PR, incluidos mensajes explícitos de las suites de contrato, integral y carreras.
2. Revisar diferencias y fusionar solo con el SHA validado; corroborar CI de main.
3. Registrar acta con PR, CI, commit exacto y riesgos; **no declarar cerrado el volumen hasta completar esa evidencia**.

## Riesgos residuales
Cierre técnico exclusivamente backend/sandbox; sin UI ni endpoint de descarga, Auth/Data API real, piloto, rendimiento/retención/privacidad legal o cálculo nómina. Cota de 1000 filas y umbral de cinco trabajadores provisionales; supresión no equivale a anonimización. Fuentes operativas no quedan congeladas globalmente: vigencia significa proyección observada al comparar en la transacción y puede cambiar después. Las copias de exportación entregadas no se pueden retirar. Pruebas concurrentes de casos específicos no prueban todos los intercalados. Validar dispositivos, backups, carga y roles con datos ficticios de staging antes de piloto.
