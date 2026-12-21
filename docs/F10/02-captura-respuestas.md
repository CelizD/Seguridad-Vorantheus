# F10.02 — Captura operativa de respuestas
F10.01 integrada mediante PR #44 con CI #181 y #182 aprobados.

- Captura online en la página de formularios, para owner/admin y supervisor asignado a la instalación. Módulo habilitado y membresía/empresa activa obligatorios. Guardia y otros roles no reciben acceso hasta definir distribución en F10.03.
- Cada envío requiere una versión publicada explícita (incluidas versiones históricas). El servidor verifica esquema, campos, tipos, límites, tamaño y alcance. Fecha y autor se establecen en PostgreSQL. La respuesta y la versión se conservan como registro inmutable.
- UUID de solicitud por actor y empresa: reintentos idénticos devuelven el mismo folio y fecha; cambiar contenido, sitio o versión con ese UUID genera conflicto. La auditoría se confirma en la misma transacción y contiene identificadores, no respuestas. No hay edición o eliminación mediante la app.
- La interfaz conserva datos y UUID mientras la captura permanece montada; no guarda datos en almacenamiento local. Tras un fallo ambiguo, reintentar sin cambiar los valores. Recargar o cerrar la página no restaura la solicitud; no hay sincronización offline ni recuperación de folios pendientes tras cierre.
- Una tabla privada con RLS, sin acceso SQL directo de roles de aplicación, y una RPC autenticada. No hay listado de respuestas, consulta de terceros, evidencias ni exportación hasta F10.04; no se deben capturar secretos ni datos reales en sandbox.

## Evidencia
Migración 038 después de 037. Pruebas de PostgreSQL y PGlite para datos inválidos, autorización, versión exacta, reintento, conflicto, atribución, auditoría, revocación, módulo apagado e inmutabilidad. CI #187 y #188 aprobados; integrada por PR #45. Pruebas reales de staging pendientes. Concurrencia de sesiones y aceptación integral previstas para F10.05.
