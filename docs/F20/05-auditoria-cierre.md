# F20.05 — Auditoría integral, pruebas de seguridad y puerta de cierre

Estado: **en validación**; únicamente sandbox y datos ficticios. No constituye acta de cierre ni autorización de piloto o producción. No introduce migraciones ni amplía permisos efectivos.

## Evidencia precedente

- F20.01–F20.03 integradas; CI #388/#389, #391/#392 y #394 aprobados.
- F20.04: PR #99, CI #397 (postgres y domain aprobados, 143/143 pruebas y npm audit sin vulnerabilidades detectadas), squash en main `73f4c31d503da8527849bbdf4a6421247ae6c14d`. CI posterior #398 pendiente de acreditación al preparar esta matriz.

## Matriz de aceptación

| Control | Evidencia ejecutable |
| --- | --- |
| Módulo opt-in, puestos y alcance administrativo | tests/sql/emergency_coordination_points.sql |
| Evento inmutable ficticio, documentación estructurada, turno propio e idempotencia | tests/sql/emergency_simulated_events.sql |
| Revisión/cierre, versiones, atribución y alcance | tests/sql/emergency_simulation_coordination.sql |
| Ventanas UTC, minimización, umbral, historial y exportación auditada | tests/sql/emergency_simulation_history.sql |
| 11 RPC públicas, 10 funciones privadas, RLS, grants, índices, triggers, FKs e invariante de simulación | tests/sql/f20_contract.sql |
| Fallo de auditoría con reversión de registro, revisión, cierre y exportación; reintentos, privacidad, suspensión y atribución | tests/sql/f20_integral.sql |
| Revisiones y cierres competidores; suspensión antes de exportar; exportación antes de deshabilitar módulo | scripts/test-db-f20-concurrency.sh, tests/sql/f20_concurrency_fixture.sql |
| Regresión del dominio, compilación, dependencias y base de datos | CI habitual (domain y postgres) |

Las pruebas SQL de contrato e integración se incorporan a ambos runners; las carreras se ejecutan con sesiones PostgreSQL independientes en CI. Las nuevas evidencias siguen pendientes de ejecución satisfactoria.

## Límites y riesgos residuales

- Exclusivamente simulación administrativa: sin alertas reales, despacho, llamadas, auxilio, recomendaciones operativas ni ubicación en tiempo real. No certifica respuesta a emergencias ni seguridad física.
- Supresión de grupos pequeños no equivale a anonimización; las exportaciones ya entregadas no pueden revocarse. No añadir datos personales, contactos, víctimas, documentos sensibles ni texto libre.
- Cuatro escenarios concurrentes no prueban exhaustivamente todos los intercalados o carga. Antes de cualquier piloto revisar Auth/Data API reales, retención, manejo de descargas, cargas, permisos efectivos y obligaciones de privacidad. Sin usuarios ni datos reales hasta autorización separada.

## Puerta de cierre

1. CI completo del PR F20.05 aprobado, incluidas las nuevas pruebas; corregir cualquier fallo antes de fusionar.
2. Fusión autorizada a main y CI posterior aprobado.
3. Acta de cierre técnico sandbox con PR, SHA, ejecuciones verificadas y límites residuales. Hasta entonces F20 permanece abierta. No autoriza producción ni emergencias reales.
