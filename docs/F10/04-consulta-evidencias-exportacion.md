# F10.04 — Consulta, evidencias y exportación autorizada
F10.03 integrada por PR #46, con CI #191 y #192 aprobados.

- Listado paginado de respuestas de una instalación, filtro opcional de plantilla y detalle con definición exacta publicada, valores, autor, folio, fecha UTC y vínculo de asignación. Owner/admin consultan toda la instalación; guardia y supervisor solo sus propias respuestas con acceso vigente. El guardia entra por el recibo de su asignación, no el panel administrativo.
- Hasta tres JPEG protegidos por respuesta, opcionales y anexados después del envío. Solo su autor puede adjuntar; lectores autorizados pueden descargar. Reutiliza editor de ocultamiento manual y normalización de servidor; únicamente el JPEG protegido (100–64000 bytes) se almacena en tabla privada. SHA-256, idempotencia, auditoría, HMAC de servidor, no-store, origen confiable y límite de tamaño. No se garantiza detección automática de datos sensibles; el operador debe revisarlos.
- Exportación individual JSON versionada, solo owner/admin, con respuestas, definición y metadatos/hash de evidencias (no bytes de fotografías). POST con origen confiable, sesión y empresa seleccionada, autorización y auditoría en PostgreSQL. No se exporta por lote, CSV o PDF. Los archivos descargados deben manejarse como información privada; no introducir datos reales en sandbox.
- Respuestas y fotografías inmutables, seis RPC autenticadas, RLS sin grants directos; bloqueo de fila y slots únicos protegen el límite. La clave PATROL_EVIDENCE_SERVER_KEY debe estar configurada en aplicación y base según la guía existente; sin ella la captura/descarga de foto falla cerrada. La consulta y exportación de metadatos no requieren esa clave.

## Evidencia
Migración 040 después de 039. Pruebas SQL/PGlite de permisos, revocación, HMAC, cuota, idempotencia, exportación y auditoría; smoke web de rutas y origen. CI pendiente. Pruebas de campo y concurrencia independiente se reservan para F10.05. No autoriza producción.
