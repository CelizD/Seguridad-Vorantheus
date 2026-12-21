# F17.05 — Auditoría integral y puerta de cierre formal
Estado: cerrado técnicamente el 2026-12-21 exclusivamente en sandbox. No se autoriza piloto ni producción.
F17.04 integrada mediante [PR #82](https://github.com/CelizD/Seguridad-Vorantheus/pull/82), [CI #338](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50884689670) y [CI #339 main](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50885043772) aprobados; commit `d6ce82a9e3b16c5190026601d62f3f6f5511c378`.
| Control | Evidencia automatizada acreditada |
| --- | --- |
| Contrato SQL | f17_contract.sql: cinco RPC SECURITY DEFINER con search_path vacío, grant authenticated exclusivo y volatilidad esperada; cuatro helpers no expuestos, seis fuentes/ledger privados RLS sin grants directos, trigger opt-in e índices válidos. |
| F17.01 | Catálogo fijo v1, tres indicadores, fuentes independientes, empresa activa, instalación propia, membresía y rol actual mediante indicator_definitions.sql. |
| F17.02/03 | indicator_values.sql: ventanas UTC 7/30, clasificación de rondines, límites temporales, valores exactos, cero/sin datos/fuente deshabilitada, serie diaria y total ponderado consistente; cobertura y mantenimiento sólo instantáneas. |
| F17.04 | Supresión umbral 5 del numerador/denominador/complemento y mantenimiento; proyección exacta; exportación sólo agregada y vinculada al ámbito; auditoría sin cifras, rollback, revocación. |
| F17.05 integral | f17_integral.sql: fallo sintético de auditoría impide emitir un reporte; preview no genera auditoría, admin autorizado, actor y detalles exactos, guard/tenant externo/identidad ausente denegados, admin suspendido denegado, sin efectos operativos. |
| Concurrencia | test-db-f17-concurrency.sh: PostgreSQL desechable, espera por bloqueo observada (revocación de miembro antes de exportar, exportación antes de deshabilitar módulo y revocación de fuente antes de exportar). |
| HTTP | smoke web sin configuración real: rechazo de origen ajeno, parámetros repetidos o extra, ventanas inválidas, cross-site, GET no permitido, errores no-store sin archivo. |
| Regresiones | CI domain/postgres: npm audit, tests, typecheck, build, smoke web, PWA y suites SQL completas. |
## Riesgos residuales
- El panel interno conserva agregados exactos y serie diaria para propietario/admin; el umbral 5 sólo se aplica al reporte portable. No evita inferencias por diferencia, observación temporal o acceso a otras fuentes; no se declara anonimización ni cumplimiento legal.
- Exportar registra emisión en DB, no recepción por navegador. Una copia descargada no se revoca ni se borra remotamente. No hay exportación masiva, ranking de personas, acciones automáticas, conexión QSS, alertas ni nuevos históricos de instantáneas.
- La lectura usa una instantánea de sentencia; exportación bloquea autorización, ámbito y módulos y recalcula antes de auditar. Las pruebas concurrentes verifican intercalaciones concretas, no garantizan ausencia total de carreras, revocación de tokens de Auth real, ni carga.
- No se añade migración: la auditoría ejercita 072–075; los fixtures son sintéticos y se prohíbe dirigir las pruebas a producción. La prueba integral revierte su trigger de fallo de auditoría y todos sus datos.
- Antes de piloto: probar Supabase Auth/Data API real, navegación autenticada y descarga real, revocación de sesiones, análisis de carga/consultas, abuso y límites, monitorización, restauración, retención, privacidad y reglas de acceso a copias. Requiere autorización independiente.
## Puerta de cierre acreditada
1. [PR #83](https://github.com/CelizD/Seguridad-Vorantheus/pull/83), [CI #342](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50885854618): domain y postgres aprobados con todos sus pasos, incluida la suite SQL integral y las tres carreras.
2. Fusión autorizada a main: commit `a055fac42ccec9680f4b5687061e7b0347139c02`. [CI #343 main](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50886502379): domain y postgres aprobados.
3. Cierre exclusivamente sandbox. Sin piloto, producción ni conexión real QSS; se mantienen riesgos residuales y restricciones. F17 completa los once módulos previstos de Fase 2 a nivel técnico sandbox. Siguiente módulo del roadmap: F18 — Activos y mercancías.
