# F08.01 — Catálogo de equipo y activos

Módulo comercial 05 del roadmap. Candidato de sandbox; no constituye inventario físico certificado, gestión de almacén ni custodia.

- Migración 029: módulo opcional equipment desactivado por defecto para organizaciones existentes y nuevas. El propietario lo habilita desde Configuración empresarial.
- /account/equipment: instalación, categoría, nombre y código interno único por empresa, filtro de bajas y paginación por código (100 filas por página).
- Propietario y administrador registran y dan de baja; supervisor consulta exclusivamente instalaciones asignadas. Monitor, guardia, cliente externo y demás roles no tienen acceso a este catálogo inicial. La base verifica rol, empresa, módulo y ámbito.
- Reenvío exacto de alta activa devuelve la identidad existente; un código diferente en contenido o dado de baja no se reutiliza. La baja es definitiva en este incremento, conservando historial, y otorga recibo idempotente.
- Los movimientos de alta y baja se auditan sin copiar nombre ni código. RLS y revocación de grants directos protegen la tabla privada. No hay datos de personas, fotos, códigos QR públicos, geolocalización ni integraciones.

## Validación
SQL: tests/sql/equipment_catalog.sql comprueba alta, normalización, idempotencia, paginación, baja, módulo, rol, aislamiento de código, aislamiento de empresa e instalación, revocación y permisos de catálogo. El smoke web protege la ruta sin autenticación. El CI debe pasar completo antes de integrar.

## Pendientes
F08 posteriores: definir entrega, devolución, identificación, estado físico, mantenimiento y relación con turnos/relevos; no se marcan implementados. Validar autenticación, permisos concurrentes y operación real de staging con datos ficticios. No se despliega ni se conecta infraestructura.

Integrada a main mediante PR #34; CI #145, #146 y #147 aprobados. Custodia y estado físico se incorporan en F08.02.
