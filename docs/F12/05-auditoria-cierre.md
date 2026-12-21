# F12.05 — Auditoría integral y puerta de cierre

Estado: cerrada técnicamente exclusivamente para sandbox; no autoriza piloto ni producción.

F12.04: [PR #57](https://github.com/CelizD/Seguridad-Vorantheus/pull/57), [CI #234](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50825499771), [CI #235](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50825587057), integrada en `81e66248707e84190e8869885ed6391c4306fea4`; [CI #236 de main](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50826124999) aprobado.

| Control | Evidencia automatizada |
| --- | --- |
| Mínimo privilegio | f12_contract.sql: dos tablas privadas con RLS y sin grants de tabla/columna; 11 RPC SECURITY DEFINER con search_path vacío y ejecución autenticada; ocho helpers sin ejecución de roles API. |
| Catálogo | 047: identificación por jurisdicción, unicidad, idempotencia, baja irreversible, aislamiento y opt-in. |
| Entradas y salidas | 048: turno propio, puesto, confirmación física, relevo, presencia única y baja bloqueada mientras está presente. FK recíprocas diferidas. |
| Vínculo | 049: visita presente del mismo puesto, vínculo inmutable, obligatoriedad para uso visitante, rechazo de consulta obsoleta y duplicados. Salida independiente. |
| Reportes | 050: fechas UTC, filtros, ámbito, estado actual, límites y auditoría. 051: proyección explícita de campos de exportación también para RPC directa, y rechazo de campos inesperados en API. |
| Integración | f12_integral.sql: rollback forzado tras ingreso vinculado, sin fila, puntero ni evento; rechazo FK de presencia huérfana; reintentos, salida por relevo, exportación minimizada, baja sin pérdida de historial. |
| Concurrencia | Regresiones de cinco carreras de F12.02/03: doble entrada, salida/reentrada, entrada/baja, competencia de vínculo, salida de visita/entrada. |
| Web/PWA | Compilación, smoke y pruebas de shell PWA; el worker sólo almacena activos públicos. La operación vehicular requiere conexión. |

## Riesgos residuales
- Validar Auth real, permisos en staging, dispositivos, red interrumpida, accesibilidad y operación física; no hay control automático de barreras, OCR ni verificación de registros oficiales.
- Validar carga, coste, backups y recuperación; procedimiento de salida por otro puesto, módulo apagado y turno vencido requieren definición operativa. No se garantiza ausencia de toda carrera.
- Matrículas e identificadores pueden ser datos personales. Retención, purga, privacidad y acceso requieren política; no utilizar datos reales en sandbox. Exportación pseudonimizada, no anónima, hasta 500 filas, no revocable tras descarga. Reporte por entrada UTC máximo 31 días, estado actual, no reconstrucción histórica.
- No ejecutar arnés contra producción; usa DB desechable y simulación de Auth.

## Puerta de cierre
1. Aprobar domain y postgres del PR de F12.05 (contratos, regresiones y carreras).
2. Fusionar y confirmar CI de main; registrar SHA y ejecuciones en el acta.
3. Cerrar sólo para sandbox y conservar las restricciones de piloto. El próximo módulo en el roadmap es Pánico (tras validación); no activar funciones de emergencia sin validación explícita.

## Acta de cierre — 21/12/2026
- [PR #58](https://github.com/CelizD/Seguridad-Vorantheus/pull/58), integrado en `75c3259dac3f7f6b2da1b83d77a94eea8ebbad0d`.
- [CI #239 push](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50826746528), [CI #240 PR](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50826756166), [CI #241 main](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50827123825): domain y postgres aprobados.
- Puerta técnica cumplida para sandbox. Se mantienen riesgos y pendientes de piloto/producción.
