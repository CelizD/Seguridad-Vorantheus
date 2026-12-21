# F08.02 — Asignación y custodia de equipo

Candidato técnico para sandbox, migración 030. F08.01 fue integrada por [PR #34](https://github.com/CelizD/Seguridad-Vorantheus/pull/34); CI [#145](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50734873707), [#146](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50734879971) y [#147 en main](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50735137508) aprobados.

## Reglas
- Entregar cada equipo activo a un guardia activo con expediente y asignación a la instalación, o a un puesto de esa misma instalación. Una entrega tiene exactamente un tipo de destino. Los datos de empresa, equipo, instalación y destinatario se validan en servidor y base.
- Propietario/administrador registran entregas y devoluciones. Supervisor consulta equipos e historial únicamente de instalaciones asignadas; no se permite modificar ni acceder al directorio de guardias. Otros roles aún no acceden.
- La custodia abierta es exclusiva por equipo (índice único parcial y bloqueo de la fila del equipo). La baja se bloquea mientras exista custodia abierta; devolver antes de reasignar o dar de baja.
- Una solicitud tiene UUID idempotente y datos inmutables. El reenvío exacto devuelve el recibo original y no crea otra entrega; modificar sus datos falla. Una devolución repetida con la misma condición es idempotente; cambiarla no sobrescribe la original.
- Registrar condición observada (bueno, desgastado o dañado) al entregar y devolver. La última condición y el destino de custodia se muestran junto al historial. No equivale a certificación física, aptitud, ubicación real o reconocimiento del destinatario.
- La revocación de un guardia no altera automáticamente la custodia; un responsable autorizado debe registrar la devolución. Se conserva el nombre mostrado en el momento de entrega, sin copiarlo a auditoría. No se borran movimientos.
- La tabla privada tiene RLS, sin acceso directo; las 5 RPC de F08.02 comprueban autorización y usan search_path vacío. La auditoría contiene únicamente IDs operativos, acción y actor.

## Interfaz
En Equipo y activos, seleccionar Custodia e historial. El panel muestra estado actual, entrega o devolución según corresponda y hasta 100 movimientos por página. Guardias seleccionables mediante búsqueda por nombre o número (100 resultados). Historial de fechas UTC.

## Validación
tests/sql/equipment_custody.sql cubre entrega a guardia/puesto, devolución, condición, reenvíos, rechazo de duplicados, bloqueo de baja, aislamiento, módulo desactivado, revocación, permisos y auditoría. Se integra al CI PostgreSQL y al arnés local. La prueba web verifica protección de ruta sin configuración.

## Pendiente
Verificar concurrencia con conexiones independientes, gestión de pérdidas, mantenimiento, traslado entre instalaciones y aceptación/firma por guardias en incrementos posteriores. No se implementa custodia offline ni se afirma que el equipo esté físicamente en el lugar. Sin despliegue externo; no habilita producción.

Integrada a main mediante PR #35, CI #148 y #149 aprobados y [CI #150 de main](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50735591898) aprobado. El mantenimiento y los bloqueos por daño se incorporan en F08.03.
