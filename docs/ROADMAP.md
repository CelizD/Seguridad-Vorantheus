# Plan de desarrollo

## MVP: 16 módulos

01 Gestión multiempresa; 02 Personal y credenciales; 03 Asistencia y turnos; 06 Rondines digitales; 07 Bitácora y consignas; 08 Entrega y recepción; 11 Visitantes (captura manual); 16 Centro de monitoreo (última ubicación); 17 Incidentes; 21 Evidencias y privacidad (ocultamiento manual); 22 PDF de rondín y maestro; 25 PWA y modo sin conexión; 26 Portal cliente (consulta); 30 Staff y auditoría inicial; 31 Configuración empresarial (roles fijos); 32 Generador QR.

### Entregas del MVP

| Incremento | Alcance |
| --- | --- |
| F01.01 | Base multiempresa, sitios, puestos, membresías y permisos RLS |
| F01.02 | Autenticación, onboarding autorizado, invitaciones y selección de empresa |
| F01.03 | Panel Staff, auditoría, configuración empresarial y administración |
| F02.01 | PWA instalable, pantalla offline pública y cola de diagnóstico con recibo |
| F02.02 | Personal y credenciales digitales |
| F02.03 | Asistencia y gestión de turnos |
| F02.04 | Sincronización operativa, conflictos y validación de campo |
| F03.01 | Puntos de control, QR revocables, impresión y recorridos versionados |
| F03.02 | Ejecución de rondines en turno, escaneo ordenado y GPS puntual |
| F03.03 | Evidencias, ocultamiento manual y PDF por rondín (≤ 5 MB) |
| F03.04 | Sincronización de rondines y pruebas integrales |
| F04.01 | Consignas operativas y confirmaciones de lectura |
| F04.02 | Bitácora digital |
| F04.03 | Visitantes (captura manual) |
| F04.04 | Registro de incidentes |
| F04.05 | Auditoría transversal y cierre técnico de F04 para sandbox |
| F05.01 | Núcleo de relevos: preparación, recepción preliminar y supervisión |
| F05.02 | Fotografías protegidas de ambos guardias |
| F05.03 | Firmas operativas de entrega y recepción |
| F05.04 | PDF maestro del turno |
| F05.05 | Validación integral y cierre |
| F06.01 | Centro de monitoreo operativo por instalación y puesto |
| F06.02 | Última ubicación puntual, sin seguimiento continuo |
| F06.03 | Portal del cliente con permisos propios |
| F06.04 | Alertas y estadísticas operativas |
| F06.05 | Validación integral y preparación del piloto |

## Fase 2 (11 módulos)

04 Cobertura; 05 Equipo y activos; 09 Supervisiones; 10 Formularios configurables; 12 Prerregistro; 13 Vehículos; 18 Pánico (tras validación); 20 Comunicación; 23 Automatización; 24 Integraciones/QSS; 27 Indicadores. Ampliar también los módulos del MVP: OCR de INE, detección de placas, geocercas y roles personalizados cuando corresponda.

### F07 — Cobertura (cierre técnico sandbox)

| Incremento | Alcance |
| --- | --- |
| F07.01 | Dotación mínima y cobertura actual |
| F07.02 | Calendario semanal y proyección de cobertura |
| F07.03 | Solicitud y aprobación de sustituciones |
| F07.04 | Ausencias administrativas y alertas |
| F07.05 | Auditoría integral y cierre técnico para sandbox (CI #140/#141) |

### F08 — Equipo y activos (cierre técnico sandbox)

| Incremento | Alcance |
| --- | --- |
| F08.01 | Catálogo de equipos por instalación, alta y baja auditadas |
| F08.02 | Asignación a guardias o puestos, entrega, devolución y custodia |
| F08.03 | Mantenimiento preventivo/correctivo y disponibilidades administrativas |
| F08.04 | Extravíos, recuperación y bloqueo administrativo |
| F08.05 | Auditoría integral, concurrencia y cierre técnico sandbox (CI #159/#160/#161) |

### F09 — Supervisiones (cierre técnico sandbox)

| Incremento | Alcance |
| --- | --- |
| F09.01 | Registro de supervisiones por instalación y checklist fijo (CI #163/#164/#165) |
| F09.02 | Planificación y seguimiento de visitas (CI #166/#167/#168) |
| F09.03 | Hallazgos y acciones correctivas (CI #169/#170/#171) |
| F09.04 | Evidencias e historial (CI #172/#173/#174) |
| F09.05 | Auditoría integral, concurrencia y cierre técnico sandbox (CI #175/#176/#177) |

### F10 — Formularios configurables (cierre técnico sandbox)

| Incremento | Alcance |
| --- | --- |
| F10.01 | Motor de formularios y plantillas versionadas (CI #181/#182) |
| F10.02 | Captura operativa de respuestas y registros inmutables (CI #187/#188) |
| F10.03 | Asignación y distribución de formularios (CI #191/#192) |
| F10.04 | Consulta, evidencias y exportación autorizada (CI #195/#196) |
| F10.05 | Auditoría integral, concurrencia y cierre técnico sandbox (CI #201/#202/#203) |

### F11 — Prerregistro de visitantes (cierre técnico sandbox)

| Incremento | Alcance |
| --- | --- |
| F11.01 | Registro anticipado, ventana de llegada y cancelación |
| F11.02 | Referencias de invitación revocables y consulta operativa |
| F11.03 | Validación de llegada y vínculo transaccional con registro de visitantes |
| F11.04 | Historial, seguimiento y reportes autorizados |
| F11.05 | Auditoría integral y cierre técnico sandbox (CI #221/#222/#223) |

### F12 — Control de vehículos (cierre técnico sandbox)

| Incremento | Alcance |
| --- | --- |
| F12.01 | Registro y clasificación de vehículos por instalación |
| F12.02 | Registro operativo de entradas y salidas |
| F12.03 | Validación de accesos y vinculación con visitantes |
| F12.04 | Seguimiento, historial y reportes autorizados (CI #234/#235) |
| F12.05 | Auditoría integral y cierre técnico sandbox (CI #239/#240/#241) |

### F13 — Pánico (cierre técnico sandbox, sólo simulacros)

| Incremento | Alcance |
| --- | --- |
| F13.01 | Fundamentos, simulacros opt-in y registro privado (CI #242/#243) |
| F13.02 | Flujo de atención de simulacros: recepción, reconocimiento humano y cierre (CI #245/#246) |
| F13.03 | Escalamiento y seguimiento de pruebas, revisión independiente y cierre condicionado (CI #248/#249) |
| F13.04 | Historial y métricas de simulacros, exportación agregada y privacidad (CI #251/#252) |
| F13.05 | Auditoría, pruebas de fallos y cierre técnico sandbox (CI #254/#255/#256; piloto no autorizado) |

### F14 — Comunicación (cierre técnico sandbox)

| Incremento | Alcance propuesto |
| --- | --- |
| F14.01 | Fundamentos: catálogo de canales internos opt-in, por instalación y rol (CI #258/#259/#260) |
| F14.02 | Mensajería interna autorizada, registro inmutable y trazabilidad por canal (CI #262/#263/#264) |
| F14.03 | Recepción manual, acuses explícitos personales y seguimiento por canal (CI #266/#267/#268) |
| F14.04 | Historial personal y de instalación, filtros, metadatos privados y auditoría (CI #270/#271/#272) |
| F14.05 | Auditoría integral, pruebas de fallos y cierre técnico sandbox (CI #274/#275/#276) |

### F15 — Automatización (cierre técnico sandbox, sólo simulación)

| Incremento | Alcance propuesto |
| --- | --- |
| F15.01 | Fundamentos: catálogo de borradores de reglas por instalación y tipos acotados |
| F15.02 | Evaluación manual de condiciones y simulación sin efectos |
| F15.03 | Seguimiento de resultados simulados y revisión explícita |
| F15.04 | Historial, métricas y privacidad de simulaciones |
| F15.05 | Auditoría integral y cierre técnico sandbox (CI #296/#297/#298; [acta](F15/05-auditoria-cierre.md)) |

### F16 — Integraciones y conexión opcional con QSS (cierre técnico sandbox, sin conexión)

| Incremento | Alcance propuesto |
| --- | --- |
| F16.01 | Fundamentos: catálogo opt-in y borradores locales QSS sin conexión |
| F16.02 | Mapeo autorizado de instalaciones y activos, contrato de datos mínimo |
| F16.03 | Validación y reconciliación simuladas, sin intercambio real |
| F16.04 | Historial, seguimiento y privacidad de integraciones (CI #317/#318) |
| F16.05 | Auditoría integral y cierre técnico sandbox (CI #321/#322; [acta](F16/05-auditoria-cierre.md)); conexión real requiere autorización independiente |

### F17 — Indicadores (cierre técnico sandbox)

| Incremento | Alcance propuesto |
| --- | --- |
| F17.01 | Fundamentos: catálogo v1 de indicadores, opt-in, roles y fuentes (CI #326) |
| F17.02 | Motor de cálculo agregado, ventanas y manejo de ausencia de datos (CI #330/#331) |
| F17.03 | Visualización y seguimiento por instalación y periodo (CI #334/#335) |
| F17.04 | Reportes, privacidad y exportación autorizada (CI #338/#339) |
| F17.05 | Auditoría integral y cierre técnico sandbox (CI #342/#343; [acta](F17/05-auditoria-cierre.md)) |

## Fase 3 (5 módulos)

14 Activos y mercancías; 15 Paquetería; 19 Emergencias; 28 Prenómina; 29 Administración comercial completa.

### F18 — Activos y mercancías (cierre técnico sandbox)

| Incremento | Alcance propuesto |
| --- | --- |
| F18.01 | Fundamentos: catálogo de referencias, tipos, unidades y permisos (CI #348/#350) |
| F18.02 | Registro de movimientos de bienes y documentación mínima (CI #353/#354) |
| F18.03 | Validaciones de acceso, autorización y trazabilidad (CI #359) |
| F18.04 | Historial, seguimiento, privacidad y reportes autorizados (CI #362/#363) |
| F18.05 | Auditoría integral y cierre técnico sandbox (CI #365/#366; [acta](F18/05-auditoria-cierre.md)) |

### F19 — Paquetería (cierre técnico sandbox)

| Incremento | Alcance propuesto |
| --- | --- |
| F19.01 | Fundamentos: módulo opt-in, puestos de recepción y permisos (CI #370/#372) |
| F19.02 | Registro de recepción y documentación mínima (CI #374/#375) |
| F19.03 | Custodia, entrega autorizada y trazabilidad (CI #377) |
| F19.04 | Historial, seguimiento, privacidad y reportes autorizados (CI #380/#381) |
| F19.05 | Auditoría integral y cierre técnico sandbox (CI #385/#386; [acta](F19/05-auditoria-cierre.md)) |

### F20 — Emergencias (cierre técnico sandbox)

| Incremento | Alcance propuesto |
| --- | --- |
| F20.01 | Fundamentos: módulo opt-in, referencias de coordinación y permisos (CI #388/#389) |
| F20.02 | Registro estructurado de eventos simulados y documentación mínima (CI #391/#392) |
| F20.03 | Seguimiento y coordinación autorizada exclusivamente simulados (CI #394) |
| F20.04 | Historial, privacidad y reportes autorizados (CI #397/#398; PR #99 integrado) |
| F20.05 | Auditoría integral y cierre técnico sandbox (CI #400/#401; [acta](F20/05-auditoria-cierre.md)) |

### F21 — Prenómina (cierre técnico backend/sandbox)

| Incremento | Alcance propuesto |
| --- | --- |
| F21.01 | Fundamentos: módulo opt-in, periodos borrador y permisos (CI #403/#404) |
| F21.02 | Consolidación de asistencia, turnos e incidencias operativas con manejo de faltantes (PR #102; CI #407/#408/#409) |
| F21.03 | Validación, revisión y autorización de prenómina exclusivamente preliminar ([contratos y límites](F21/03-revision-autorizacion-preliminar.md); PR #103 integrado) |
| F21.04 | Historial, privacidad y reportes autorizados, sin dispersión ([contratos](F21/04-historial-privacidad-reportes.md); PR #104 integrado) |
| F21.05 | Auditoría integral y cierre técnico backend/sandbox acreditado ([acta, matriz y riesgos](F21/05-auditoria-cierre.md); PR #105; CI main #429) |

### F22 — Administración comercial completa (cierre técnico backend/sandbox)
Propuesta de incrementos del módulo 29; el alcance financiero real requiere decisión y autorización separadas.

| Incremento | Alcance propuesto |
| --- | --- |
| F22.01 | Fundamentos: módulo opt-in, catálogo de referencias de servicio por cliente y permisos ([contrato](F22/01-fundamentos-comerciales.md); PR #106 integrado) |
| F22.02 | Borradores versionados de propuestas y condiciones comerciales, importes de simulación sin obligaciones ([contrato](F22/02-propuestas-versionadas.md); PR #107 integrado) |
| F22.03 | Revisión y autorización interna no vinculante, cambios y vencimientos ([contrato](F22/03-revision-interna.md); integrada PR #108) |
| F22.04 | Historial, indicadores comerciales, privacidad y reportes autorizados ([contrato](F22/04-historial-reportes.md); PR #109 integrado) |
| F22.05 | Auditoría integral, concurrencia y cierre técnico sandbox ([matriz](F22/05-auditoria-cierre.md); PR #110 integrado, CI main #457) |

La facturación fiscal, cobranza, contratos vinculantes y conexión a pasarelas se mantienen fuera de esta secuencia sandbox hasta definir requisitos y autorizar su implementación.

## F23 — Auditoría técnica integral y preparación de cierre (abierta)

| Incremento | Alcance |
| --- | --- |
| F23.01 | Inventario técnico integral ([matriz y línea base](F23/01-inventario-tecnico.md)); integrado PR #113, CI main #466 |
| F23.02 | Auditoría de interfaces, navegación, accesibilidad y flujos por rol ([auditoría y brechas](F23/02-auditoria-interfaces.md)); integrado PR #114, CI main #469 (pendientes privados conservados) |
| F23.03 | Auditoría backend, contratos, procesamiento y persistencia ([auditoría](F23/03-auditoria-backend.md)); integrado PR #115, CI main #474 |
| F23.04 | Auditoría de seguridad, permisos, privacidad y aislamiento multiempresa ([auditoría inicial](F23/04-auditoria-seguridad.md); abierta) |
| F23.05 | Auditoría de infraestructura, operación, staging y recuperación |
| F23.06 | Clasificación y resolución de deuda técnica y brechas verificadas |
| F23.07 | Matriz de aceptación, evidencias y cierre formal condicionado |

La auditoría no habilita producción, piloto, datos reales, pagos ni integraciones externas.

## Criterios de piloto

- 90 % o más de rondines con todos los puntos.
- 100 % de registros recuperados al sincronizar; investigar cualquier pérdida.
- 95 % o más de turnos con PDF maestro generado.
- PDF individual de rondín de máximo 5 MB.
- Al menos una consulta semanal del portal por parte del cliente.
- 80 % de guardias usan la PWA sin ayuda tras dos semanas.

Precio de lanzamiento propuesto: $1,490 MXN mensuales por empresa, hasta 20 guardias; $65 MXN por guardia adicional. Validar costos y margen con el piloto.

No se promete GPS continuo en segundo plano ni disponibilidad de pánico en el MVP. No usar datos reales hasta validar privacidad, seguridad y autorización del piloto. QSS se integrará opcionalmente, como producto independiente.
