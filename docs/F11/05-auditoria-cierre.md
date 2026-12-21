# F11.05 — Auditoría integral y puerta de cierre de F11

Estado: F11 cerrada técnicamente para sandbox. No autoriza piloto ni producción.

F11.04: [PR #52](https://github.com/CelizD/Seguridad-Vorantheus/pull/52), [CI #218](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50750408108), [CI #219](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50750416921), integrado en `8622ee928fa138bc4341ccacdb3ae940d685fbad`.

## Matriz de aceptación

| Control | Evidencia |
| --- | --- |
| Mínimo privilegio | f11_contract.sql: tres tablas privadas con RLS y sin grants directos de tabla/columna; 15 RPC con SECURITY DEFINER, search_path vacío y EXECUTE sólo authenticated; nueve helpers privados sin EXECUTE para roles API. |
| Prerregistro y referencia | Pruebas 042/043: ventana, ámbito, inmutabilidad, cancelación, revocación/reemisión, cuota, hash SHA-256, no referencia en historial, rol supervisor lectura. |
| Llegada y salida | Pruebas 044 e integral: turno confirmado, referencia válida y confirmación; idempotencia, no duplicados, registro manual independiente, salida en el registro existente. |
| Consistencia de datos | 046: FK recíproca diferida, vínculo scoped existente, no se puede confirmar sin ambas filas, salida vinculada irreversible; integral fuerza un rollback y prueba que no queda marcador, visita o auditoría; rechaza huérfano mediante SET CONSTRAINTS ALL IMMEDIATE. |
| Historial y reporte | Pruebas 045: estados, filtros, paginación, permisos, módulo apagado, ámbito, máximo 500, exportación auditada sin nombres, referencias ni hashes; smoke web valida ruta y rechazo del origen no confiable. |
| Concurrencia | Cinco carreras reales, con bloqueo observado por pg_blocking_pids: doble entrada, revocación vs llegada, reintento idéntico, cancelación vs llegada, llegada vs cancelación REPEATABLE READ. Aserciones tras commit. |
| Interfaz | Guardar referencia sólo durante la consulta/confirmación, limpiar tras respuesta terminal o consulta fallida; conservar al reintentar un fallo indeterminado. No garantiza borrado seguro de memoria del navegador. |

## Riesgos residuales y pendientes de piloto
- Auth real en staging aislado, cámara y QR en dispositivos, redes interrumpidas, flujos de accesibilidad y recuperación de incidentes.
- Validar políticas de retención, acceso y purga, respaldo/restauración, carga, límites de consulta y costos. No usar datos personales reales en sandbox. No se declara cumplimiento legal.
- La referencia no certifica identidad ni autoriza por sí sola; se requiere confirmación presencial conforme al procedimiento del puesto. Sin enlaces públicos, envío automático, captura documental, modo offline ni control físico automático.
- Reportes de estados actuales, no reconstrucción temporal de estado; fecha por inicio de ventana UTC, 31 días máximo. Exportación JSON de hasta 500 filas, sin nombres, pero incluye identificadores y horarios (no anónimo). Las descargas ya efectuadas no son revocables.
- Las carreras verificadas no equivalen a prueba de carga ni ausencia de toda carrera. El arnés sólo es para DB desechable con shim Auth; no ejecutar contra producción.

## Puerta de cierre
1. Aprobar domain y postgres de F11.05, incluidas las cinco carreras y regresiones.
2. Fusionar y aprobar CI de main posterior, registrar SHA y ejecuciones en acta.
3. Cerrar sólo para sandbox; mantener pendientes de piloto. Siguiente módulo del roadmap: vehículos (F12).

## Acta de cierre
- [PR #53](https://github.com/CelizD/Seguridad-Vorantheus/pull/53) fusionado: `81b4f56651c0a637c4c398016d980c9a4672f769`.
- [CI #221 push](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50751308759), [CI #222 PR](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50751325388), [CI #223 main](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50751935209): domain y postgres aprobados, incluyendo cinco carreras independientes, contrato de seguridad y rollback integral.
- Puerta técnica cumplida exclusivamente para sandbox. Mantener pendientes de piloto y producción.
