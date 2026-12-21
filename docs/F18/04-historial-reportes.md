# F18.04 — Historial, seguimiento, privacidad y reportes autorizados

Migración 079. Alcance sandbox, pendiente de CI y auditoría integral F18.05.

- Propietario y administrador activos, organización activa, módulo asset_goods habilitado y sitio de la misma organización. Supervisores y operadores no reciben acceso histórico global.
- Historial por instalación y ventana UTC móvil de 7/30 días, hoy parcial; 50 registros por página, cursor fecha/recibo. No promete una instantánea congelada entre páginas. Sin folios, identificadores de pases, actor, turno ni solicitudes. Los nombres de referencia son de catálogo, no datos anónimos.
- El reporte cuenta observaciones por dirección y vínculo a pase; no suma cantidades de unidades incompatibles. Los estados de pases son los actuales de los emitidos en la ventana, no una reconstrucción histórica.
- Grupos positivos inferiores a cinco se suprimen; cero es ausencia de eventos. Incluye únicamente identificadores de organización e instalación como ámbito; sin totales, identificadores personales/de pases, folios ni detalle individual. La supresión no garantiza anonimato ni impide inferencias por comparación de ventanas; distribución externa de datos reales no autorizada.
- Exportación JSON vía POST del mismo origen, organización seleccionada, sesión confirmada, autorización vigente en base de datos, bloqueo del ámbito y auditoría transaccional. Sin cache; falla cerrada si no se puede auditar. No hay CSV, exportación individual, inventario, precio ni decisiones de acceso físico.
- Pruebas de proyección, cursor, aislamiento, permisos, supresión, exportación auditada. F18.05 debe verificar concurrencia, fallos, permisos integrales y piloto independiente.
