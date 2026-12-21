# F08.03 — Mantenimiento y disponibilidad administrativa

Migración 031, candidato sandbox. Depende de F08.02.

- Mantenimiento preventivo/correctivo por equipo, una orden abierta como máximo. No se abre sobre un equipo dado de baja o en custodia. Se bloquean entregas y bajas mientras esté abierto.
- Al cerrar se registra la condición observada (bueno, desgastado o dañado); si queda dañado, permanece bloqueado para entregas. También se bloquean nuevas entregas tras una devolución dañada. Un resultado posterior no dañado permite una nueva entrega administrativa.
- El estado se calcula con historial de custodia y mantenimiento: baja, mantenimiento, custodia, bloqueo por daño o sin bloqueo administrativo. No equivale a inspección ni certificación de aptitud física.
- Dueño y administrador abren/cierran; supervisor consulta solo instalaciones asignadas. Bloqueo de fila de equipo para serializar entrega, devolución, mantenimiento y baja. Índice parcial restringe una orden abierta.
- Apertura por UUID idempotente; reenvío exacto conserva identidad. Resultado de cierre no se sobrescribe. Auditoría por IDs sin copiar datos personales ni diagnósticos.
- Panel de mantenimiento e historial paginado desde el catálogo o custodia. La PWA de guardia y cliente no acceden al módulo.
- El alcance no incluye proveedores, costos, inventario de refacciones, pérdida de equipo, mantenimiento programado automático ni integración QSS.

## Pruebas
tests/sql/equipment_maintenance.sql verifica estados, daño y recuperación, bloqueo de entrega y baja, idempotencia, aislamiento, revocación, RLS, RPC y auditoría. Se incorpora a ambos arneses SQL y al smoke web. La validación concurrente con sesiones reales y staging sigue pendiente. No se aplica a una base real ni se despliega.

Integrada mediante PR #36, CI #151, #152 y #153 aprobados.
