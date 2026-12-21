# F12.01 — Registro y clasificación de vehículos

Ruta administrativa /account/vehicles. El módulo vehicles se crea deshabilitado para organizaciones existentes/futuras; el propietario puede activarlo en configuración. Propietario y administrador registran y dan de baja; supervisor consulta únicamente instalaciones asignadas. Empresa activa y módulo habilitado se validan en cada llamada. RLS y ningún privilegio directo de tabla/columna de la API.

## Modelo
- Código interno único por empresa, y matrícula única por empresa + país + región emisora. Normalización ASCII de espacios/guiones de placa y mayúsculas; matrícula canónica 1–12 alfanuméricos. País de dos letras y región de 1–12 caracteres alfanuméricos/guiones; claves declaradas, no un catálogo oficial (usar clave coherente).
- Clasificación física (automóvil, moto, van, pickup, camión, autobús, otro) y uso (empresa, empleado, visitante, proveedor, contratista, otro).
- Alta idempotente por actor y UUID de solicitud, conflicto si cambian los datos; dos índices únicos impiden duplicados aun con peticiones simultáneas. Baja irreversible e idempotente; código y matrícula reservados incluso tras baja. Vínculo a instalación e identidad inicial inmutables. El código no se reasigna. No hay cambio de placa o traslado de instalación en este bloque.
- Catálogo paginado 50 filas, filtros de tipo, uso y estado. Auditoría de alta/baja con identificador y sitio, sin matrícula, código ni datos del conductor; catálogo restringido. La placa puede ser dato personal, no usar datos reales en sandbox.

## Límites y validación
Migración 047, tres RPC autenticadas, cuatro helpers sin ejecución directa. Pruebas SQL de aislamiento, permisos, opt-in, idempotencia, clasificación, normalización, duplicados, baja y auditoría; pruebas unitarias y smoke web. Pendientes Auth real, política de retención y pruebas de campo. No hay OCR, consulta de registro gubernamental, identificación de conductor, movimiento de vehículos ni control físico de acceso en F12.01. Próximo bloque propuesto: entradas y salidas.
