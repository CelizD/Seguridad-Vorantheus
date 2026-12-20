# F01.01 — Núcleo multiempresa

## Modelo inicial

- Una organización representa a la empresa de seguridad (tenant).
- Cada organización crea sus clientes contratantes, instalaciones y puestos.
- Una identidad puede pertenecer a más de una organización; la membresía y el rol son por organización.
- Las asignaciones a instalaciones delimitan el acceso de supervisores, monitoristas y guardias.
- Las claves foráneas compuestas impiden asociar datos de tenants distintos.
- El centro empresarial puede configurar visitantes, monitoreo y portal cliente. Son preferencias iniciales, no una implementación de esos módulos. Los roles fijos y controles centrales no se pueden apagar.

## Permisos

| Acción | Dueño | Admin | Operaciones | Auditor | Supervisor/Monitorista/Guardia | RH |
| --- | --- | --- | --- | --- | --- | --- |
| Leer organización propia | Sí | Sí | Sí | Sí | Sí | Sí |
| Editar organización | Sí | No | No | No | No | No |
| Ver membresías de la empresa | Sí | Sí | No | No | Solo propia | Solo propia |
| Asignar roles no propietarios | Sí | No | No | No | No | No |
| Gestionar clientes, instalaciones y puestos | Sí | Sí | Lectura | Lectura | Lectura por instalación asignada | No |
| Gestionar asignaciones de instalación | Sí | Sí | No | No | No | No |
| Cambiar opciones de módulos | Sí | No | No | No | No | No |

No hay acceso público ni roles de cliente o staff en este esquema operativo inicial. Staff, portal del cliente, invitaciones, auditoría e interfaz se diseñarán en los próximos incrementos. El rol RH queda reservado y no otorga permisos especiales hasta que exista el módulo correspondiente. El propietario inicial se crea transaccionalmente desde el servidor autorizado; no existe autoalta pública ni transferencia de propiedad.

## Defensa en profundidad

La base de datos valida identidad mediante auth.uid(), membresía activa, rol y alcance de instalación. RLS se habilita en todas las tablas públicas creadas. Los identificadores de pertenencia no se pueden cambiar mediante las columnas de actualización concedidas a usuarios autenticados. Los permisos de tabla no sustituyen a las políticas por fila.

La autorización del frontend nunca sustituye RLS. El servidor debe validar las opciones habilitadas antes de ejecutar funciones de un módulo. El acceso de Staff debe diseñarse de forma separada y auditada.

## Pruebas

Las pruebas SQL comprueban aislamiento entre dos organizaciones ficticias, alcance por instalación, revocación de membresía, imposibilidad de escalar roles, restricciones de enlaces cruzados y comprobación del rol de servidor para crear empresas. La simulación de auth.uid() no sustituye la prueba con Supabase real y sus JWT.

> F01.02 sustituye la creación directa de membresías por invitaciones y agrega verificación obligatoria de correo en RLS. Consultar [identidad e invitaciones](02-identidad.md).

> F01.03 incorpora el estado activo/suspendido de empresas, actualización de miembros por RPC del propietario y auditoría. Véase [Staff y auditoría](03-staff-auditoria.md).
