# F01.03 — Staff, configuración empresarial y auditoría

## Paneles

- `/staff`: administración de Vorantheus. No es parte de la membresía de ninguna empresa cliente.
- `/account/admin`: propietario y administrador de una empresa activa y seleccionada.
- `/account/audit`: propietario, administrador y auditor de esa misma empresa.
- `/account`: selección de empresa, invitaciones y enlaces a paneles según los permisos verificados del usuario.

## Roles de Staff

| Función | Superadministrador | Administrador de plataforma | Soporte |
| --- | --- | --- | --- |
| Listar empresas y membresías activas (conteo) | Sí | Sí | Sí |
| Registrar empresa aprobada | Sí | Sí | No |
| Suspender/reactivar empresa o cambiar plan | Sí | Sí | No |
| Consultar auditoría de plataforma | Sí | Sí | No |
| Autorizar y gestionar roles internos de Staff | Sí | No | No |
| Leer datos operativos o auditoría de clientes sin membresía | No | No | No |

La lista de empresas muestra los 200 registros recientes, no un conteo global garantizado. Los planes piloto/estándar son etiquetas administrativas: no generan cobros ni aplican límites de guardias. La propuesta de lanzamiento del roadmap se conserva; facturación y suscripción real corresponden a una fase posterior.

El primer superadministrador se inicializa una vez desde un entorno autorizado de servidor. Debe existir previamente como usuario de Supabase Auth con correo confirmado. La clave de servicio no se coloca en la web:

```sh
npm run bootstrap:staff -- --approved UUID_USUARIO_VERIFICADO
```

Los siguientes accesos se asignan desde Staff mediante correo de una cuenta verificada. El superadministrador no puede suspenderse ni modificar su rol a sí mismo; el aprovisionamiento inicial no se puede repetir para crear otro usuario. La aprobación de empresa sigue siendo administrativa/manual (UUID de referencia idempotente), no un flujo comercial automático. El CLI de F01.02 se conserva para operaciones autorizadas de servidor. Para lanzar Staff en producción, exigir MFA con AAL2 en las acciones privilegiadas y validar sesión, recuperación y registros de acceso; **F01.03 aún no implementa esa exigencia**.

## Configuración por empresa

El propietario puede renombrar su empresa, activar/desactivar las preferencias de visitantes, monitoreo y portal del cliente, y cambiar los roles fijos o suspender/reactivar a miembros no propietarios. El administrador puede consultar miembros y preferencias, pero no modificarlas. Ambos pueden crear y renombrar clientes, instalaciones y puestos, y asignar/desasignar a guardias, monitoristas y supervisores activos en instalaciones propias.

La relación cliente/instalación/puesto se valida por clave compuesta. No se permiten reasignaciones de pertenencia a otra empresa ni eliminación de estructuras en este incremento. Las asignaciones previas de un miembro suspendido permanecen almacenadas pero no autorizan acceso hasta su reactivación; el administrador puede quitarlas explícitamente. Los módulos opcionales son preferencias: cada módulo deberá comprobar su estado en servidor al implementarse; no se puede desactivar el núcleo ni acceder a funcionalidades que todavía no existen.

Una empresa suspendida pierde el acceso operativo por RLS, incluyendo el canje de invitaciones previamente emitidas. La reactivación restablece los permisos de sus miembros activos. Se conserva la información histórica.

## Auditoría inicial

La tercera migración registra en la misma transacción los cambios de empresa/plan/estado, Staff, membresías, módulos, invitaciones, clientes, instalaciones, puestos y asignaciones. Se guarda fecha UTC, actor (UUID o sistema), entidad, acción y campos permitidos; no hay snapshots de registros, contraseñas, correos, códigos ni hashes de invitaciones. Las tablas privadas no son consultables ni modificables directamente por las cuentas de la web; las RPC entregan como máximo 100 eventos recientes y aplican permisos propios.

El registro solo cubre cambios posteriores a la migración, no importa un histórico ficticio. No es todavía un registro criptográficamente inmutable frente al administrador de la base ni una auditoría de lectura, autenticación, incidentes o descargas; esas capacidades, retención y exportaciones se ampliarán más adelante. La consulta de auditoría no permite a Staff leer acciones operativas de una empresa.

## Verificación

`npm test` valida los catálogos de roles y capacidades; `npm run test:db:local` ejecuta migraciones y pruebas SQL con PostgreSQL embebido; GitHub Actions ejecuta las mismas suites en PostgreSQL 16 junto a typecheck, compilación y prueba web. Las pruebas cubren aislamiento de Staff/tenant, aprobaciones, rechazo de elevación, suspensiones, roles, asignaciones, redacción de auditoría y rollback.

Para el piloto aún hay que aplicar las migraciones a un Supabase **de pruebas**, configurar Auth/SMTP, habilitar el primer Staff, validar el acceso e invitaciones reales con distintos usuarios y comprobar los paneles con datos ficticios. No se ha creado un proyecto ni desplegado la app. Se usa una ruta `/staff` en el mismo frontend por ahora; un dominio dedicado requiere una decisión de infraestructura.
