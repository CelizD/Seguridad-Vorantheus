# F04.04 — Gestión de incidentes (incremento inicial)

- Guardia o supervisor operativo reporta durante turno activo confirmado y asignación vigente. El servidor fija identidad, turno, instalación, puesto y fecha.
- Categoría (acceso, bienes, seguridad, otro), severidad (baja/media/alta), título y descripción acotados. Texto plano, no documentos ni archivos adjuntos. Severidad informativa, sin aviso automático ni servicio de emergencias.
- Estado inicial abierto. Dueño/admin o supervisor asignado a la instalación pasa abierto → en revisión → resuelto con nota obligatoria. No hay saltos, borrado ni edición retroactiva. Cada transición conserva actor, fecha, estado previo y nuevo, nota; control de concurrencia, recibos idempotentes y auditoría sin contenido sensible.
- Operador consulta sus propios reportes y estados; notas internas de seguimiento solo para responsables autorizados por instalación. No acceso de cliente ni staff. RLS, sin grants directos y RPC de mínimo privilegio.
- Paginación de 20 reportes, captura online y fallback público sin cachear datos privados.
- Migración 015 tras 014. Pendientes: validación CI, pruebas de Supabase real, dispositivos, política de retención y correcciones/reapertura si se aprueban en piloto. No aplicar a producción aún.
