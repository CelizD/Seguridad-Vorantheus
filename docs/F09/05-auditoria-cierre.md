# F09.05 — Auditoría integral y puerta de cierre de F09

Estado: F09 cerrada técnicamente para sandbox. No autoriza piloto ni producción.

F09.04: [PR #42](https://github.com/CelizD/Seguridad-Vorantheus/pull/42), CI [#172](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50740886730), [#173](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50740924634), [#174 main](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50741460483) aprobados. Commit integrado `9e2037aa65896f4c3ae5fdaef0e02cb01fcac04b`.

## Matriz de aceptación

| Caso | Evidencia |
| --- | --- |
| Mínimo privilegio | f09_contract.sql: cinco tablas RLS, sin grants de tabla/columna para anon/authenticated/service_role; 16 RPC SECURITY DEFINER/search_path vacío y ejecución solo authenticated; seis helpers internos revocados; unicidad de solicitudes, reportes y revisiones |
| Ciclo integral | f09_integral.sql: planificación > finalización con checklist > hallazgo > asignación > foto de revisión > resolución > verificación; enlace compuesto empresa/sitio, ocho auditorías y conservación de bytes normalizados |
| Alcance | matriz owner/admin/supervisor responsable, supervisor no participante, guardia, monitor, dueño ajeno, identidad portal; suites F09.01–F09.04 incluyen revocación, suspensión y desactivación de módulo |
| Estados/consistencia | suites F09.01–F09.04: reintentos, duplicados, traslapes, cancelaciones, revisiones obsoletas y reapertura; no generan incidentes ni asistencia |
| Concurrencia real | scripts/test-db-supervision-concurrency.sh: dos sesiones independientes con espera observada por pg_blocking_pids; traslape entre sitios (23P01), cancelación vs finalización, reasignación vs resolución obsoleta y tercera vs cuarta foto de revisión (55000); aserciones posteriores al commit |
| Evidencia/privacidad | HMAC por dominio y actor, límites, descarga no-store, hash, ocultamiento manual, auditoría sin binario ni notas; prueba de revocación tras reasignación |

Las pruebas transaccionales se incorporan a PostgreSQL y PGlite. El script concurrente se ejecuta exclusivamente en PostgreSQL desechable, después de todos los tests transaccionales y de la suite concurrente F08; usa identidades y fotos ficticias independientes. Deja fixtures ficticios y clave de prueba en la base desechable. No ejecutar el arnés en Supabase real.

## Retención, privacidad y pendientes de piloto

- Sandbox: únicamente datos, fotos y claves ficticias; destruir la base desechable tras las pruebas. No trasladar el fixture de CI a staging o producción.
- Antes del piloto con datos reales, aprobar un calendario de retención y proceso de eliminación autorizada (incluidos respaldos), responsables, capacidad y respuesta a solicitudes de privacidad. Actualmente no existe API de purga de fotografías; no se declara una política definitiva ni cumplimiento legal. El acceso revocado no elimina archivos previamente descargados.
- Validar Auth real y permisos en staging aislado; redacción manual en dispositivos, límites de carga, pruebas multiusuario y restauración. Evidencia no certifica presencia ni resolución.
- Cuatro carreras en aislamiento por defecto no demuestran ausencia de toda condición de carrera; ampliar aislamiento snapshot, revocación simultánea, carga y errores de red en staging.
- No hay modo offline para supervisiones, automatizaciones, notificaciones ni reconocimiento biométrico.

## Puerta de cierre

1. Aprobar domain y postgres del PR F09.05, incluidas las cuatro carreras.
2. Fusionar a main y comprobar CI posterior.
3. Registrar ejecuciones y SHA, cerrar F09 exclusivamente para sandbox y conservar pendientes de piloto.

## Acta de cierre

- [PR #43](https://github.com/CelizD/Seguridad-Vorantheus/pull/43) fusionado: `1fb11ff71399ea35033cf82d5fee12e90e059495`.
- [CI #175 push](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50741756570), [CI #176 PR](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50741780233) y [CI #177 main](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50741970141): domain y postgres aprobados íntegramente, incluidas las cuatro carreras de F09 y las regresiones previas.
- Puerta técnica cumplida. Se mantienen los pendientes de piloto, retención/privacidad, Auth real y pruebas de restauración.
