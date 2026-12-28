# Seguridad Vorantheus

SaaS multiempresa para empresas de seguridad privada, con panel administrativo, PWA del guardia y supervisor, portal del cliente y Vorantheus Staff.

## Estado

- F01.01 — Núcleo multiempresa: organizaciones, clientes, instalaciones, puestos, roles, RLS y preferencias empresariales.
- F01.02 — Acceso web, Supabase Auth, correo confirmado, registro autorizado de empresas, invitaciones y selección de empresa.
- F01.03 — Staff independiente, gestión de empresas y miembros, configuración, estructura y auditoría.
- F02.01 — PWA de guardia/supervisor, pantalla offline segura y cola de comprobaciones técnicas con recibos.
- F02.02 — Personal y credenciales digitales.
- F02.03 — Asistencia y turnos.
- F02.04 — Sincronización operativa y revisión de conflictos.
- F03.01 — Puntos de control, etiquetas QR e historial de recorridos.
- F03.02 — Ejecución de rondines con turno activo, QR secuencial, ubicación y progreso.
- F03.03 — Evidencias con ocultamiento manual, informe PDF y limpieza transaccional.
- F03.04 — Cola local de rondines, fotos protegidas, recuperación y recibos.
- F04.01 — Consignas por instalación/puesto, versiones y confirmación de lectura.
- F04.02 — Bitácora digital, integrada; CI aprobado.
- F04.03 — Registro manual de visitantes, integrado; CI aprobado.
- F04.04 — Gestión de incidentes, integrada; CI aprobado.
- F04.05 — Auditoría transversal; F04 cerrada para sandbox (CI #68 aprobado).
- F05 — Preparación y recepción de relevos, fotos, firmas, PDF maestro y auditoría integral.
- F06 — Monitoreo, ubicación puntual, portal del cliente, alertas y estadísticas; candidato de validación de piloto.
- F07–F12 — Cobertura, equipo y activos, supervisiones, formularios, prerregistro de visitantes y vehículos; cierre técnico sandbox.
- F13 — Pánico, **sólo simulacros**; cierre técnico sandbox.
- F14–F17 — Comunicación interna, automatización simulada, integraciones/QSS simuladas e indicadores; cierre técnico sandbox.
- F18–F20 — Activos y mercancías, paquetería y emergencias (**sólo eventos simulados**); cierre técnico sandbox.
- F21 — Prenómina **exclusivamente preliminar**, sin dispersión; cierre técnico backend/sandbox.
- F22 — Administración comercial interna no vinculante, sin facturación ni cobranza; cierre técnico backend/sandbox.

- F23 — Auditoría técnica integral (abierta): [inventario técnico y matriz de 32 módulos](docs/F23/01-inventario-tecnico.md).

Plan de 32 módulos: 16 del MVP, 11 de la fase 2 y 5 de la fase 3. Un cierre sandbox no autoriza piloto ni producción; el alcance de cada incremento está en el [roadmap](docs/ROADMAP.md).

## Inicio local (Node.js 22+)

```sh
npm ci
cp .env.example .env.local
npm run dev
```

La interfaz puede abrirse sin credenciales para verificar el diseño; el registro y el acceso quedan inhabilitados hasta configurar Supabase. Configuración, migraciones, email y alta de una empresa: [F01.02](docs/F01/02-identidad.md).

## Validación

```sh
npm test
npm run test:db:local
npm run typecheck
npm run build
npm run test:web
# Prueba PWA en Chromium (instalar una vez):
npx playwright install chromium
npm run test:pwa
```

Integración real con PostgreSQL 16 (**solo en una base vacía y desechable**):

```sh
ALLOW_DISPOSABLE_DB_TEST=1 npm run test:db
```

Requiere `psql` y `DATABASE_URL`. El arnés simula identidad Supabase y jamás debe ejecutarse en un proyecto real.

## Seguridad

No subir claves, fotos de operación, información real de guardias o visitantes, archivos .env ni tokens. La clave service_role pertenece exclusivamente al entorno de provisioning autorizado, no a la aplicación web. Las pruebas emplean identidades ficticias. No se ha desplegado un entorno ni conectado un proyecto Supabase real.

[Producción](docs/PRODUCCION/01-preparacion.md) · [Roadmap](docs/ROADMAP.md) · [Modelo multiempresa](docs/F01/01-multiempresa.md) · [Staff y auditoría](docs/F01/03-staff-auditoria.md) · [PWA y cola offline](docs/F02/01-pwa-offline.md)

### F02.02 — Personal y credenciales
Expedientes operativos, fotografías privadas, asignación a puestos y credenciales QR revocables por empresa. [Guía funcional y validación del sandbox](docs/F02/02-personal-credenciales.md). Aplicar migración 005 después de 004.

### F02.03 — Asistencia y turnos
Programación por puesto y zona horaria, marcas de entrada y salida en línea, recibos idempotentes, estados de asistencia, revisión de ubicación puntual y panel por alcance. [Guía y reglas del MVP](docs/F02/03-asistencia-turnos.md). Aplicar migración 006 luego de 005.

### F02.04 — Sincronización operativa
Cola de marcas de asistencia persistente por empresa/usuario, sincronización automática/manual, recibos exactos, conflictos y revisión de capturas offline. [Reglas y checklist de campo](docs/F02/04-sincronizacion-operativa.md). Aplicar migración 007 luego de 006. Requiere abrir Mis turnos en línea antes de perder conexión; los pendientes sobreviven recargas, pero no se cachea una sesión privada.


### F03.01 — Puntos de control, QR y recorridos
Catálogo por instalación, códigos opacos revocables, etiquetas A4 imprimibles y PNG, rutas ordenadas con frecuencia e historial de versiones. [Guía y alcance](docs/F03/01-puntos-qr-recorridos.md). Aplicar migración 008 después de 007.


### F03.02 — Ejecución de rondines en línea
PWA del operador, turno confirmado, escaneo secuencial, GPS puntual con clasificación y revisión, historial de rondines con copia inmutable y recibos idempotentes. [Guía operativa y validación](docs/F03/02-ejecucion-rondines.md). Aplicar migración 009 después de 008. No permite registrar rondines sin conexión hasta F03.04.


### F03.03 — Evidencias y PDF por rondín
Fotografía por punto, ocultamiento manual antes de enviar, compresión y PDF privado de máximo 4 MB (por debajo del límite de 5 MB). Una transacción confirma el PDF y elimina las imágenes temporales. [Guía y configuración requerida](docs/F03/03-evidencias-pdf.md). Aplicar migración 010 después de 009 y configurar la clave de evidencia en entorno de pruebas antes de nuevos rondines; no desplegar service_role en la web.

### F03.04 — Sincronización de rondines
Una ruta iniciada y abierta en línea admite capturas offline; cola IndexedDB, reenvío ordenado con recibos, JPEG ya ocultados y solicitud persistente de PDF. Conflictos se conservan para revisión; no se aceptan nuevas visitas fuera de turno. [Guía de recuperación, límites y pruebas](docs/F03/04-sincronizacion-rondines.md). Aplicar migración 011 después de 010.

### F04.01 — Consignas operativas
Publicación de indicaciones por instalación o puesto, revisiones inmutables y confirmaciones únicas de lectura; consulta de supervisor por asignación y PWA de operador. [Guía y alcance](docs/F04/01-consignas-operativas.md). Aplicar migración 012 después de 011.

### F04.02 — Bitácora digital
Entradas vinculadas al turno confirmado y consulta por ámbito. [Guía inicial](docs/F04/02-bitacora-digital.md). Migración 013 tras 012; no aplicar en producción sin validación.

### F04.03 — Visitantes
Registro manual de entradas y salidas por puesto, consulta por instalación. [Guía inicial](docs/F04/03-visitantes.md). Migración 014 tras 013; no aplicar en producción sin validación.

### F04.04 — Incidentes
Reporte por turno, revisión y resolución por ámbito, historial de cambios. [Guía inicial](docs/F04/04-incidentes.md). Migración 015 tras 014; no aplicar en producción sin validación.

### F04.05 — Auditoría integral
[Acta de cierre técnico y matriz de aceptación](docs/F04/05-auditoria-cierre.md). Suite transversal de permisos, aislamiento e integridad; cierre en sandbox acreditado mediante CI #67 y #68.

### F05.01 — Relevo preliminar
Vinculación de dos turnos en el mismo puesto, conteos operativos, preparación y recepción preliminar. [Guía inicial](docs/F05/01-relevo-base.md). Migración 016 después de 015; CI #71 y #72 aprobados. Firmas y PDF maestro se integraron en F05.03–F05.04.

### F05.02 — Fotografías protegidas de relevo
Captura individual de ambos guardias, ocultamiento manual y descarga por ámbito, sin reconocimiento biométrico. [Guía](docs/F05/02-fotos-relevo.md). Migración 017 después de 016; utiliza la clave de evidencias existente. CI #75 y #76 aprobados; validación de campo pendiente.

### F05.03 — Firmas operativas de relevo
Trazado individual con consentimiento explícito, foto propia confirmada, registro inmutable y hashes vinculados al relevo preliminar. [Guía](docs/F05/03-firmas-relevo.md). Migración 018 tras 017. CI #81 y #82 aprobados; validación de campo pendiente; no constituye firma electrónica avanzada ni certifica presencia.

### F05.04 — PDF maestro del turno
Consolidación de asistencia, bitácora, conteos y movimientos de visitantes, incidentes, referencias verificables de rondines, fotografías y firmas. Acceso exclusivo de supervisión por instalación o administración. [Guía](docs/F05/04-pdf-maestro.md). Migración 019 tras 018; CI #87 y #88 aprobados; validación de campo pendiente.

### F05.05 — Auditoría integral y cierre
[Acta de validación y matriz de aceptación](docs/F05/05-auditoria-cierre.md). Pruebas transversales, catálogo de permisos, revocación y hardening del commit del PDF maestro (migración 020). Integrado; no autoriza producción.

### F06 — Monitoreo y piloto
Migraciones 021–024: centro operativo, ubicación puntual, portal del cliente, alertas y estadísticas. [Guía F06.04](docs/F06/04-monitoring-statistics.md). [Matriz de aceptación y preparación del piloto](docs/F06/05-validacion-piloto.md). Staging, dispositivos, rendimiento y aceptación del cliente todavía pendientes.

### Staging — conexión manual
[Guía de despliegue Supabase + Vercel](docs/STAGING/02-conexion-manual.md) · [Preflight](docs/STAGING/01-preparacion.md) · [Verificación SQL de solo lectura](supabase/checks/verify-schema.sql). La configuración de Vercel requiere el entorno de staging antes de construir; no se han conectado servicios externos ni aprobado producción.

### F07.01 — Cobertura por puesto
[Dotación mínima y faltantes operativos](docs/F07/01-cobertura.md). Migración 025. Candidato de la fase comercial, sin piloto real.

### F07.02 — Calendario de cobertura
[Reglas semanales y proyección de dotación](docs/F07/02-cobertura-programada.md), migración 026.

### F07.03 — Sustituciones de turno
[Solicitud, candidatos y aprobación administrativa](docs/F07/03-sustituciones.md), migración 027. Sin asignación automática ni cambios de infraestructura.

### F07.04 — Ausencias administrativas
[Registro, alertas en panel y cobertura proyectada](docs/F07/04-ausencias.md). Migración 028; las marcas oficiales de asistencia conservan prioridad.

### F07.05 — Auditoría integral de cobertura
[Matriz de aceptación y puerta de cierre](docs/F07/05-auditoria-cierre.md). Pruebas transversales y de permisos; F07 cerrada para sandbox con CI #140 y #141 aprobados.

### F08.01 — Catálogo de equipo y activos
[Alcance y validación](docs/F08/01-catalogo-equipo.md). Migración 029; módulo opt-in, permisos por instalación, alta y baja auditadas. Integrada; CI #145, #146 y #147 aprobados.

### F08.02 — Asignación y custodia
[Reglas y validación](docs/F08/02-asignacion-custodia.md). Migración 030; entregas y devoluciones, condición observada e historial. Integrada; CI #148, #149 y #150 aprobados.

### F08.03 — Mantenimiento de equipos
[Reglas y pruebas](docs/F08/03-mantenimiento.md). Migración 031; mantenimiento preventivo/correctivo y bloqueo administrativo de equipos dañados. Integrada; CI #151, #152 y #153 aprobados.

### F08.04 — Extravíos y recuperación
[Reglas y pruebas](docs/F08/04-extravios-recuperacion.md). Migración 032; bloqueo de operaciones sobre equipo no localizado, recuperación e historial. Integrada; CI #154, #155 y #156 aprobados.

### F08.05 — Auditoría integral de equipos
[Matriz de aceptación y puerta de cierre](docs/F08/05-auditoria-cierre.md). Pruebas de permisos, ciclo completo y concurrencia PostgreSQL. F08 cerrada para sandbox; CI #159, #160 y #161 aprobados.


### F09.01 — Registro de supervisiones
[Guía y validación](docs/F09/01-registro-supervisiones.md). Migración 033; módulo opt-in, checklist por instalación, registro inmutable y auditoría. Integrada; CI #163, #164 y #165 aprobados.

### F09.02 — Planificación de visitas
[Guía y validación](docs/F09/02-planificacion-visitas.md). Migración 034; agenda de supervisores por instalación, ventanas horarias, seguimiento y cierre atómico con checklist. Integrada; CI #166, #167 y #168 aprobados.

### F09.03 — Hallazgos y acciones correctivas
[Guía y validación](docs/F09/03-hallazgos-correctivas.md). Migración 035; hallazgos ligados a observaciones, responsables, fecha límite, verificación y reapertura auditada. Integrada; CI #169, #170 y #171 aprobados.

### F09.04 — Evidencias e historial
[Guía y validación](docs/F09/04-evidencias-historial.md). Migración 036; fotografías protegidas ligadas a revisión, hash, descarga autorizada e historial de acciones. Reutiliza la clave de evidencias de rondines. Integrada; CI #172, #173 y #174 aprobados.

### F09.05 — Auditoría integral de supervisiones
[Matriz de aceptación y puerta de cierre](docs/F09/05-auditoria-cierre.md). Contrato de seguridad, flujo transversal y concurrencia PostgreSQL. F09 cerrada para sandbox; CI #175, #176 y #177 aprobados.

### F10.01 — Motor de formularios y plantillas
[Guía y validación](docs/F10/01-motor-plantillas.md). Migración 037; plantillas por instalación, editor dinámico, borradores, publicación inmutable y vista previa. Integrada; CI #181 y #182 aprobados.

### F10.02 — Captura de respuestas
[Guía y validación](docs/F10/02-captura-respuestas.md). Migración 038; respuestas inmutables vinculadas a versiones publicadas, folio idempotente y auditoría. Integrada; CI #187 y #188 aprobados.

### F10.03 — Asignación y distribución
[Guía y validación](docs/F10/03-distribucion.md). Migración 039; distribución individual a guardias y supervisores, bandeja personal y respuesta única por asignación. Integrada; CI #191 y #192 aprobados.

### F10.04 — Consulta, evidencias y exportación
[Guía y validación](docs/F10/04-consulta-evidencias-exportacion.md). Migración 040; consulta autorizada, JPEG protegido y exportación JSON auditada. Integrada; CI #195 y #196 aprobados.

### F10.05 — Auditoría integral de formularios
[Matriz de aceptación y puerta de cierre](docs/F10/05-auditoria-cierre.md). Migración 041, contrato de seguridad, integridad transversal y seis carreras de PostgreSQL. F10 cerrada para sandbox; CI #201, #202 y #203 aprobados.

### F11.01 — Prerregistro de visitantes
[Guía y validación](docs/F11/01-prerregistro.md). Migración 042; programación por instalación y puesto, ventana de llegada, cancelación e historial auditado. Integrada; CI #206 y #207 aprobados.

### F11.02 — Invitaciones revocables y consulta operativa
[Guía](docs/F11/02-invitaciones.md). Migración 043; referencias opacas con hash, emisión y revocación, QR local y consulta con turno confirmado. Integrada; CI #212 y #213 aprobados.

### F11.03 — Validación de llegada
[Guía](docs/F11/03-llegada.md). Migración 044; confirmación física explícita, consumo único, vínculo transaccional y auditoría. Integrada; CI #215 y #216 aprobados.

### F11.04 — Historial, seguimiento y reportes
[Guía](docs/F11/04-seguimiento-reportes.md). Migración 045; consulta por instalación, fechas y puesto; indicadores y exportación JSON auditada sin nombres. Integrada; CI #218 y #219 aprobados.

### F11.05 — Auditoría integral y puerta de cierre
[Acta y criterios](docs/F11/05-auditoria-cierre.md). Migración 046; vínculo recíproco, salida irreversible, limpieza de referencia en UI y cinco carreras PostgreSQL. F11 cerrada técnicamente para sandbox; CI #221, #222 y #223 aprobados. Piloto pendiente.

### F12.01 — Registro y clasificación de vehículos
[Guía](docs/F12/01-catalogo-vehiculos.md). Migración 047; catálogo opt-in por empresa/instalación, matrícula normalizada por jurisdicción, dos clasificaciones, idempotencia y baja inmutable. Integrada; CI #225 y #226 aprobados.

### F12.02 — Entradas y salidas de vehículos
[Guía](docs/F12/02-movimientos.md). Migración 048; entrada física confirmada por matrícula, presencia única, salida por turno del mismo puesto, trazabilidad e integridad transaccional. Integrada; CI #228 y #229 aprobados.

### F12.03 — Validación de accesos y vínculo con visitantes
[Guía](docs/F12/03-validacion-accesos.md). Migración 049; consulta previa y revalidación, asociación inmutable de visita del puesto, política por uso y auditoría. Integrada; CI #231 y #232 aprobados.

### F12.04 — Seguimiento, historial y reportes
[Guía](docs/F12/04-seguimiento-reportes.md). Migración 050; historial, presencia actual, filtros y exportación JSON auditada y minimizada. Integrada; CI #234 y #235 aprobados.

### F12.05 — Auditoría integral y cierre técnico

[Matriz de aceptación y puerta de cierre](docs/F12/05-auditoria-cierre.md). Migración 051; proyección de exportación explícita, contrato de seguridad y regresión transaccional integral. Integrada y cerrada técnicamente para sandbox; CI #239/#240/#241 aprobados. No autoriza piloto ni producción.

### F13.01 — Fundamentos de pánico (sólo simulacros)

[Guía y límites](docs/F13/01-fundamentos-panico.md). Migración 052; módulo `panic_drills` deshabilitado por defecto, registro explícito de entrenamiento, recibo sin despacho, trazabilidad y consulta por instalación. Sin botón de pánico real, notificaciones o servicios de emergencia. Integrada; CI #242/#243 aprobados.

### F13.02 — Recepción y gestión de simulacros

[Guía y límites](docs/F13/02-gestion-simulacros.md). Migración 053; bandeja por instalación, reconocimiento humano explícito y cierre auditado, sin despacho real. Integrada; CI #245/#246 aprobados.

### F13.03 — Escalamiento y seguimiento de simulacros

[Guía y límites](docs/F13/03-escalamiento-simulacros.md). Migración 054; escalamiento interno por rol, revisión independiente, cierre condicionado y concurrencia. Sin avisos ni destinos reales. Integrada; CI #248/#249 aprobados.

### F13.04 — Historial, métricas y privacidad

[Guía y límites](docs/F13/04-historial-metricas.md). Migración 055; historial por periodo/puesto, métricas de entrenamiento y exportación agregada auditada sólo owner/admin, sin filas individuales. Integrada; CI #251/#252 aprobados.

### F13.05 — Auditoría integral y cierre técnico sandbox

[Matriz de aceptación y límites](docs/F13/05-auditoria-cierre.md). Migración 056; invariantes DB de independencia, cronología y cierre; contrato de seguridad y rollback integral. Cierre técnico sandbox acreditado con CI #254/#255/#256; ninguna alerta real ni piloto autorizado.


### F14.01 — Fundamentos de comunicación interna

[Alcance y controles](docs/F14/01-fundamentos-comunicacion.md). Migración 057; catálogo privado de canales por instalación, administración y archivo auditados, lectura operativa limitada a asignaciones. Integrada; CI #258/#259/#260 aprobados. Módulo deshabilitado por defecto.


### F14.02 — Mensajería interna autorizada

[Alcance y controles](docs/F14/02-mensajeria-interna.md). Migración 058; mensajes de texto por canal activo, roles y ámbitos comprobados en servidor, recibo idempotente y auditoría sin contenido, hilos paginados y pruebas concurrentes. Integrada; CI #262/#263/#264 aprobados. Sin entrega garantizada, alertas ni notificaciones.


### F14.03 — Recepción, lectura y seguimiento operativo

[Alcance y controles](docs/F14/03-recepcion-seguimiento.md). Migración 059; acuses explícitos de lectura, bandeja de pendientes personales y conteos limitados por rol, sin nombres de lectores ni entrega garantizada. Auditoría atómica, concurrencia y controles de ámbito.


### F14.04 — Historial, consulta y privacidad

[Alcance y controles](docs/F14/04-historial-privacidad.md). Migración 060; historial de metadatos por instalación y periodo, ámbito personal por defecto; administrador puede consultar metadatos archivados sin reabrir cuerpos. Cursor limitado, proyección estricta y auditoría de consultas. Integrada; CI #270/#271/#272 aprobados. Sin exportación ni retención definitiva.


### F14.05 — Auditoría integral y cierre técnico sandbox

[Matriz de aceptación y límites](docs/F14/05-auditoria-cierre.md). Migración 061; preflight y triggers de integridad cronológica, archivo y versión de canal, pruebas de rollback integral y concurrencia. Cierre técnico sandbox acreditado con CI #274/#275/#276; piloto y producción no autorizados.


### F15.01 — Fundamentos de automatización

[Alcance y controles](docs/F15/01-fundamentos-automatizacion.md). Migración 062; catálogo privado de borradores por instalación con eventos y acciones de simulación acotados, permisos y auditoría. Sin evaluación ni ejecución automática, destinos externos o efectos operativos.

### F15.02 — Evaluación manual de condiciones
[Alcance y controles](docs/F15/02-evaluacion-simulada.md). Migración 063; evaluación de cobertura confirmada, asignaciones pendientes y mantenimiento abierto, con recibos agregados e idempotentes. Sin efectos operativos.

### F15.03 — Seguimiento y revisión explícita
[Alcance y controles](docs/F15/03-seguimiento-revision.md). Migración 064; resultados paginados por regla y decisión humana definitiva, con trazabilidad e idempotencia. Sin aceptación de ejecución ni efectos operativos.

### F15.04 — Historial, métricas y privacidad
[Alcance y controles](docs/F15/04-historial-metricas-privacidad.md). Migración 065; historial consolidado por instalación, filtros UTC y condición, resumen coherente y paginación. Identidades y datos originales excluidos; sin efectos operativos.

### F15.05 — Auditoría integral y puerta de cierre
[Acta y riesgos residuales](docs/F15/05-auditoria-cierre.md). Migración 066, contrato de seguridad, prueba integral y cinco carreras PostgreSQL. Cierre técnico sandbox acreditado (PR #73, CI #296/#297/#298); no autoriza piloto o producción.

### F16.01 — Fundamentos de integraciones y QSS opcional
[Alcance y controles](docs/F16/01-fundamentos-integraciones.md). Migración 067; catálogo local opt-in por empresa/instalación, QSS siempre desconectado, propietario configura y administrador consulta. No intercambio real, credenciales, endpoints ni órdenes de trabajo.

### F16.02 — Mapeo y contrato de datos
[Alcance y controles](docs/F16/02-mapeo-contrato.md). Migración 068; correspondencias locales inmutables de instalación y activos, referencias ficticias y contrato v1 de mínimos datos. Sin conexión externa.

### F16.03 — Validación y reconciliación simuladas
[Alcance y controles](docs/F16/03-reconciliacion-simulada.md). Migración 069; lote ficticio acotado, validación exacta del contrato v1, comparación agregada, recibo idempotente y sin intercambio ni efectos operativos.

### F16.04 — Historial, seguimiento y privacidad
[Alcance y controles](docs/F16/04-historial-privacidad.md). Migración 070; historial de resultados agregados, filtros, paginación y autorización vigente, sin conexión externa.

### F16.05 — Auditoría integral y puerta de cierre
[Matriz de aceptación y riesgos](docs/F16/05-auditoria-cierre.md). Migración 071; preflight y marca privada de actividad, integridad de archivo, contrato de seguridad y pruebas integrales/concurrentes. Cierre técnico sandbox acreditado (PR #78, CI #321/#322); no autoriza piloto, producción ni conexión real a QSS.

### F17.01 — Fundamentos y catálogo autorizado de indicadores
[Definiciones y límites](docs/F17/01-fundamentos-indicadores.md). Migración 072; catálogo v1 opt-in y por instalación, acceso propietario/admin, fuentes y unidades explícitas. Sin cálculo ni valores ficticios.

### F17.02 — Motor de cálculo agregado
[Semántica, ventanas y controles](docs/F17/02-motor-calculo.md). Migración 073; cálculo autorizado por instalación, periodos UTC 7/30 días, instantáneas y distinción de cero, sin datos y fuente deshabilitada. Integrada; CI #330/#331 aprobados.

### F17.03 — Visualización y seguimiento
[Panel, serie diaria y controles](docs/F17/03-visualizacion-seguimiento.md). Migración 074; resumen y serie diaria consistentes por instalación/ventana UTC, tabla accesible y barras, sin históricos inventados de instantáneas. Integrada; CI #334/#335 aprobados.

### F17.04 — Reportes, privacidad y exportación autorizada
[Controles y privacidad](docs/F17/04-reportes-privacidad.md). Migración 075; reportes agregados, supresión de grupos pequeños y exportación JSON autorizada/auditada. Integrada; CI #338/#339 aprobados.

### F17.05 — Auditoría integral y puerta de cierre
[Matriz de aceptación y riesgos](docs/F17/05-auditoria-cierre.md). Contrato de cinco RPC, privacidad de fuentes, auditoría fail-closed, pruebas integrales, concurrencia y seguridad HTTP. Cierre técnico sandbox acreditado (PR #83, CI #342/#343); no autoriza piloto ni producción.

### F18.01 — Fundamentos y catálogo de activos y mercancías
[Alcance y controles](docs/F18/01-fundamentos-catalogo.md). Migración 076; catálogo opt-in por instalación, alta idempotente y retiro auditado, sin existencias ni movimientos reales. Integrada; CI #348/#350 aprobados.

### F18.02 — Registro de movimientos de bienes y documentación mínima
[Contratos y controles](docs/F18/02-movimientos-documentacion.md). Migración 077; observaciones independientes de entrada/salida por turno propio confirmado, cantidades discretas y documento declarado, recibo idempotente, auditoría e inmutabilidad. Sin autorización física ni inventario. Integrada; CI #353/#354 aprobados.

### F18.03 — Validaciones de acceso, autorización y trazabilidad
[Alcance y controles](docs/F18/03-autorizacion-trazabilidad.md). Migración 078; pase administrativo de un uso, ámbito exacto, vigencia, revocación y consumo auditado enlazado a observación. Sin acceso físico automático. Integrada mediante PR #87; CI #359 aprobado.

### F18.04 — Historial, seguimiento, privacidad y reportes autorizados
[Alcance y controles](docs/F18/04-historial-reportes.md). Migración 079; historial acotado por instalación, reportes de observaciones y pases minimizados y exportación JSON auditada. Integrada; CI #362/#363 aprobados.

### F18.05 — Auditoría integral y puerta de cierre
[Matriz de aceptación y riesgos](docs/F18/05-auditoria-cierre.md). Contrato de 14 RPC, pruebas de fallo de auditoría, paginación, privacidad, revocación y cuatro carreras concurrentes. Cierre técnico sandbox acreditado (PR #89, CI #365/#366); no autoriza piloto ni producción.

### F19.01 — Fundamentos de paquetería y puntos de recepción
[Alcance y controles](docs/F19/01-fundamentos-paqueteria.md). Migración 080; módulo opt-in, configuración versionada de puestos de recepción por instalación, alta idempotente, retiro y auditoría, sin registrar paquetes o destinatarios. Integrada; CI #370/#372 aprobados.

### F19.02 — Registro de recepción de paquetes y documentación mínima
[Contratos y controles](docs/F19/02-recepcion-documentacion.md). Migración 081; recibo inmutable por paquete observado, punto activo y turno propio confirmado, referencia mínima, auditoría e idempotencia. Sin custodia/entrega ni datos personales deliberados. Integrada; CI #374/#375 aprobados.

### F19.03 — Custodia, entrega autorizada y trazabilidad
[Contratos y controles](docs/F19/03-custodia-entrega.md). Migración 082; estado derivado, permiso administrativo de un uso, vigencia y revocación, entrega observada por turno propio del mismo puesto y auditoría. Integrada; CI #377 aprobado.

### F19.04 — Historial, seguimiento, privacidad y reportes autorizados
[Controles y privacidad](docs/F19/04-historial-reportes.md). Migración 083; eventos de recepción/entrega por ventanas UTC, reporte agregado con supresión de grupos pequeños y exportación JSON auditada. Integrada; CI #380/#381 aprobados.

### F19.05 — Auditoría integral y puerta de cierre
[Matriz de aceptación y riesgos](docs/F19/05-auditoria-cierre.md). Contrato de 14 RPC, pruebas integrales de reversión, reintentos, privacidad, suspensión y cuatro carreras concurrentes. Cierre técnico sandbox acreditado (PR #95, CI #385/#386); sin piloto ni producción.

### F20.01 — Fundamentos de Emergencias
[Alcance y controles](docs/F20/01-fundamentos-emergencias.md). Migración 084, módulo opt-in, referencias administrativas de coordinación por instalación/puesto, versionado, permisos y auditoría. Sin alertas, llamadas ni despacho reales; integrada, CI #388/#389 aprobados.

### F20.02 — Registro de eventos simulados y documentación mínima
[Contratos y controles](docs/F20/02-eventos-simulados.md). Migración 085; evento ficticio inmutable por turno propio y punto habilitado, catálogo cerrado, documentación declarada sin texto libre, idempotencia y auditoría. Integrada; CI #391/#392 aprobados.

### F20.03 — Seguimiento y coordinación autorizada exclusivamente simulados
[Contratos y controles](docs/F20/03-coordinacion-simulada.md). Migración 086; revisión y cierre administrativos, estado derivado de transiciones inmutables, control de versión e idempotencia, alcance por instalación y auditoría. Sin asistencia ni alertas reales. Integrada; CI #394 aprobado.

### F20.04 — Historial, privacidad y reportes autorizados
[Controles y privacidad](docs/F20/04-historial-reportes.md). Migración 087; historial de sucesos simulados por ventanas UTC, reporte agregado con supresión de grupos pequeños y exportación JSON auditada. Integrada; CI #397/#398 aprobados.

### F20.05 — Auditoría integral y puerta de cierre
[Matriz de aceptación y riesgos](docs/F20/05-auditoria-cierre.md). Contrato de 11 RPC, pruebas integrales de reversión, reintentos, privacidad, suspensión y cuatro escenarios concurrentes. Cierre técnico sandbox acreditado (PR #100, CI #400/#401); no habilita emergencias reales, piloto ni producción.

### F21.01 — Fundamentos de Prenómina
[Alcance y controles](docs/F21/01-fundamentos-prenomina.md). Migración 088; módulo opt-in, periodos borrador por empresa no solapados, retiro idempotente, acceso administrativo restringido y auditoría atómica. Sin datos de empleados, cálculo monetario, dispersión ni nómina fiscal. Integrada; CI #403/#404 aprobados.

### F21.02 — Consolidación de asistencia, turnos e incidencias operativas
[Contratos y controles](docs/F21/02-consolidacion-asistencia.md). Migración 089; proyección provisional por turno/periodo, minutos observados solo con marcas oficiales válidas, manejo de faltantes, revisión, ausencia y sustitución, paginación y privacidad. Sin cálculo salarial ni exportación. Integrada (PR #102; CI #407/#408/#409 aprobados).

### F21.03 — Validación, revisión y autorización exclusivamente preliminar
[Contratos y límites](docs/F21/03-revision-autorizacion-preliminar.md). Migración 090; versiones de proyección inmutables, revisión independiente, autorización preliminar separada y auditoría atómica. Sin cálculo de salarios, exportación, dispersión ni autorización laboral. Integrada (PR #103; CI #415/#416 aprobados).

### F21.04 — Historial, privacidad y reportes autorizados exclusivamente preliminares
[Contratos y riesgos](docs/F21/04-historial-privacidad-reportes.md). Migración 091; historial por versión sin identidades, proyección agregada con supresión por trabajadores distintos y exportación auditada exclusivamente para la última versión activa autorizada y vigente. Sin dispersión, cálculo salarial ni datos reales. Integrada (PR #104; CI #421/#422 aprobados).

### F21.05 — Auditoría integral y puerta de cierre técnico de prenómina
[Matriz y riesgos residuales](docs/F21/05-auditoria-cierre.md). Migración 092; invariantes defensivos de decisión, consistencia de bloqueadores, caducidad explícita por límite, contrato de 11 RPC y pruebas integrales y concurrentes. Cierre técnico backend/sandbox acreditado (PR #105; CI #427/#428 y main #429 aprobados). Sin autorización de producción, pago, cálculo fiscal ni datos reales.

### F22.01 — Fundamentos de administración comercial
[Contrato y alcance](docs/F22/01-fundamentos-comerciales.md). Migración 093; catálogo de referencias por cliente, módulo opt-in, permisos, retiro inmutable, idempotencia y auditoría transaccional. Backend sandbox integrado (PR #106; CI #433/#434 y main #435); sin cotizaciones vinculantes, datos fiscales, facturación, cobro ni integraciones reales.

### F22.02 — Borradores versionados de propuestas comerciales
[Contrato y límites](docs/F22/02-propuestas-versionadas.md). Migración 094; simulación de una referencia de servicio, aritmética entera, historial inmutable, versiones con concurrencia optimista, auditoría atómica. Integrado (PR #107, CI #438/#439 y main #440); sin obligaciones, envío, facturación, cobro ni datos reales.

### F22.03 — Revisión y autorización comercial interna no vinculante
[Contrato y límites](docs/F22/03-revision-interna.md). Migración 095; decisiones inmutables por versión, revisión independiente, autorización interna separada, solicitud de cambios, vigencia UTC y estado histórico explícito. Integrada (PR #108; CI #443/#444 y main #445 aprobados); sin aceptación contractual, envío, facturación ni cobro.

### F22.04 — Historial, indicadores comerciales, privacidad y reportes autorizados
[Contrato y límites](docs/F22/04-historial-reportes.md). Migración 096; historial por versión, indicadores de cabeceras por cliente, supresión complementaria, importes simulados separados por moneda/unidad y exportación JSON auditada. Integrada (PR #109; CI #450/#451 aprobados); sin aceptación contractual, envío, facturación, cobro ni datos reales.

### F22.05 — Auditoría integral y puerta de cierre técnico comercial
[Matriz y riesgos](docs/F22/05-auditoria-cierre.md). Migración 097; semántica única de estado efectivo, protocolo defensivo de bloqueo en inserciones de decisiones, contrato de 12 RPC/11 auxiliares, QA integral y concurrencia. Cierre técnico backend/sandbox acreditado (PR #110; CI #455/#456 y main #457 aprobados); no autoriza producción, datos reales, contratos ni facturación.
