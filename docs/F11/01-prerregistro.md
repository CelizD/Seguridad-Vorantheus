# F11.01 — Registro anticipado de visitantes
F10 cerrada para sandbox por PR #48 y CI #201–#203.

- Nuevo módulo opcional preregistration, desactivado por defecto; owner lo habilita. Owner/admin programan y cancelan; supervisor asignado consulta su instalación; guardia y portal cliente no reciben acceso en este incremento.
- Prerregistro por empresa, instalación y puesto de acceso; solo nombre declarado y motivo existente (reunión, entrega, servicio, otro). No identificaciones, contactos, fotos ni datos de vehículo. No confirma identidad, llegada ni autorización física.
- Ventana máxima de 24 horas, inicio hasta 90 días por delante o 15 minutos atrás, fin futuro. Conversión de zona horaria con validación de horas ambiguas/inexistentes. Estados derivados: programada, en ventana, vencida, cancelada.
- UUID idempotente por actor/empresa, diferencias generan conflicto. Cancelación antes de expiración y repetición idempotente; se conserva el registro original. Auditoría sin nombres. RLS sin acceso directo, tres RPC autenticadas.
- Panel paginado por instalación y ventana. No crea entradas en visitor_visits, ni códigos QR, acceso público, escaneo o notificaciones. La admisión real seguirá siendo responsabilidad del guardia y el flujo F04.03; integración prevista F11.03.

## Evidencia
Migración 042 tras 041, SQL/PGlite de permisos, ventana, idempotencia, filtros, cancelación y aislamiento; unitarias y smoke web. CI #206 y #207 aprobados; integrado por PR #49. Auth real y pruebas de campo pendientes. No autoriza piloto o producción.
