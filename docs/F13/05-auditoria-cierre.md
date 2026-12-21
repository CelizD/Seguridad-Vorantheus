# F13.05 — Auditoría integral y puerta de cierre

Estado: cerrado técnicamente el 2026-12-21 exclusivamente para sandbox y simulacros. No autoriza piloto ni producción. No existe servicio de alerta real ni se acredita atención de emergencias.

F13.04 integrada: [PR #62](https://github.com/CelizD/Seguridad-Vorantheus/pull/62), [CI #251](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50831142109), [CI #252](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50831166257), commit `3d0d16541da1adf67060cee48319ae24b9c77e3c`; [CI #253 main](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50831500770) aprobado.

| Control | Evidencia automatizada |
| --- | --- |
| Mínimo privilegio y modalidad | f13_contract.sql: cuatro tablas privadas con RLS y sin grants directos, ocho RPC SECURITY DEFINER con search_path vacío y EXECUTE autenticado, siete helpers privados; CHECK de simulation y sin otras RPC de pánico. |
| Registro | 052: módulo deshabilitado inicialmente, turno confirmado, alcance, un simulacro por turno, confirmación explícita, recibo idempotente sin despacho. |
| Reconocimiento | 053: humano independiente, rol y asignación vigentes, estados monotónicos, FK al reconocimiento, auditoría atómica. |
| Escalamiento | 054: solicitud por rol interno, revisión independiente, cierre bloqueado mientras está pendiente y resultado needs_review obligatorio si requiere seguimiento. Versionado de workflow para snapshots obsoletos. |
| Integridad DB | 056: preflight de coherencia existente sin cambios destructivos, triggers de inserción con bloqueo y versionado, independencia y cronología, rechazo de cierre contradictorio o escalamiento tras cierre incluso en escritura interna. No protege contra un superusuario que desactive triggers. |
| Reportes y privacidad | 055: historial por instalación y periodo UTC; agregados sin filas/personas/turnos/eventos, promedios suprimidos con menos de cinco muestras, exportación sólo owner/admin auditada y no-store. |
| Integral | f13_integral.sql: fuerza rollback de registro→reconocimiento→escalamiento→revisión→cierre→exportación; no quedan recibos, versión ni auditoría. Reintento y exportación final; intentos internos de auto-reconocimiento, retrodatación, auto-revisión, cierre pendiente o falso y escalamiento tras cierre rechazados. |
| Concurrencia | Cuatro carreras PostgreSQL de F13.02/03 con bloqueo observado: reconocimientos y cierres duplicados, escalamiento/cierre en ambos órdenes con REPEATABLE READ. No es prueba de carga ni ausencia de toda carrera. |
| Web/PWA | Smoke de rutas protegidas, origen y no-store de descarga; regresiones de shell PWA. Los ejercicios requieren conexión, no hay cola de alertas. |

## Riesgos residuales y decisión
- Sólo ejercicios de entrenamiento; ninguna notificación, sonido, despacho, envío externo, geolocalización, botón de emergencia, SLA ni recepción en tiempo real. Un recibo únicamente certifica almacenamiento, no atención humana.
- Auth real, dispositivos, accesibilidad, redes, pérdida de conexión, recuperación, escalamiento humano, interoperabilidad, capacidad, privacidad/retención y operación en staging siguen pendientes. No usar datos reales en sandbox. Una revisión sin otro actor elegible queda pendiente hasta resolver la asignación.
- Exportaciones agregadas de toda la instalación por periodo máximo 31 días, estados actuales, no reconstrucción histórica. Pueden revelar conteos pequeños o inferencias por diferencias; no anonimización. Copias descargadas no revocables. No se acredita cumplimiento legal.
- Los tiempos de simulacro no son tiempos garantizados de atención real. Antes de cualquier piloto real se requiere decisión explícita, protocolos humanos aprobados, responsabilidades, canales alternos, validación técnica y operativa independiente y revisión de privacidad. No se abre un piloto mediante el cierre de F13.

## Puerta de cierre acreditada
1. CI del PR aprobado: domain y postgres, incluidas regresiones y carreras.
2. Fusionado y CI de main aprobado. [PR #63](https://github.com/CelizD/Seguridad-Vorantheus/pull/63), [CI #254](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50832054952), [CI #255](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50832086621), commit `afd5ef7e756d08b623e0a13eb90733136436a05e` en main y [CI #256](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50832995291) aprobados (domain y postgres, 2026-12-21).
3. F13 cerrada para sandbox/simulacros; sigue bloqueada la activación real. F14 Comunicación tiene alcance independiente.
