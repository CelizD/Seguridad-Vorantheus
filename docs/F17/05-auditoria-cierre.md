# F17.05 — Auditoría integral y puerta de cierre formal
Estado: en validación para cierre técnico exclusivamente en sandbox. No se autoriza piloto ni producción.
F17.04 integrada mediante [PR #82](https://github.com/CelizD/Seguridad-Vorantheus/pull/82), [CI #338](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50884689670) y [CI #339 main](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50885043772) aprobados; commit `d6ce82a9e3b16c5190026601d62f3f6f5511c378`.
| Control | Evidencia automatizada exigida en este PR |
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
## Puerta de cierre pendiente
1. Acreditar todos los trabajos y pasos CI del PR de F17.05 (incluidas las tres carreras y los contratos).
2. Fusionar sólo tras CI aprobado y autorización; validar CI de main y registrar evidencia exacta.
3. Emitir acta final para sandbox, mantener QSS desconectado. La fase 3 queda sujeta al roadmap y a nuevo alcance autorizado.
