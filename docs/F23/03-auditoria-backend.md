# F23.03 — Auditoría integral de backend, contratos y persistencia

Base auditada: [`d4f870bf804c324a09b242609b4dbe45f522effe`](https://github.com/CelizD/Seguridad-Vorantheus/commit/d4f870bf804c324a09b242609b4dbe45f522effe). Fecha: 2026-12-27. Inspección estática de migraciones 001–097, llamadas RPC literales de src y scripts de administración, helpers de identidad, contexto, SQL de verificación y runners. [Catálogo de contratos](03-contratos-backend.json): referencias a declaración SQL, firma esperada, rol ejecutor previsto y archivos llamadores. No se extraen credenciales ni registros; ningún proyecto Supabase real se conecta.

## Línea base y alcance

| Evidencia | Cantidad |
| --- | ---: |
| Migraciones SQL | 97 |
| Tablas declaradas del aplicativo (public y sv_private) | 97 |
| Nombres de función public declarados y firmas catalogadas | 286 |
| Nombres de función sv_private declarados (incluye auxiliares/triggers) | 188 |
| RPC distintos referenciados literalmente en código | 251 |
| Archivos SQL de prueba no fixture | 120 |
| Fixtures de carreras y scripts PostgreSQL de concurrencia | 23 + 23 |

No son conteos de peticiones ni de casos de prueba. El catálogo se construyó de declaraciones en archivos, no de una DB desplegada; `list_work_shifts` se elimina y recrea en 007. Dos funciones históricas permanecen sin permiso de ejecución para los roles de aplicación; tres RPC de aprovisionamiento tienen rol service_role. Funciones privadas no equivalen a una superficie expuesta. Comparar firma/privilegios reales requiere ejecutar el verificador en un entorno autorizado.

## Arquitectura y contratos

| Área | Evidencia / contrato | Alcance y limitación |
| --- | --- | --- |
| Identidad y contexto | src/lib/config.ts, supabase.ts, context.ts, src/app/actions.ts | Supabase Auth confirma identidad; las consultas usan token del usuario y RLS; cookie selecciona contexto, no sustituye pertenencia. Validar Auth/Data API real en F23.04/05. |
| Tenancy y estructura | 001–003, tests/sql/isolation.sql, identity.sql, staff_audit.sql | Roles fijos, FKs compuestas y auditoría. Revisar todas las mutaciones y accesos directos, no sólo UI. |
| Operación y offline | 004–020, tests/sql/attendance_sync.sql, patrol_sync.sql y f05_integral.sql | Turnos, recibos e idempotencia, evidencias, relevos: prueba de estados, reintentos y carreras; aún no prueba todos los órdenes ni dispositivos. |
| Operación extendida | 021–056, contratos F07–F13 | Monitoreo, cobertura, equipo, supervisión, formularios, visitantes, vehículos, pánico simulado. |
| Funciones transversales | 057–075, contratos F14–F17 | Comunicación local, simulaciones, QSS sin conexión, cálculo agregado por periodo y sin inventar faltantes. |
| Bienes / paquetería / emergencias | 076–087, contratos F18–F20 | Estados y autorizaciones, reportes acotados; emergencias sólo simuladas. |
| Prenómina y comercial | 088–097 y contratos F21/F22 | Versiones inmutables y revisión independiente, preliminar/no vinculante; no hay UI propia ni pagos/facturación. |
| Límites HTTP | src/lib/guard-request.ts, src/app/api y smoke-web.mjs | Validación de origen, longitud/formatos según handler; auditoría semántica de cada payload, errores y autorización efectiva queda pendiente. |
| Persistencia | supabase/checks/verify-schema.sql y tests/sql | Esquema reproducido desde cero en PostgreSQL 16 CI; el shim no es Supabase real. No acredita upgrade de una DB existente, datos, recuperación, retención o carga. |

## Hallazgos y correcciones

| ID | Evidencia | Resultado de este incremento |
| --- | --- | --- |
| BE-01 | Verificador final listaba 195 firmas RPC; 91 nombres de fases anteriores no tenían entrada. | Ampliación a 286 firmas (incluida submit_attendance histórica revocada; bootstrap también revocada). Prueba Node contrasta declaraciones y llamadas literales con el catálogo; prueba DB verifica resolución de firma y permisos previstos. |
| BE-02 | Los runners manuales pueden omitir una migración o un archivo SQL sin alertar si no falla una dependencia. | Prueba Node exige todos los archivos SQL de migración, orden idéntico, cobertura no-fixture y registro de 23 scripts de carrera y sus fixtures. La suite no afirma equivalencia de orden de pruebas (F09 difiere entre runners) ni ejecuta carreras en PGlite. |
| BE-03 | La comprobación de esquema final estaba en PostgreSQL pero no en runner PGlite. | Se añade a runner local; validación PGlite completa pendiente (CI actual usa PostgreSQL, no PGlite). |
| BE-04 | Bootstrap sólo dependía del opt-in de entorno del runner y de errores de objetos ya existentes. | Bootstrap transaccional comprueba esquemas/objetos públicos y roles usados por shim antes de crear nada. Runner PostgreSQL incluye prueba negativa de segundo bootstrap. Sólo clúster vacío y desechable; no es garantía para apuntar a producción. |
| BE-05 | SQL 021 no usa BEGIN/COMMIT explícitos (a diferencia de otras 96 migraciones). | Registrar como deuda: no editar una migración histórica ya integrada. Verificar ejecución transaccional por herramienta de despliegue en F23.05. |
| BE-06 | No se ha ejecutado auditoría de Data API real, límites de payload por todos los contratos, revocaciones, carreras arbitrarias ni perfilado a escala. | Pendiente F23.04–06; pruebas de firma/grant no demuestran autorización efectiva ni calidad de datos. |

## Verificación reproducible

- `npm test`: incluye `tests/f23-backend-contract.test.mjs`; inspección de catálogos, runners y llamadas RPC. No reemplaza PostgreSQL.
- `ALLOW_DISPOSABLE_DB_TEST=1 npm run test:db`: exclusivamente clúster vacío y desechable con PostgreSQL 16, nunca proyecto conectado ni DB con datos. Verifica arranque, rechazo a reutilización, migraciones, contratos, 286 firmas, 97 tablas y carreras existentes.
- `npm run test:db:local`: PGlite efímero; no prueba concurrencia multi-sesión ni red, Storage o Auth real.
- No se añaden migraciones de aplicación ni se cambia ninguna RPC de negocio. Se amplía verificación; datos e infraestructura permanecen fuera de alcance.

Estado: integrado en main para sandbox. CI #470 y #471 fallaron por delimitador SQL del bootstrap; corregido en 7c644318. CI #472 y #473 (domain y postgres) aprobados; PR #115 fusionado en 46bf9848; CI de main #474 aprobado en ambos jobs. El estado externo Vercel reportó límite de despliegues; no se acredita despliegue. F23.03 no acredita disponibilidad ni cierre de producción. Próximo F23.04: seguridad, privacidad, permisos efectivos, aislamiento multiempresa y pruebas negativas.
