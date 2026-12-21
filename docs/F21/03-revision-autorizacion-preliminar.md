# F21.03 — Validación, revisión y autorización de prenómina exclusivamente preliminar

Estado: integrada (PR #103, CI #415/#416 aprobados), únicamente sandbox. Migración 090 tras 089. No autoriza pago, nómina fiscal, horas pagaderas, cálculo laboral o exportación.

## Flujo y contrato

- `create_prepayroll_revision(org,period,request)`: obtiene del servidor la proyección F21.02 en una única instantánea de sentencia, sin confiar en datos de totales enviados por el cliente. Conserva una versión inmutable por periodo; máximo 1000 filas (rechazo explícito al exceder, sin truncar); sin importes, GPS, nombres o motivos. Cada nueva revisión deja la previa como histórica.
- `get_prepayroll_revision(org,period)`: devuelve únicamente el estado de la última versión, folio, versión, conteos, creación y si la proyección sigue coincidiendo con la fuente actual. La autorización es histórica y preliminar, no garantía de que los datos vivos sigan iguales.
- `list_prepayroll_revision_rows(org,period,revision,after)`: consulta la proyección congelada de la versión actual, por cursor y máximo 51 filas. No es exportación auditada ni historial general (F21.04).
- `decide_prepayroll_revision(org,period,revision,decision,request)`: revisión independiente mediante `reviewed` o `rejected`; autorización `authorized_preliminary` por un administrador distinto del revisor, después de revisión positiva. El creador puede autorizar si no fue el revisor; el revisor debe seguir activo y autorizado. Dos identidades administrativas como mínimo. Un rechazo es terminal para esa versión; crear otra para corregir.
- Una revisión positiva o autorización requiere periodo transcurrido (límite UTC conservador: un día después de la fecha exclusiva), proyección no vacía, cero bloqueadores y coincidencia exacta con la proyección F21.02 actual. No se editan horas ni marcas. Estados confirmados, cancelados, sustituidos o ausencia declarada se pueden revisar si no tienen banderas pendientes/conflicto/sustitución; no significan aprobación de remuneración. Cruces nocturnos conservan la regla de F21.02.
- Cambios después de la decisión se muestran mediante `projection_current=false`; las decisiones no se reescriben ni son autorización de fuentes futuras. Para otros datos o una revisión rechazada, crear versión nueva. Reintentos de una misma solicitud y actor devuelven el mismo folio, sin duplicar auditoría; cambios de operación se rechazan.

## Seguridad y límites

Owner/admin activo, empresa activa, módulo opt-in, periodo propio no retirado. HR, Staff sin membresía válida, guardias y terceros no tienen acceso. Tablas privadas con RLS y sin grants directos; RPC con search_path vacío y grants mínimos. Bloqueo del periodo y contador transaccional de versiones fuerzan el aborto de snapshots repeatable read obsoletos; el bloqueo compartido del revisor revalida su membresía hasta el commit; auditoría atómica en la misma transacción. No se bloquean las fuentes operativas ni se congelan de forma global; la comparación refleja la proyección observada en la sentencia. Sin interfaz administrativa en este incremento de backend, sin datos reales ni integración externa. El límite de 1000 filas y la regla conservadora de cierre se deben validar con carga real antes de un piloto.

## Evidencia

`tests/sql/prepayroll_review.sql` en ambos runners, comprobación de catálogo, permisos, separación de funciones, reintentos, fallos de auditoría, faltantes, aislamiento, inmutabilidad y rechazo de proyección obsoleta. Se prueban las carreras de versión nueva contra autorización repeatable read y suspensión del revisor contra autorización. Concurrencia exhaustiva y privacidad histórica se completarán en F21.05. Cierre técnico de este incremento acreditado; no desplegar ni usar datos reales.
