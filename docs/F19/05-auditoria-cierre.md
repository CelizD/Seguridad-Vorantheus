# F19.05 — Auditoría integral, pruebas de seguridad y puerta de cierre formal
Estado: cerrado técnicamente el 2026-12-21, exclusivamente sandbox. No se autoriza piloto ni producción.

F19.04 integrada mediante [PR #94](https://github.com/CelizD/Seguridad-Vorantheus/pull/94), [CI #380](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50901183335) aprobado (135/135 pruebas de dominio, npm audit sin vulnerabilidades detectadas, typecheck, build, web, PWA y PostgreSQL). Fusión `d07d4063658a2cf063ec058b7414da8f1e525527`; [CI #381 main](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50901627000) aprobado. CI #383 de F19.05 detectó un delimitador SQL incompleto en la nueva prueba de contrato; corregido y acreditado por CI #385.

| Control | Evidencia automatizada acreditada |
| --- | --- |
| Contrato SQL | f19_contract.sql: 14 RPC públicas con SECURITY DEFINER, search_path vacío, volatilidad y grants; 10 helpers privados; RLS y sin acceso directo a tablas privadas/fuentes; opt-in, triggers, siete índices y FKs de ámbito. |
| F19.01 | parcel_receiving_points.sql: módulo opt-in, aislamiento y permisos, idempotencia, retiro versionado y auditoría. |
| F19.02 | parcel_receipts.sql: turno confirmado propio, puesto activo, idempotencia, documentación mínima, inmutabilidad y reversión ante fallo de auditoría. |
| F19.03 | parcel_custody.sql: autorización administrativa exacta por puesto/recibo, vigencia, revocación, consumo único, reintento, reversión y proyecciones mínimas. |
| F19.04 | parcel_history.sql: eventos independientes 7/30 días UTC, paginación, supresión de 1–4, cero explícito, exportación auditada, aislamiento. |
| F19.05 integral | f19_integral.sql: fallo de auditoría sintético en recepción, autorización, entrega y exportación; reintento y cardinalidad; historial minimizado, umbral, administrador suspendido y trazabilidad. |
| Concurrencia | test-db-f19-concurrency.sh: dos operadores compiten por el mismo permiso; revocación previa a entrega; suspensión previa a exportación; exportación previa a deshabilitación del módulo. Espera por bloqueo observada, base desechable y actores sintéticos. |
| HTTP | Smoke web F19.04: origen ajeno, parámetros duplicados/extra, ventana inválida, cross-site, GET denegado, no-store y ausencia de archivo en error. |
| Regresión | CI domain/postgres: npm audit, tests, typecheck, build, web, PWA y SQL de fases anteriores e integral/concurrente. |

## Riesgos residuales y restricciones
- Recepción y entrega son observaciones, no prueba de custodia física, identidad o propiedad; el permiso no sustituye verificación presencial. No almacenar datos personales en códigos de destino o folios libres; no se capturan fotos, firmas, documentos completos ni datos de destinatarios deliberadamente.
- UUID de recibo correlacionable en historial; supresión de grupos pequeños no garantiza anonimización ni impide inferencias entre ventanas u otras fuentes. Exportación no representa inventario ni reconstruye estados históricos.
- Exportación audita emisión por el servidor, no recepción efectiva. Copias descargadas no son revocables remotamente. Retención, minimización operativa y gestión de copias quedan sujetas a revisión.
- Cuatro intercalaciones concretas no garantizan ausencia de todas las carreras o resistencia bajo carga. No se modifican migraciones 080–083 ni se habilita conexión externa.
- Antes de piloto: validar Supabase Auth/Data API y revocación reales, navegador autenticado y descarga autorizada, retención, monitoreo, recuperación, procedimiento humano y carga/abuso. Requiere autorización independiente.

## Acta de cierre formal (acreditada)
1. [PR #94](https://github.com/CelizD/Seguridad-Vorantheus/pull/94), CI #380/#381 aprobados.
2. [PR #95](https://github.com/CelizD/Seguridad-Vorantheus/pull/95): CI #383 falló por delimitador de prueba SQL; corregido en commit `d34987a4558a5b4d54a1ad33ee76a7dc3fca6c1c`. [CI #385](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50902630934) aprobado: 135/135 tests, cero vulnerabilidades detectadas, typecheck, build, web, PWA y PostgreSQL. Logs acreditan 14 RPC, diez helpers, reversión de cuatro etapas, privacidad y suspensión, y cuatro carreras concurrentes.
3. Fusión autorizada a main: `cd17f02a372d029821c165ebb6f2b4ba59d8e022`. [CI #386 main](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50903038733) aprobado en domain/postgres.
4. Cierre técnico exclusivamente sandbox, sin autorización de piloto, producción o datos reales. Se mantienen los riesgos residuales y restricciones. Siguiente módulo: F20 — Emergencias.
