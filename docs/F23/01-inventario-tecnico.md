# F23.01 — Inventario técnico integral

Fecha: 2026-12-27. Base congelada: [`5fd89d8a92128d67072c4fd046dbe450c523930e`](https://github.com/CelizD/Seguridad-Vorantheus/commit/5fd89d8a92128d67072c4fd046dbe450c523930e). Inventario de archivos rastreados en Git, no certificación de funcionalidad ni de infraestructura. El [CI #463 de main](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/52164112149) terminó con domain y postgres en success. No se usan datos reales, no se ejecutan migraciones remotas ni se configura un despliegue.

## Línea base

| Artefacto | Cantidad |
| --- | ---: |
| Archivos rastreados | 728 |
| Archivos page.tsx | 89 |
| Archivos route.ts | 21 |
| Archivos actions.ts | 46 |
| Migraciones SQL | 97 |
| Archivos de pruebas Node | 38 |
| Archivos SQL de pruebas (incluye fixtures y bootstrap) | 143 |
| Módulos del roadmap | 32 |

Conteo por rutas y extensiones, no por casos de prueba, RPC ni número de funcionalidades. La lista completa de superficies, migraciones, pruebas e infraestructura está en [inventario.json](inventario.json). Cada módulo remite a documentación y pruebas SQL concretas; las asociaciones son orientativas y no exclusivas (por ejemplo, QR y rondines comparten migraciones). Los archivos de dominio y las acciones provienen del árbol Git, no de un análisis semántico ni de cobertura de código.

## Matriz de módulos

| ID | Módulo | Fase | Evidencia de superficie (ejemplo) | Alcance identificado | Primera prueba SQL de referencia |
| --- | --- | --- | --- | --- | --- |
| 01 | Gestión multiempresa | F01 | [archivo](../../src/app/account/admin/client-access/page.tsx) | Interfaz localizada | [SQL](../../tests/sql/isolation.sql) |
| 02 | Personal y credenciales | F02 | [archivo](../../src/app/account/personnel/card/page.tsx) | Interfaz localizada | [SQL](../../tests/sql/personnel.sql) |
| 03 | Asistencia y turnos | F02 | [archivo](../../src/app/account/shifts/absences/page.tsx) | Interfaz localizada | [SQL](../../tests/sql/attendance.sql) |
| 04 | Cobertura | F07 | [archivo](../../src/app/account/monitoring/coverage/calendar/page.tsx) | Interfaz localizada | [SQL](../../tests/sql/coverage.sql) |
| 05 | Equipo y activos | F08 | [archivo](../../src/app/account/equipment/custody/page.tsx) | Interfaz localizada | [SQL](../../tests/sql/equipment_catalog.sql) |
| 06 | Rondines digitales | F03 | [archivo](../../src/app/account/patrols/history/page.tsx) | Interfaz localizada | [SQL](../../tests/sql/patrol_configuration.sql) |
| 07 | Bitácora y consignas | F04 | [archivo](../../src/app/account/instructions/[id]/page.tsx) | Interfaz localizada | [SQL](../../tests/sql/instructions.sql) |
| 08 | Entrega y recepción | F05 | [archivo](../../src/app/account/handovers/page.tsx) | Interfaz localizada | [SQL](../../tests/sql/handovers.sql) |
| 09 | Supervisiones | F09 | [archivo](../../src/app/account/supervisions/findings/detail/page.tsx) | Interfaz localizada | [SQL](../../tests/sql/supervision_records.sql) |
| 10 | Formularios configurables | F10 | [archivo](../../src/app/account/forms/distribution/page.tsx) | Interfaz localizada | [SQL](../../tests/sql/form_templates.sql) |
| 11 | Visitantes manuales | F04 | [archivo](../../src/app/account/visitors/page.tsx) | Interfaz localizada | [SQL](../../tests/sql/visitors.sql) |
| 12 | Prerregistro de visitantes | F11 | [archivo](../../src/app/account/visitors/preregistration/invitations/page.tsx) | Interfaz localizada | [SQL](../../tests/sql/visitor_preregistration.sql) |
| 13 | Vehículos | F12 | [archivo](../../src/app/account/vehicles/page.tsx) | Interfaz localizada | [SQL](../../tests/sql/vehicle_catalog.sql) |
| 14 | Activos y mercancías | F18 | [archivo](../../src/app/account/goods/authorizations/page.tsx) | Interfaz localizada | [SQL](../../tests/sql/goods_catalog.sql) |
| 15 | Paquetería | F19 | [archivo](../../src/app/account/parcels/custody/page.tsx) | Interfaz localizada | [SQL](../../tests/sql/parcel_receiving_points.sql) |
| 16 | Centro de monitoreo | F06 | [archivo](../../src/app/account/monitoring/locations/page.tsx) | Localización puntual | [SQL](../../tests/sql/monitoring.sql) |
| 17 | Incidentes | F04 | [archivo](../../src/app/account/incidents/page.tsx) | Interfaz localizada | [SQL](../../tests/sql/incidents.sql) |
| 18 | Pánico | F13 | [archivo](../../src/app/account/panic-drills/page.tsx) | Solo simulación | [SQL](../../tests/sql/panic_drills.sql) |
| 19 | Emergencias | F20 | [archivo](../../src/app/account/emergencies/coordination/page.tsx) | Solo simulación | [SQL](../../tests/sql/emergency_coordination_points.sql) |
| 20 | Comunicación | F14 | [archivo](../../src/app/account/communication/history/page.tsx) | Interfaz localizada | [SQL](../../tests/sql/communication_channels.sql) |
| 21 | Evidencias y privacidad | F03/F05 | [archivo](../../src/app/api/guard/handover-photo/route.ts) | Capacidad transversal | [SQL](../../tests/sql/patrol_evidence.sql) |
| 22 | PDF de rondín y maestro | F03/F05 | [archivo](../../src/app/account/handovers/master.tsx) | Capacidad transversal | [SQL](../../tests/sql/patrol_evidence.sql) |
| 23 | Automatización | F15 | [archivo](../../src/app/account/automation/history/page.tsx) | Solo simulación | [SQL](../../tests/sql/automation_rules.sql) |
| 24 | Integraciones / QSS | F16 | [archivo](../../src/app/account/integrations/history/page.tsx) | Sin conexión externa | [SQL](../../tests/sql/integration_drafts.sql) |
| 25 | PWA y modo sin conexión | F02/F03 | [archivo](../../src/app/guard/page.tsx) | Capacidad transversal | [SQL](../../tests/sql/guard_queue.sql) |
| 26 | Portal cliente | F06 | [archivo](../../src/app/account/admin/client-access/page.tsx) | Interfaz localizada | [SQL](../../tests/sql/client_portal.sql) |
| 27 | Indicadores | F17 | [archivo](../../src/app/account/indicators/page.tsx) | Interfaz localizada | [SQL](../../tests/sql/indicator_definitions.sql) |
| 28 | Prenómina | F21 | Sin superficie dedicada localizada | Backend preliminar | [SQL](../../tests/sql/prepayroll_periods.sql) |
| 29 | Administración comercial | F22 | Sin superficie dedicada localizada | Backend no vinculante | [SQL](../../tests/sql/commercial_service_references.sql) |
| 30 | Staff y auditoría | F01 | [archivo](../../src/app/account/audit/page.tsx) | Interfaz localizada | [SQL](../../tests/sql/staff_audit.sql) |
| 31 | Configuración empresarial | F01 | [archivo](../../src/app/account/admin/client-access/page.tsx) | Roles fijos | [SQL](../../tests/sql/identity.sql) |
| 32 | Generador QR | F03 | [archivo](../../src/app/account/patrols/print/page.tsx) | Interfaz localizada | [SQL](../../tests/sql/patrol_configuration.sql) |

**Interpretación:** interfaz localizada significa que hay archivos de página/acción relacionados; no demuestra que el usuario pueda completar un flujo. Capacidad transversal significa que el componente se comparte con otros módulos. Las pruebas listadas existen y el CI general pasó; la efectividad de cada prueba, rutas bajo roles, permisos y cobertura se verificarán en las siguientes subfases.

## Inventario de tecnología y operación

- Next.js 16.5.3, React 19.3.1, Node.js >=22 (CI 22), TypeScript 5.9.3, Supabase SSR 0.12.7 y cliente 2.120.1; versiones declaradas en [package.json](../../package.json) al commit base, no verificación de instalaciones remotas.
- PostgreSQL 16 en CI: [migraciones](../../supabase/migrations), [runner](../../scripts/test-db.sh) y [runner local PGlite](../../scripts/test-db-local.mjs); 97 archivos de migración, numeración 001–097. Las 143 pruebas/fixtures SQL no equivalen a 143 casos ejecutados.
- Superficies: panel /account, PWA /guard, portal /client, Staff /staff y autenticación; 21 handlers de Next (incluye la impresión QR fuera de /api). No representan la totalidad de las RPC de Postgres.
- Almacenamiento y offline: [service worker](../../public/guard-sw.js), [manifiesto](../../public/guard-assets/manifest.webmanifest), colas de asistencia y rondines, fotos y PDF; revisar almacenamiento, retención, revocación y recuperación en F23.02–F23.05.
- CI: [workflow](../../.github/workflows/ci.yml) con npm ci, auditoría de dependencias de producción (umbral high), pruebas Node, tipos, build, smoke web, PWA Chromium y runner de PostgreSQL 16. La revisión no sustituye auditoría de seguridad ni certificación de producción.
- Staging: [preparación](../STAGING/01-preparacion.md), [conexión manual](../STAGING/02-conexion-manual.md), [preflight](../../scripts/staging-preflight.mjs), [config Vercel](../../vercel.json). Su existencia no demuestra un entorno desplegado, identidad real, restauración probada ni conectividad.
- Repositorio: main en commit citado, sin PR abiertos al consultar; las ramas históricas permanecen. Un squash hace que el SHA de la rama histórica no coincida con el commit fusionado; no se deduce trabajo faltante únicamente de esa diferencia.

## Brechas y recorrido de auditoría

| ID | Observación | Próxima verificación |
| --- | --- | --- |
| B01 | F21 y F22: cierre backend/sandbox; no se localizaron páginas, acciones o handlers dedicados a prenómina/comercial. | F23.02: diseñar y validar UI, navegación, exportación y alcance por roles; F23.03: integración con RPC. |
| B02 | Pánico y emergencias únicamente simulados; automatización sin efectos reales; QSS sin intercambio real. | F23.02–F23.04: comprobar etiquetas, límites y ausencia de efectos externos. Activación real queda fuera de alcance sin autorización. |
| B03 | GPS puntual, OCR INE, detección de placas, geocercas y roles personalizados: las ampliaciones del roadmap no se certifican por la existencia de pantallas. | F23.02 y F23.03: confirmar alcance con pruebas o registrar faltantes. |
| B04 | Inventario no comprueba RLS, grants, aislamiento, sesiones, almacenamiento ni permisos efectivos de Data API real. | F23.04: revisión y pruebas negativas por actor/empresa, incluidos archivos y exportaciones. |
| B05 | No se acredita staging/piloto, respaldos, restauración, monitoreo, rendimiento ni operación real con esta inspección. | F23.05: verificar configuración y recuperación con entorno autorizado y desechable. |
| B06 | Ausencia de análisis semántico, cobertura de pruebas y revisión de dependencias/obsolescencia. | F23.03/F23.06: revisar dominio, SQL, dependencias y deuda; documentar severidad y evidencia. |
| B07 | No se han acreditado los criterios de piloto ni se ha obtenido autorización de datos reales. | F23.07: matriz de aceptación y decisión explícita de salida; no prometer producción. |

## Control de integridad

`node --test tests/f23-inventory.test.mjs` verifica los 32 IDs, consistencia de los conteos de catálogo, secuencia de migraciones y existencia de las referencias. Se ejecuta también por `npm test` en CI. No calcula cobertura de funcionalidades ni impide agregar archivos nuevos; el snapshot conserva la línea base y debe actualizarse deliberadamente si se retiran referencias.

## Acta de integración F23.01 — 2026-12-27

PR [#113](https://github.com/CelizD/Seguridad-Vorantheus/pull/113), cabeza `f7d9f7a3b9ab4368035ae6043cf7a0177d7c13b2`. CI [#464](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/52164764209) y [#465](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/52164783432): domain y postgres aprobados. Fusión squash `03fd02387d052861fcb5d192efdcdcb30ae0b734`, CI [#466](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/52166174307): ambos jobs aprobados. Vercel notificó límite de despliegues; no es evidencia de despliegue ni se alteró su configuración. F23.01 cerrada como inventario estático; F23 completa y las brechas de piloto/producción permanecen abiertas.
