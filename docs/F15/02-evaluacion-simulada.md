# F15.02 — Evaluación manual de condiciones y simulación sin efectos
- Owner/admin autenticado, empresa activa, módulo automation y módulo fuente activos; regla no archivada, instalación de la misma empresa. Supervisor mantiene catálogo de lectura.
- Cobertura: déficit respecto al objetivo de personas confirmadas por turno activo, entrada sin salida, personal activo y asignación vigente. Sólo puestos con objetivo. Sin límite de página.
- Formularios: asignaciones no canceladas sin respuesta vinculada; mantenimiento: registros aún abiertos. Edad calculada desde asignación/apertura, en minutos, no vencimiento contractual.
- Umbral inclusivo; reloj del servidor; una consulta agregada de origen por evaluación. Sin nombres, identificadores de origen o contenido. Estados matched, not_matched, no_data (ningún registro elegible).
- Recibo inmutable e idempotente por empresa, actor y solicitud; conflicto si cambia regla. Reintento requiere autorización vigente y regla/módulo activos. Nueva evaluación requiere nueva solicitud.
- Únicas escrituras: recibo y auditoría, misma transacción. No existe ejecución, planificación, cola, envío, alerta, webhook, modificación de fuentes ni revisión automática.
- Migración 063 y pruebas SQL/Node, smoke de ruta protegida. F15.03 cubrirá seguimiento y revisión explícita. Validación sandbox; no acreditar producción o datos reales.
