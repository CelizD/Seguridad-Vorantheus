# F12.04 — Seguimiento, historial y reportes autorizados

Ruta /account/vehicles/reports. Empresa activa, módulo habilitado, propietario/administrador o supervisor con instalación asignada. Consulta historial de entradas, salidas, duración, clasificación, puesto, vínculo y estado de validación. Sin nombres de visitantes ni identidad de operadores. No se filtran matrículas por URL.

Periodo de entrada UTC [desde, hasta), máximo 31 días; por defecto siete días incluyendo hoy. Totales del periodo según instalación, puesto, tipo y uso; el estado filtra coincidencias. Presencia actual incluye entradas abiertas anteriores al periodo y no depende del filtro de estado. "Con salida registrada" cuenta entradas del periodo ya cerradas, no salidas ocurridas en el periodo. Estado al consultar, no reconstrucción histórica. Paginación de 50 filas. La duración de una estancia abierta se calcula al consultar.

Exportación POST, origen confiable y contexto seleccionado, sólo propietario/administrador, máximo 500 filas sin truncar. JSON privado sin caché y auditoría de filtros y número de filas. Excluye placas, códigos internos, jurisdicción e identificadores de visita, incluye IDs de movimiento/vehículo y datos operativos: no es anónimo. Sin envío automático ni exportación por lote. Migración 050: dos RPC autenticadas y helper privado sin acceso directo.

Pruebas SQL de estados, totales, filtros, alcance, módulo deshabilitado, registros anteriores, presencia fuera de periodo, límite de exportación y auditoría; unitarias y smoke web. Auth real, pruebas operativas, política de retención y rendimiento de volumen en staging pendientes.
