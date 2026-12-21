# F04.05 — Acta de cierre técnico de F04 para sandbox

## Estado y alcance

**CERRADA para sandbox.** F04.01–F04.05 integradas, autorización y CI acreditado en main. No es aprobación de producción ni piloto.

| Bloque | PR integrado | Evidencia CI en main | Migración |
| --- | --- | --- | --- |
| Consignas | [#12](https://github.com/CelizD/Seguridad-Vorantheus/pull/12) | [#50](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50698492306) | 012 |
| Bitácora | [#13](https://github.com/CelizD/Seguridad-Vorantheus/pull/13) | [#54](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50702801086) | 013 |
| Visitantes | [#14](https://github.com/CelizD/Seguridad-Vorantheus/pull/14) | [#58](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50704051266) | 014 |
| Incidentes | [#15](https://github.com/CelizD/Seguridad-Vorantheus/pull/15) | [#62](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50704842279) | 015 |

Las ejecuciones anteriores verifican dominio, PostgreSQL 16, TypeScript, build, smoke y PWA. No prueban autenticación contra Supabase real, hardware de guardias, ni seguridad de un despliegue real.

## Matriz de aceptación F04.05

| Control | Verificación prevista |
| --- | --- |
| RLS y mínimo privilegio | 7 tablas privadas sin grants de acceso a anon/authenticated/service_role; 19 RPC de aplicación solo authenticated; 7 helpers internos no ejecutables por esos roles; search_path explícito vacío en RPC SECURITY DEFINER |
| Operación transversal | Un guardia confirma consigna, abre turno, registra bitácora, entrada visitante e incidente; supervisor revisa y resuelve, guardia consulta estado, registra salida y cierre de turno |
| Idempotencia | Reenvíos exactos de consigna, bitácora, visitantes e incidentes sin duplicados; suites individuales cubren divergencia de payload |
| Separación | Dos empresas, dos puestos de una instalación y supervisor por ámbito; otro guardia no consulta reportes ajenos ni registra salida de visitante de otro puesto |
| Revocación | Tras fin de turno se rechazan nuevas escrituras operativas; suspensión bloquea las cuatro consultas |
| Integridad | Solo una entrada de bitácora, una visita cerrada, un incidente resuelto, dos transiciones, un acuse |
| Privacidad | Marcadores ficticios de texto y nombre no aparecen en details de auditoría; rutas privadas no cacheadas, fallback público PWA |
| Dependencias | Auditoría de paquetes de producción con npm audit, umbral alto; revisión de salida del CI |

## Reproducción

- npm test
- npm run typecheck
- npm run build
- npm run test:web
- npm run test:pwa
- npm run test:db:local
- ALLOW_DISPOSABLE_DB_TEST=1 npm run test:db (PostgreSQL 16 desechable)
- npm audit --omit=dev --audit-level=high

La suite transversal es tests/sql/f04_integral.sql. No se añade una migración de datos en F04.05. No ejecutar el arnés contra Supabase real.

## Riesgos y condiciones antes de piloto

- Alta real, invitaciones, usuarios, roles y pruebas con Supabase en sandbox dedicado; validar también revocación de sesión y cookies en teléfonos reales.
- Las pruebas SQL simulan identidad; smoke y PWA verifican rutas protegidas sin configuración, no un flujo autenticado íntegro vía navegador.
- Política de retención, corrección de registros y acceso a información personal aprobada por responsables. Sin documentos de identidad, biometría ni fotografías de visitantes en F04.
- Bitácora, consignas, visitantes e incidentes requieren conexión. Reintentos de RPC son idempotentes con el mismo UUID; un formulario recargado genera un UUID nuevo, por lo que se debe consultar el historial ante una respuesta incierta.
- Incidentes no sustituyen protocolos de emergencia ni generan alertas automáticas. Reapertura, adjuntos, comunicación y sincronización de estos módulos quedan fuera del MVP actual.
- Pruebas de concurrencia real con clientes independientes, límites de frecuencia, revisión de dependencias y configuración de entorno antes de exposición pública.
- No usar datos reales en pruebas ni afirmar ausencia de vulnerabilidades a partir de CI.

## Puerta de salida

1. CI del PR F04.05 aprobado, incluyendo suite transversal.
2. PR integrado con autorización y CI de main aprobado en el commit resultante.
3. Documentar evidencias finales y dejar pendientes de campo abiertos; solo entonces considerar F04 cerrada para sandbox.
4. F05: entrega/recepción de turnos, fotografías de ambos guardias, firmas y PDF maestro; no iniciar despliegue real por este cierre.

## Hallazgo de auditoría — CI #65

El CI #65 detectó una vulnerabilidad alta en la dependencia directa sharp 0.34.5. PostgreSQL y la suite transversal aprobaron. Se actualiza sharp a 0.35.6, ya presente en el lock como dependencia opcional de Next, consolidando los paquetes nativos y libvips de la misma versión a partir de sus registros e integridades existentes. No se deshabilita npm audit ni se usa audit fix --force. La corrección requiere nueva ejecución íntegra del CI, incluido procesamiento JPEG y PDF de rondines.

## Evidencia final de cierre

- [PR #16 fusionado](https://github.com/CelizD/Seguridad-Vorantheus/pull/16) en `e2b9e23148d997274ad411b43aea1c5623c11417`.
- [CI #66 de rama](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50707285789) y [CI #67 del PR](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50707289890): success.
- [CI #68 de main](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50707500238): success, jobs domain y postgres. 63/63 pruebas Node, cero vulnerabilidades reportadas por npm audit, TypeScript, build, smoke web, Chromium/PWA y PostgreSQL 16 con suite transversal aprobados.
- [Acta registrada en la conversación del PR #16](https://github.com/CelizD/Seguridad-Vorantheus/pull/16#issuecomment-7898643198).
- No autoriza producción; se conservan los límites y riesgos de piloto indicados arriba.
