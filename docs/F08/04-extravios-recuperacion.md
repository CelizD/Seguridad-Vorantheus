# F08.04 — Extravíos, recuperación y bloqueo administrativo

Migración 032; candidato técnico para sandbox. F08.03 integrada mediante PR #36; CI #151, #152 y [#153 de main](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50737502776) aprobados.

- Reporte de equipo no localizado: extravío o posible robo sin confirmar. No determina responsabilidad ni constituye denuncia, investigación o certificación. Un reporte abierto como máximo por equipo activo.
- Mientras el reporte esté abierto el equipo tiene estado administrativo no localizado; se bloquean entregas, devoluciones, apertura/cierre de mantenimiento y baja. Las custodias y mantenimientos preexistentes permanecen abiertos e intactos.
- Al recuperar, el responsable debe verificar físicamente y registrar condición observada. No se inventa devolución ni se cierra mantenimiento automáticamente. Si queda dañado sin custodia o mantenimiento, mantiene el bloqueo para nuevas entregas hasta registrar mantenimiento con resultado no dañado.
- Dueño y administrador reportan y registran recuperación; supervisor consulta únicamente instalaciones asignadas. No hay acceso para guardia o cliente. Historial paginado por equipo, RLS, RPC con search_path vacío y auditoría sin categoría ni condición.
- Reportes idempotentes mediante UUID; recuperación repetida con igual condición no duplica auditoría ni cambia historial. Todas las mutaciones bloquean la misma fila de equipo para preservar invariantes.
- No se incluye baja contable por pérdida definitiva, sanciones, detección de robos, geolocalización, alertas externas, integración policial ni indemnización. Un extravío sin recuperación permanece bloqueado para revisión.

## Validación
tests/sql/equipment_losses.sql: reporte y recuperación en custodia y mantenimiento, daño, bloqueo de entrega/baja, reenvíos, aislamiento, roles, revocación, módulo desactivado, RLS y auditoría. Se integra a PostgreSQL CI, arnés local y smoke web. Pendientes pruebas con conexiones independientes y staging real. No se despliega.

Integrada por PR #37; CI #154, #155 y [#156 de main](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50737938683) aprobados.
