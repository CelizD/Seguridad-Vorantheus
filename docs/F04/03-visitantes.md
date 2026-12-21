# F04.03 — Registro manual de visitantes (incremento inicial)

- Guardia y supervisor operativo con turno confirmado y asignación vigente registran entrada: nombre declarado y motivo categórico (reunión, entrega, servicio, otro). No se recopilan INE, fotografías, teléfonos, dirección, placas ni documentos.
- Visitantes presentes por puesto. Cualquier operador autorizado en el mismo puesto puede registrar salida, incluso desde un turno posterior. No se cambia el registro de entrada. No se da salida automática al cerrar turno.
- Identidad, instalación, puesto, turno y fechas oficiales derivados en servidor. UUID de operación por actor/empresa, reintento exacto y salida única con bloqueo de fila. Dos personas con el mismo nombre son visitas distintas.
- Dueño/admin consultan historial por instalación, supervisor solo instalaciones asignadas. Operador solo ve visitas presentes en el puesto de su turno activo. Sin acceso del cliente, staff ni roles ajenos.
- RLS y RPC autorizadas, sin grants directos. Auditoría sin nombre del visitante. Consulta y escritura en línea; no hay prerregistro, OCR, vehículos, notificaciones, aprobación automática ni sincronización offline.
- Pendiente para piloto: política de retención, eliminación y privacidad aprobada; pruebas en teléfonos y Supabase real con datos ficticios. No aplicar migración 014 a producción hasta completar validación.
