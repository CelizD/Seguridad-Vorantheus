# F18.05 — Auditoría integral, pruebas de seguridad y puerta de cierre formal
Estado: cerrado técnicamente el 2026-12-21 exclusivamente en sandbox. No se autoriza piloto ni producción.

F18.04 integrada mediante [PR #88](https://github.com/CelizD/Seguridad-Vorantheus/pull/88), [CI #362](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50894064555) aprobado, commit `a3092f166b3221f03220e86c94e88207e2b3e2ab`. [CI #363 main](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50894461248): aprobado.

| Control | Evidencia automatizada acreditada |
| --- | --- |
| Contrato SQL | f18_contract.sql: 14 RPC públicas con SECURITY DEFINER, search_path vacío, volatilidad y grants; 10 helpers privados; tres tablas de bienes y fuentes RLS sin acceso directo; opt-in, triggers, índices y FKs recíprocas. |
| F18.01 | goods_catalog.sql: catálogo por empresa/instalación, opt-in, unidades y tipos acotados, alta idempotente, retiro irreversible y auditoría. |
| F18.02 | goods_movements.sql: observación por turno confirmado propio, idempotencia, documentación mínima, cantidades discretas, inmutabilidad y aislamiento. |
| F18.03 | goods_authorizations.sql: pases exactos por puesto, vigencia, revocación, consumo único, vínculo recíproco, no retroactivo, reintentos, rollback y proyecciones acotadas. |
| F18.04 | Historial 7/30 días UTC y paginación; reportes por dirección/vínculo y estado actual de pases; supresión de 1–4, cero explícito y exportación auditada/minimizada. |
| F18.05 integral | f18_integral.sql: rechazo sintético de auditoría de consumo y reporte; rollback de movimiento, pase y auditoría; reintento idempotente; 53 registros y límite de página; grupo exacto >=5 y pequeño suprimido; actor/contexto/metadata; guardia, supervisor, tenant externo, JWT ausente, admin suspendido y módulo deshabilitado denegados. |
| Concurrencia | test-db-f18-concurrency.sh: espera por bloqueo observada, dos actores compiten por el mismo pase, revocación previa a consumo, suspensión previa a exportar y exportación previa a deshabilitar módulo. Base desechable y fixtures sintéticos exclusivamente. |
| HTTP | Smoke web F18.04: origen ajeno, parámetros duplicados/extra, ventana inválida, cross-site, GET denegado, no-store y ausencia de archivo en error. |
| Regresión | CI domain/postgres: npm audit, tests, typecheck, build, web, PWA, suites SQL existentes e integral/concurrente. |

## Riesgos residuales y alcance
- Los movimientos son observaciones administrativas independientes. No forman inventario, cadena de custodia completa, prueba de propiedad, inspección documental ni permiso físico automático. Pases requieren procedimiento humano externo. No se almacena foto, firma, precio ni documento completo.
- Historial interno muestra cantidades y códigos de catálogo; usuarios autorizados pueden inferir detalles. El reporte oculta grupos pequeños, pero no evita inferencias por diferencias entre ventanas u otras fuentes; no es anonimización ni certificación legal.
- Exportación audita la emisión en DB, no recepción del archivo. Las copias descargadas no se revocan ni eliminan remotamente; la política de retención/borrado y acceso a copias requiere revisión independiente.
- La concurrencia verifica cuatro intercalaciones concretas y no garantiza ausencia de todas las carreras, carga o abuso. La auditoría no cambia migraciones 076–079 ni habilita fuentes externas o datos reales.
- Antes de piloto: verificar Supabase Auth/Data API y revocación reales, navegador autenticado y descarga autorizada, retención, monitoreo, recuperación, carga, pruebas de abuso y revisión de privacidad/procedimientos. Requiere autorización independiente.

## Puerta de cierre acreditada
1. [PR #89](https://github.com/CelizD/Seguridad-Vorantheus/pull/89), [CI #365](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50895132861): domain y postgres aprobados; 127/127 pruebas de dominio, npm audit sin vulnerabilidades detectadas, typecheck, build, web y PWA. Logs acreditan contrato de 14 RPC y diez helpers, pruebas integrales de rollback, paginación, privacidad, revocación y auditoría, y cuatro carreras concurrentes.
2. Fusión autorizada a main: commit `5b4cb054c5782647e25ecc1f7fdd9e67e1b12366`. [CI #366 main](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50895661504) aprobado en ambos trabajos.
3. Cierre exclusivamente sandbox. Se conservan riesgos residuales y restricciones; sin piloto, producción ni conexión QSS. Siguiente módulo: F19 — Paquetería.
