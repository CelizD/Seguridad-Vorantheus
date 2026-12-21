# F20.05 — Auditoría integral, pruebas de seguridad y puerta de cierre

Estado: **cerrado técnicamente el 2026-12-21**, únicamente sandbox y datos ficticios. No autoriza piloto ni producción. No introduce migraciones ni amplía permisos efectivos.

## Evidencia precedente

- F20.01–F20.03 integradas; CI #388/#389, #391/#392 y #394 aprobados.
- F20.04: PR #99, CI #397 (postgres y domain aprobados, 143/143 pruebas y npm audit sin vulnerabilidades detectadas), squash en main `73f4c31d503da8527849bbdf4a6421247ae6c14d`. CI posterior #398 aprobado (domain y postgres).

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

Las pruebas SQL de contrato e integración se incorporan a ambos runners; las carreras se ejecutan con sesiones PostgreSQL independientes en CI. Las nuevas evidencias están acreditadas por CI #400 del PR y #401 de main.

## Límites y riesgos residuales

- Exclusivamente simulación administrativa: sin alertas reales, despacho, llamadas, auxilio, recomendaciones operativas ni ubicación en tiempo real. No certifica respuesta a emergencias ni seguridad física.
- Supresión de grupos pequeños no equivale a anonimización; las exportaciones ya entregadas no pueden revocarse. No añadir datos personales, contactos, víctimas, documentos sensibles ni texto libre.
- Cuatro escenarios concurrentes no prueban exhaustivamente todos los intercalados o carga. Antes de cualquier piloto revisar Auth/Data API reales, retención, manejo de descargas, cargas, permisos efectivos y obligaciones de privacidad. Sin usuarios ni datos reales hasta autorización separada.

## Acta de cierre formal (acreditada)

1. [PR #99](https://github.com/CelizD/Seguridad-Vorantheus/pull/99), CI #397 y #398 aprobados.
2. [PR #100](https://github.com/CelizD/Seguridad-Vorantheus/pull/100): [CI #400](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50913547810) aprobado; 143/143 tests, cero fallos y vulnerabilidades detectadas, typecheck, build, web, PWA y PostgreSQL. Logs acreditan contrato de 11 RPC, diez auxiliares, reversión/reintentos, privacidad, suspensión y cuatro carreras concurrentes. No hubo fallos que corregir.
3. Fusión autorizada a main: `173f373b2236b43ad8af5348fbb59c29e9ae203e`. [CI #401 main](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50913917955) aprobado en domain/postgres; logs vuelven a confirmar las pruebas específicas de F20.05.
4. Cierre técnico exclusivamente sandbox. Se mantienen los riesgos y restricciones anteriores. No autoriza producción, piloto, datos reales ni atención real de emergencias. Siguiente módulo: F21 — Prenómina.
