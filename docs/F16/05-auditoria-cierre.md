# F16.05 — Auditoría integral y puerta de cierre
Estado: cerrado técnicamente el 2026-12-21 exclusivamente en sandbox. No se autoriza piloto, producción ni intercambio real con QSS.
F16.04 integrada mediante [PR #77](https://github.com/CelizD/Seguridad-Vorantheus/pull/77), [CI #317](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50860139628) y [CI #318 main](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50864673653) aprobados; commit `8f8ace8968b3dc04f0981d6471dec328e6b886d0`.
| Control | Evidencia requerida |
| --- | --- |
| Contrato de seguridad | f16_contract.sql: 4 tablas privadas RLS, 8 RPC SECURITY DEFINER con search_path vacío y grant authenticated exclusivo, 7 helpers privados, 8 triggers y 5 FK compuestas. |
| Configuración | 067: opt-in por empresa, autorización owner/admin, alcance instalación, estado desconectado, archivo definitivo. |
| Mapeo | 068: contrato v1 sintético, referencias acotadas, equipo registrado/no retirado, FK compuestas, inmutabilidad. |
| Simulación | 069: lote sintético acotado, huella privada, idempotencia, resultado agregado, auditoría transaccional, cero efectos. |
| Historial | 070: filtros, keyset acotado, proyección exacta, módulos vigentes, acceso a archivados y sin exposición de actores ni huella. |
| Integridad | 071: preflight no destructivo, marca interna de última actividad, límites cronológicos e inserciones bloqueadas tras el archivo. |
| Integral | f16_integral.sql: borrador → planta → activo → reconciliación → archivo → consulta; reintentos, rollback, intentos internos inválidos y ausencia de efectos. |
| Concurrencia | test-db-f16-concurrency.sh: PostgreSQL desechable, bloqueo observado en cuatro carreras (reconciliación duplicada, archivo primero, archivo con snapshot obsoleto y revocación de equipo). |
| Regresiones | Suites F16.01–04, dominio, auditoría dependencias, typecheck, build, smoke web y PWA. |
## Riesgos y límites
- La migración 071 valida historia existente y falla sin modificarla si hay inconsistencias. Actualiza sólo la marca privada de actividad, no las referencias ni recibos. Requiere revisión previa y ventana de mantenimiento fuera de sandbox.
- Una inserción confirmada cambia la versión de fila del borrador, incluso si el reloj coincide; la marca no es un contador ni se expone. No protege frente a superusuarios ni triggers deshabilitados. Los conteos son una instantánea, no estado actual o remoto.
- Los datos agregados pequeños aún pueden permitir inferencias; no equivale a anonimización. Huella SHA-256 privada usada para idempotencia, no cifrado ni anonimización. No se acredita retención, purga, restauración, carga, abuso, Auth real o funcionamiento en producción.
- Antes de cualquier conexión real: aprobación independiente de ambos productos y tenants, contrato real y versión, validación de planes, credenciales mínimas y revocables exclusivamente servidor, TLS/allowlist y SSRF, replay/idempotencia, límites, auditoría, política de retención y pruebas staging. No implementar ni activar en este bloque.
## Puerta de cierre acreditada
1. [PR #78](https://github.com/CelizD/Seguridad-Vorantheus/pull/78), [CI #321](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50865212967): domain y postgres aprobados, incluidos script de pruebas SQL, concurrencia y regresiones, npm audit, typecheck, build, smoke web y PWA.
2. Fusión autorizada a main: commit `681c79c080e3e739d527594ba045149bfc3b0314`; [CI #322 main](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50866300577) aprobado en ambos jobs.
3. Cierre sólo sandbox. Mantener QSS desconectado; avanzar a F17, Indicadores.
