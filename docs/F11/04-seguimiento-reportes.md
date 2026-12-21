# F11.04 — Historial, seguimiento y reportes autorizados

Ruta: /account/visitors/preregistration/reports. Sólo con el módulo prerregistro activo, empresa activa y rol owner/admin/supervisor con acceso a instalación. La instalación y puesto siempre se validan en servidor. El guardia y el cliente no acceden al reporte. La consulta contiene nombre declarado, motivo, ventana, estado calculado y horarios reales de entrada y salida vinculadas; el historial de invitaciones conserva trazabilidad sin divulgar referencia ni hash.

Periodo por inicio de ventana UTC, [desde, hasta), máximo 31 días, por defecto últimos siete días UTC incluyendo hoy. Estados actuales (no corte histórico): programada, en ventana, vencida sin llegada registrada, cancelada, presente, salió. Totales sobre instalación, periodo y puesto; filtro de estado sólo limita resultados y conteo coincidente. Paginación de 50 filas con orden determinista. Visitas manuales se consultan en su registro independiente.

Exportación POST con origen confiable y empresa seleccionada, sólo owner/admin, máximo 500 coincidencias; consulta transaccional y auditoría antes de devolver JSON privado sin caché. Reduce filtros si rebasa límite; nunca entrega reporte parcial. No incluye nombres de visitantes, referencias, hashes, correos ni documentos; incluye identificadores y horarios operativos (no es anónimo). No se exporta automáticamente ni se envía fuera de la plataforma.

Migración 045, dos RPC públicas autenticadas, helper privado. Pruebas de resumen, entrada/salida, filtros, paginación, permiso, aislamiento, módulo deshabilitado, exportación limitada y auditoría. Validación operativa con datos ficticios en staging pendiente.
