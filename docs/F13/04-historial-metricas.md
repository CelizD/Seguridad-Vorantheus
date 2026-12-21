# F13.04 — Historial, métricas y privacidad de simulacros

F13.03 integrada; CI #248/#249 y [CI #250 main](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50830511890) aprobados. No se evalúa ni promete la respuesta a emergencias reales.

## Historial
- Ruta `/account/panic-drills/reports`, módulo opt-in, empresa activa; owner/admin y supervisor/monitor asignados por instalación. Guardia y otros roles no consultan historial.
- Periodo por fecha de registro UTC [desde, hasta), hasta 31 días; siete días por defecto. Filtro por instalación/puesto y estado; estado actual al consultar, no reconstrucción histórica. Paginación 50 filas con sentinela. El filtro de estado afecta coincidencias, no totales del periodo/puesto.
- Historial de registro, reconocimiento, escalamiento, revisión y cierre. Proyección explícita sin identidad del operador, actor de revisión, turno, solicitud, IDs de eventos, nombres, texto libre ni ubicación adicional. Identificadores de simulacro y puesto sí aparecen en consulta autorizada.
- Conteos de pendientes, reconocidos abiertos, cerrados, escalados, revisión pendiente/revisados y resultados. Reconocidos incluye cerrados. Los promedios en segundos son registro→reconocimiento, registro→cierre y escalamiento→revisión; sólo ejercicios con eventos, denominadores visibles, null sin muestras. No SLA.

## Exportación y privacidad
- POST `/api/panic-drills/metrics` requiere origen confiable, sesión y empresa seleccionada. SQL revalida owner/admin, empresa, instalación y módulo bajo bloqueo. JSON privado no-store, forma explícita/validada; no acepta campos extra ni descargas con filas.
- Sólo agregados del periodo y **toda la instalación**, sin filtro de puesto/estado; excluye filas, IDs de simulacros, operadores, turnos y eventos, y tiempos individuales. Promedio de cada métrica suprimido si su propio denominador es menor de cinco. Conteos y filtros siguen siendo sensibles; no es anonimización ni protección formal contra inferencia por diferencias. No compartir sin autorización ni usar datos reales en sandbox.
- Auditoría de exportación: actor en ledger, sitio, rango, modo y total, sin replicar identificadores personales. Descargar no equivale a compartir ni revocar la copia. No exportación masiva ni endpoints públicos.

Migración 055, dos RPC autenticadas y helper privado, sin nuevas tablas. Pruebas de filtros, alcance, límites, métricas, privacidad, rechazo de permisos, recibo y auditoría; regresiones web/PWA y concurrencia. Pendiente piloto: Auth real, privacidad/retención, carga y acceso operativo. F13.05 auditará de forma integral y formalizará el cierre de sandbox, sin activar emergencias reales.
