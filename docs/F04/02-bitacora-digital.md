# F04.02 — Bitácora digital (primer incremento)

- Entradas de texto plano de rutina, observación y nota de relevo vinculadas al turno activo y confirmado. El servidor obtiene empresa, actor, instalación, puesto y fecha; no confía en valores de identidad del formulario.
- Registros de solo anexado; UUID persistente durante el envío, reintentos exactos y auditoría de metadatos sin contenido. El mismo UUID no permite alterar el contenido. No se permite crear entradas nuevas después del cierre del turno.
- Guardia y supervisor operativo consultan historial propio; dueño/admin consultan por instalación; supervisor consulta instalaciones asignadas. RLS activada y tablas privadas sin grants directos.
- Paginación de 20 entradas. No incluir documentos personales, contraseñas, códigos de acceso ni datos sensibles.
- Migración 013 tras 012. Validar solo en entorno desechable. Consulta y escritura en línea; no se promete sincronización offline, adjuntos, firmas, avisos ni escalamiento (visitantes/incidentes tendrán bloques separados).
- Pendientes antes de declarar F04.02 cerrada: revisar CI del PR, probar flujos con Supabase real y dispositivos móviles, definir retención y correcciones mediante nuevas entradas.
