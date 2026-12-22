# F22.05 — Auditoría integral, concurrencia y puerta de cierre técnico comercial

Estado: en validación backend/sandbox. Migración 097, posterior a 096. La aprobación de este PR no autoriza producción, datos reales, compromisos contractuales, facturación, cobros ni integración externa.

## Evidencia previa
- F22.01: PR #106 integrado; CI #433/#434 y main #435.
- F22.02: PR #107 integrado; CI #438/#439 y main #440.
- F22.03: PR #108 integrado; CI #443/#444 y main #445.
- F22.04: PR #109 integrado, CI #450/#451; cabeza auditada `afaa3d9e40f2aadfbdb3499041ec184124e8e881`. Fusión squash `fc90d51547f224e7c514b94bf5fbba0122dc033c`. Corregida la etiqueta de observación y vencimiento después de bloqueos; cuatro carreras, pruebas de privacidad y exportación.

## Matriz de aceptación
| Control | Evidencia |
| --- | --- |
| Opt-in, aislamiento de clientes, inmutabilidad de catálogo y auditoría | tests/sql/commercial_service_references.sql |
| Borradores y versiones, aritmética exacta, replay, FK de cabecera, retiro | tests/sql/commercial_proposal_drafts.sql |
| Revisión independiente, autorización interna, caducidad UTC, reintento, cambios, auditoría | tests/sql/commercial_proposal_review.sql |
| Historial, grupos pequeños, separación de moneda/unidad, cota 1000, exportación | tests/sql/commercial_reports.sql |
| 12 RPC públicas, 11 helpers privados, search_path, volatilidad, grants, RLS, triggers y FK de scope | tests/sql/f22_contract.sql |
| Estados equivalentes, 53 versiones y paginación, grupos de 5, importes no cruzados, inserciones internas inválidas, auditoría | tests/sql/f22_integral.sql |
| Carreras de catálogo, versiones, decisiones, revocación y exportación | scripts/test-db-f22*-concurrency.sh |
| Dos carreras nuevas: inserción interna contra revisión nueva y contra retiro | scripts/test-db-f22-integrity-concurrency.sh |
| Dominio, dependencias, tipos, compilación, web/PWA, PostgreSQL | CI habitual |

## Hardening 097
- Un único helper privado inmutable aplica la precedencia superseded > reference_retired > expired > decisión registrada; rechaza datos nulos, fechas no finitas y decisiones inválidas. Lo consumen lectura puntual, historial e indicadores. No cambia firmas públicas ni añade tablas o permisos.
- El trigger de inserción de decisiones también adquiere locks de gestor, referencia y cabecera en el orden del RPC y relee cabecera después del bloqueo. Mantiene separación de actores, revisión vigente, cronología y no mutabilidad. Defensa contra futuras rutinas internas que no reproduzcan el protocolo; no limita a DBA privilegiado.
- Auditoría AFTER INSERT de decisiones: el RPC conserva idempotencia y la inserción efectiva crea un único evento, incluso para una rutina interna válida; si falla el evento se revierte la decisión. La prueba incluye una inserción interna válida y una falla de auditoría. Sin cambio de payload ni permisos.
- Fecha de observación inválida rechazada aun para cliente sin propuestas. Los contratos verifican el vínculo real de cada trigger y FK (origen/destino).
- Ambos runners incluyen contrato y suite integral; PostgreSQL real ejecuta el conjunto de carreras con base desechable.
- La puerta de cierre requiere CI completo de la cabeza auditada, integración y CI de main posterior, con acta de evidencia; no se declara cierre hasta verificarlos.

## Riesgos residuales
Cierre exclusivamente backend/sandbox; faltan piloto, UI/accesibilidad comercial, autorización Data API real, políticas de retención y privacidad, pruebas de carga y revisión legal. Grupo mínimo de cinco propuestas no equivale a anonimización: gestores autorizados pueden comparar resultados repetidos. Límite 1000; no hay datos fiscales/contratos/facturas/pagos. Fecha y snapshot son observación, no vigencia garantizada después de la respuesta; bajo transacciones repetibles snapshot puede ser anterior. Exportación es JSON auditado en la transacción, no prueba de recepción externa; no se puede retirar una copia entregada. Pruebas de carreras específicas no prueban todos los intercalados. No habilitar producción ni datos reales sin evaluación adicional.
