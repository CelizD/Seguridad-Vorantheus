# F15.05 — Auditoría integral y puerta de cierre
Estado: cerrado técnicamente el 2026-12-21 exclusivamente en sandbox. No se autoriza piloto ni producción.
F15.04 integrada: [PR #72](https://github.com/CelizD/Seguridad-Vorantheus/pull/72), [CI #292](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50844634854), [CI #293](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50844660157), commit `f43cfd0eb3fc8d3c17558124f3e67c53e2c797d8`; [CI #294 main](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50845688268) aprobado.
| Control | Evidencia automatizada |
| --- | --- |
| Contrato | f15_contract.sql: tres tablas privadas RLS, siete RPC SECURITY DEFINER con search_path vacío y grant authenticated exclusivo, ocho helpers privados, seis triggers, tres FKs compuestas y restricción cronológica. |
| Configuración | 062: opt-in, tipo y acción limitada, rol, alcance, idempotencia y archivo definitivo. |
| Evaluación | 063: reloj de servidor, fuente habilitada, cobertura confirmada/formularios/mantenimiento, resultado agregado inmutable, sin acción ni efecto, auditoría transaccional. |
| Revisión | 064: una decisión humana definitiva por resultado, sin autorización de ejecución; actor de sesión y auditabilidad. |
| Historial | 065: fechas UTC acotadas, keyset, métricas de toda la consulta, exclusión de fuentes deshabilitadas, proyección sin actores ni solicitudes. |
| Integridad | 066: preflight no destructivo, marca interna de última evaluación, inserción tras archivo, cronología de evaluación/revisión y archivo; nuevo estado de formulario para evitar mostrar recibo anterior como nuevo. |
| Integral | f15_integral.sql: regla → evaluación → revisión → archivo → historial, rollback, reintento, inserciones internas contradictorias y ausencia de efectos. |
| Concurrencia | test-db-f15-concurrency.sh sobre PostgreSQL real desechable: cinco carreras con bloqueo observado, evaluación duplicada, revisión incompatible, archivo antes de evaluar, archivo con snapshot obsoleto REPEATABLE READ y revocación del módulo fuente. |
| Regresiones | Cuatro suites F15 sobre migración 066, dominio, auditoría de dependencias, typecheck, build, smoke web y PWA. |
## Riesgos residuales y límites
- 066 bloquea y valida tablas; si encuentra inconsistencias falla sin corregir ni eliminar historia. Requiere revisión previa y ventana de mantenimiento fuera de sandbox. No se ejecutó en producción.
- La marca interna no se expone ni es contador; actualiza versión de fila en cada evaluación confirmada para serializar archivo y evaluación. Los triggers protegen integridad estructural, no reemplazan autorización ni protegen frente a superusuario o triggers deshabilitados. Reloj de servidor y revisión de desfase siguen siendo requisitos operativos.
- No existe motor de ejecución, programación, entrega, destinos externos, tareas, avisos ni emergencias. Los agregados describen simulaciones; no representan personas únicas, incidentes reales ni desempeño. No sustituyen decisiones o protocolos humanos.
- Grupos pequeños pueden permitir inferencias; no se garantiza anonimización. No se acredita retención/borrado definitivo, cumplimiento legal, carga, abuso, recuperación, autenticación real o funcionamiento en producción. Antes del piloto definir política de datos, acceso, retención, monitoreo y límites; validar en staging con autorización.
- La validación de roles usa Auth sintético y PostgreSQL desechable. El smoke PWA no acredita flujos reales autenticados ni dispositivos operativos.
## Puerta de cierre acreditada
1. Domain y postgres aprobados para [PR #73](https://github.com/CelizD/Seguridad-Vorantheus/pull/73), incluidos contrato, integral, regresiones y cinco carreras: [CI #296](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50846289131), [CI #297](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50846308470).
2. Fusión autorizada, commit `422e98261253d5b5a89e5d50c1d488512b3ccfbd`, [CI #298 main](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50847172468) aprobado.
3. Cierre sólo sandbox y no activar automatizaciones. Siguiente módulo independiente del roadmap: integraciones opcionales/QSS.
