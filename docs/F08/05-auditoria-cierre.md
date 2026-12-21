# F08.05 — Auditoría integral y puerta de cierre de F08

Estado: F08 cerrada técnicamente para sandbox. No autoriza piloto ni producción.

F08.04: [PR #37](https://github.com/CelizD/Seguridad-Vorantheus/pull/37), [CI #154](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50737735788), [CI #155](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50737746784) y [CI #156 main](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50737938683) aprobados. Commit integrado `f788e51add947364d2ccb0c6da8609cbe8e4a110`.

## Matriz de aceptación

| Caso | Evidencias automatizadas |
| --- | --- |
| Mínimo privilegio | f08_contract.sql: cuatro tablas privadas con RLS, ningún grant directo de tabla/columna, 16 RPC solo authenticated y SECURITY DEFINER/search_path vacío, cinco helpers internos revocados, índices únicos parciales de exclusividad |
| Ciclo completo de un equipo | f08_integral.sql: registro, entrega, pérdida, recuperación dañada, devolución, mantenimiento, disponibilidad y baja definitiva con historia y ocho eventos de auditoría |
| Acceso y revocación | matriz dueño, administrador, supervisor asignado, guardia, monitor, dueño ajeno y cliente con portal válido; suspensión del administrador; suites F08.01–F08.04 validan módulo desactivado y revocación de sitio |
| Integridad | suites de cada incremento: idempotencia, UUID reutilizado con datos distintos, códigos únicos, bloqueo de entregas, devoluciones, reparación y baja según estado |
| Concurrencia real de SQL | scripts/test-db-concurrency.sh: tres carreras de dos sesiones PostgreSQL independientes (entrega vs mantenimiento, reporte vs devolución y reporte vs finalización de mantenimiento); se observa espera real de bloqueo y se exige el rechazo 55000 y la integridad posterior |
| Privacidad | audit details contiene únicamente IDs operativos y no condiciones, nombres o categorías; el cliente no obtiene acceso al catálogo |

Las pruebas SQL transaccionales se incorporan a PostgreSQL y PGlite. El test concurrente se ejecuta exclusivamente al final del arnés PostgreSQL desechable, no en PGlite, y deja fixtures ficticios en esa base. No ejecutar el arnés en un proyecto Supabase real. El CI web verifica rutas protegidas sin configuración, no una sesión Auth real.

## Pendientes antes de piloto

- Repetir pruebas con Auth real, revocaciones, UI autenticada, datos ficticios y usuarios de distintas organizaciones en staging aislado.
- Probar concurrencia adicional (revocación simultánea, distintos operadores, múltiples activos), carga, latencia y restauración. La suite de tres carreras no acredita ausencia de toda condición de carrera.
- Definir aceptación de custodia por el guardia, traslados entre instalaciones, baja contable por pérdida definitiva, planificación de mantenimiento e integración QSS si se priorizan. Ninguno se declara implementado.
- Los estados son administrativos, no certificaciones físicas ni determinaciones de responsabilidad; no usar datos reales sin autorización y revisión de privacidad.

## Puerta de cierre
1. CI íntegro de F08.05 (domain + postgres, incluido script concurrente).
2. Fusión autorizada y CI completo posterior en main.
3. Registrar SHA y ejecuciones, conservar riesgos pendientes y cerrar F08 exclusivamente para sandbox.

## Acta de cierre

- [PR #38](https://github.com/CelizD/Seguridad-Vorantheus/pull/38) fusionado a main: `bb05530607d00d5722be2d71c23e3bf79b9b7a1f`.
- [CI #159 push](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50738353328), [CI #160 PR](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50738357276) y [CI #161 main](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50738524995): domain y postgres aprobados, incluidas las tres carreras independientes.
- CI #157/#158 fallaron por instalación del cliente PostgreSQL y una prueba F07 dependiente del minuto de ejecución. Se corrigió el arnés (runner Ubuntu 24.04, cliente disponible, turno relativo al reloj real), sin relajar las reglas operativas.
- Puerta de cierre cumplida; se mantienen todos los pendientes de piloto y producción.
