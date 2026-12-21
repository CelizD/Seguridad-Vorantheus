# F14.02 — Mensajería interna autorizada y trazabilidad

F14.01 integrada mediante [PR #64](https://github.com/CelizD/Seguridad-Vorantheus/pull/64), [CI #258](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50833650451), [CI #259](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50833669758) y [CI #260 main](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50834095478) aprobados.

## Modelo y autorización
- Migración 058: mensajes de texto internos e inmutables en canal activo; FK compuesta empresa/instalación/canal; RLS sin acceso directo de roles API, incluso service_role. Dos RPC autenticadas con SECURITY DEFINER y search_path vacío.
- Propietario/administrador publican y consultan todos los canales activos de su empresa; guardia, monitorista y supervisor activos sólo sus instalaciones asignadas. Los comunicados son de publicación exclusiva de propietario/administrador, consulta para los demás roles autorizados. Sin destinatarios individuales ni acceso de clientes.
- Actor y rol al publicar determinados por auth.uid() y membresía activa bloqueada; no se reciben identidad ni rol del navegador. Se bloquean empresa, módulo, instalación, asignación (si procede) y canal para ordenar publicación frente a revocación y archivo.
- Cuerpo de 1–1000 caracteres Unicode y hasta 4000 bytes, CRLF normalizado a LF, sin controles salvo separación por LF. Se presenta como texto escapado, nunca HTML. No introducir secretos, datos personales sensibles ni solicitudes de emergencia.
- UUID de solicitud por empresa/actor: reintento idéntico devuelve recibo almacenado; cambio de cuerpo/canal se rechaza. El recibo sólo acredita persistencia, no recepción humana. Registro y auditoría atómicos; auditoría sólo metadatos de ámbito/rol, no contenido. Sin editar ni eliminar por API.
- Consulta manual del hilo activo con paginación estable (50 visibles, 51 para detectar siguiente); cursor propio del canal, proyección sin identificadores de remitentes ajenos ni UUID de solicitud. Rol histórico y marca de mensaje propio. El archivo impide nuevas publicaciones y consultas del hilo, conserva registros; la desactivación del módulo bloquea lectura y escritura. Los participantes autorizados pueden consultar todo el hilo activo de su instalación, incluso mensajes anteriores a su asignación; no es mensajería privada.
- Pantalla de canal, formulario de texto y recibo; ante respuesta incierta se mantiene la solicitud y contenido mientras la página siga abierta. No hay persistencia offline ni garantía de reintento tras recargar.

## Evidencias
Pruebas de dominio y smoke de rutas protegidas; PostgreSQL: aislamiento entre dos empresas e instalaciones, permisos de comunicados, cursor, límites de entrada, rollback, proyección, auditoría sin cuerpo, archivo, revocación, inmutabilidad y grants. Tres pruebas concurrentes observan bloqueo real de Postgres: archivo antes de envío (REPEATABLE READ), envío antes de archivo y repetición simultánea del mismo UUID. No son pruebas de capacidad.

## Límites de F14.02
No hay acuse de entrega o lectura, notificación externa, tiempo real, seguimiento de emergencia, adjuntos, moderación, eliminación/retención definida, límites de frecuencia, búsqueda ni exportación. El módulo sigue deshabilitado por defecto. No usar datos reales en sandbox. Previo a piloto se requieren controles de abuso/capacidad, privacidad y retención, Auth real, UX, recuperación y operación. La recepción y confirmación explícita se documentan en [F14.03](03-recepcion-seguimiento.md).
