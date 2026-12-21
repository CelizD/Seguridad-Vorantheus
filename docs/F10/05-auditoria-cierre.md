# F10.05 — Auditoría integral y puerta de cierre de F10

Estado: F10 cerrada técnicamente para sandbox. No autoriza piloto o producción.

F10.04: [PR #47](https://github.com/CelizD/Seguridad-Vorantheus/pull/47), [CI #195](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50745946133), [CI #196](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50745962820) aprobados y commit integrado `5a54a7c3bc674c3a7450abf49aa9c776a2e5e945`.

## Matriz de aceptación
| Caso | Evidencia |
| --- | --- |
| Mínimo privilegio | f10_contract.sql: cinco tablas privadas con RLS, sin grants directos de tabla/columna; 20 RPC SECURITY DEFINER, search_path vacío y ejecución exclusiva authenticated; 15 helpers privados sin EXECUTE |
| Versionado | Pruebas F10.01: borrador único, versiones publicadas inmutables, permisos, tipos, campos y límites; f10_integral.sql comprueba que una exportación conserva versión original pese a otra publicación |
| Captura y distribución | F10.02/F10.03 e integral: atribución, alcance, folio, asignación única, revocación, cancelación, módulo opt-in, guardia solo por asignación |
| Evidencia y exportación | F10.04: máximo tres JPEG, HMAC, SHA-256, ocultamiento manual, permisos, descarga no-store, exportación JSON auditada sin imágenes ni contenido en auditoría |
| Concurrencia | scripts/test-db-forms-concurrency.sh: sesiones PostgreSQL independientes con espera comprobada via pg_blocking_pids, aserciones tras commit: borrador vs publicación obsoleta; reintento directo; cancelación vs captura; captura vs cancelación REPEATABLE READ; tercera vs cuarta fotografía; revocación de sitio vs captura |
| Correcciones | Migración 041 separa los UUID de idempotencia directa de asignaciones con índice parcial; actualiza fila al responder para impedir cancelación con snapshot obsoleto; trigger de inmutabilidad de asignaciones (permite cancelación válida y no-op); validación de fecha evita conversión de cadenas inválidas |

## Límites y pendientes
- Solo sandbox con identidades, respuestas y fotos ficticias. El arnés concurrente requiere base desechable y shim de Auth; no ejecutar en Supabase real.
- Antes de piloto: staging aislado con Auth real, permisos y descargas en dispositivos, revisión manual de redacciones, pruebas de red, cuota, concurrencia extendida y restauración.
- Acordar retención, purga autorizada y respaldo de registros y evidencias; no hay API de eliminación. Los archivos ya descargados no se revocan. No se declara cumplimiento legal. No usar información real, secretos o datos sensibles en sandbox.
- Captura online; no hay distribución masiva, automatización, notificaciones, almacenamiento offline ni exportación por lote, CSV/Excel/PDF. Evidencia opcional, no certifica presencia.
- Las seis carreras verificadas no equivalen a prueba de ausencia de toda carrera ni a una prueba de carga.

## Puerta de cierre
1. Aprobar domain y postgres del PR F10.05, incluidas seis carreras y regresiones.
2. Fusionar a main y comprobar CI posterior.
3. Registrar SHA y ejecuciones, cerrar exclusivamente para sandbox; mantener pendientes de piloto. Siguiente módulo del orden de Fase 2: prerregistro.

## Acta de cierre
- [PR #48](https://github.com/CelizD/Seguridad-Vorantheus/pull/48) fusionado: `0e959ec42704cded754cc50dfe84ca238a317f6a`.
- [CI #201 push](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50746714963), [CI #202 PR](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50746721632), [CI #203 main](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50747037119): domain y postgres aprobados, incluyendo seis carreras independientes y regresiones.
- Puerta técnica cumplida únicamente para sandbox. Permanecen pendientes Auth real, política de retención/purga, restauración, pruebas de campo y autorización de piloto.
