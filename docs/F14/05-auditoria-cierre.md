# F14.05 — Auditoría integral y puerta de cierre

Estado: cerrado técnicamente el 2026-12-21 exclusivamente en sandbox. No se autoriza piloto ni producción; la comunicación no sustituye protocolos de emergencia.

F14.04 integrada: [PR #67](https://github.com/CelizD/Seguridad-Vorantheus/pull/67), [CI #270](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50837999845), [CI #271](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50838016579), commit `2e7acc562b092553ff6baacfa48a3da298a39ce9`; [CI #272 main](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50838434431) aprobado.

| Control | Evidencia automatizada |
| --- | --- |
| Mínimo privilegio | f14_contract.sql: tres tablas privadas RLS, sin privilegios de los roles API; nueve RPC SECURITY DEFINER con search_path vacío y acceso authenticated; doce helpers privados, seis triggers, FKs compuestas y versión. |
| Catálogo | 057: módulo deshabilitado por defecto, alcance de empresa/instalación, alta idempotente y archivo definitivo auditado. Código no reutilizable. |
| Mensajes | 058: identidad y rol de sesión, autorización de categoría, cuerpo acotado, reintento sin duplicados, auditoría sin contenido, mensajes inmutables y hilos paginados. |
| Acuses | 059: confirmación explícita personal, prohibición de autoacuse, pendientes personales acotados, seguimiento agregado del autor/administrador sin lista de lectores. La vista no marca lectura. |
| Historial | 060: personal por defecto, ámbito instalación sólo gestor; archivados sólo metadatos de gestor; filtros UTC, cursor validado, proyección exacta, auditoría de consultas sin contenido. |
| Integridad | 061: preflight de coherencia sin reparación ni eliminación automática; triggers de inserción y archivo, cronología del canal/mensaje/acuse, categoría autorizada y rechazo de eventos tras archivo. Bloqueo exclusivo del canal en escrituras y versión monotónica por cambio para detectar snapshots obsoletos. La versión interna no es un contador de mensajes. |
| Integral | f14_integral.sql: alta → publicación → consulta → confirmación → historial → archivo → historial de metadatos; rollback completo incluyendo versión y auditoría; reintentos, inserciones internas contradictorias y archivo retrodatado rechazados. |
| Regresiones | Reejecución de las cuatro suites de comunicación sobre 061, más dominio, build, smoke web y PWA. Tres carreras de mensaje y tres de acuse de incrementos anteriores, dos nuevas carreras REPEATABLE READ de archivo tras mensaje/acuse comprometidos. Verifican bloqueo real y reintento en transacción nueva; no representan prueba de carga. |

## Riesgos residuales y decisión
- La migración 061 toma bloqueos y valida el historial existente. Si encuentra inconsistencias, falla sin reparar; requiere revisión manual y ventana de mantenimiento antes de aplicar en otro entorno. No se aplicó en producción.
- Los triggers protegen invariantes estructurales incluso en escrituras internas accidentales. No constituyen control contra superusuarios, desactivación de triggers ni rutinas privilegiadas que suplanten identidades; autorización de RPC y auditoría siguen siendo la frontera normal.
- El bloqueo exclusivo serializa escrituras por canal; capacidad, latencia, límites de frecuencia y abuso, carga, recuperación ante fallos, Auth real, dispositivos y redes requieren validación. No habilitar datos reales en sandbox.
- Sin destinatarios individuales, entrega real, push, tiempo real, emergencia ni prestación de SLA. El acuse representa una acción explícita, no comprensión ni entrega a todos. Los participantes actuales ven el hilo activo completo; una revocación no borra información ya vista.
- Los metadatos y los conteos de grupos pequeños pueden revelar información; no se garantiza anonimización. No existe retención definitiva, borrado/redacción, moderación, exportación ni política legal acreditada. Antes de piloto acordar privacidad, clasificación de datos, retención, acceso, abuso, auditoría y procedimientos humanos, y validarlos en staging.

## Puerta de cierre acreditada
1. Domain y postgres del PR aprobados, incluidas regresiones y carreras.
2. Fusionado y CI de main aprobado. [PR #68](https://github.com/CelizD/Seguridad-Vorantheus/pull/68), [CI #274](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50839020913), [CI #275](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50839039375), commit `33ef20ff636f54d0d83d1943408ec0de5ec8da92` en main y [CI #276](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50839413462) aprobados (domain y postgres, 2026-12-21).
3. Cierre exclusivamente sandbox; piloto y producción bloqueados. F15 Automatización tiene alcance independiente.
