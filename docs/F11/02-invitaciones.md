# F11.02 — Invitaciones revocables y consulta operativa
F11.01 integrada por PR #49, CI #206–#207 aprobados.

- Owner/admin emiten y revocan una referencia por prerregistro (máximo 10 emisiones históricas; solo una no revocada). UUID v4 generado en PostgreSQL, SHA-256 en tabla privada, nunca se persiste la referencia original; emisión entrega referencia una sola vez. Reintento del UUID de solicitud devuelve folio sin secreto. Si se pierde, revocar y volver a emitir. La cancelación del prerregistro o expiración de su ventana invalidan automáticamente la referencia.
- QR de texto con prefijo SV-VISIT:v1, generado en dispositivo, no URL ni enlace público. Copia manual para compartir únicamente con visitante autorizado. El guardia puede leer fotografía del QR localmente con jsQR o ingresar referencia; no se sube la imagen. La referencia no acredita identidad ni autoriza ingreso. No se envía por correo/SMS ni se registra en URL, auditoría o almacenamiento offline.
- Consulta de agenda solo para guardia/supervisor con turno propio confirmado, asignación vigente y módulo habilitado; instalación y puesto exactos. Lista invitaciones no revocadas que intersectan el turno y no han vencido. Resolución de referencia únicamente durante ventana válida y en el mismo puesto. Resultado genérico para referencias ajenas, inválidas, futuras, revocadas, canceladas o vencidas. No registra llegada ni consumo (F11.03).
- Supervisor asignado consulta metadata de emisión desde panel, no referencia ni hash. Auditoría de emisión/revocación sin secreto o nombre; tabla privada con RLS y sin grants directos, cinco RPC autenticadas. Bloqueos y slots únicos limitan concurrencia; carreras independientes en F11.05.

## Evidencia
Migración 043 tras 042; SQL/PGlite, unitarias de formato y dominio QR, smoke de rutas, pruebas de turno, puesto, permisos, revocación y cuota. Pendiente CI, pruebas con cámaras y Auth real en staging. No autoriza piloto/producción.
