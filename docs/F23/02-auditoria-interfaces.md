# F23.02 — Auditoría integral de interfaces, navegación, accesibilidad y flujos por rol

Base auditada: [`03fd02387d052861fcb5d192efdcdcb30ae0b734`](https://github.com/CelizD/Seguridad-Vorantheus/commit/03fd02387d052861fcb5d192efdcdcb30ae0b734). Fecha: 2026-12-27. Revisión estática de las 89 páginas Next App Router (no sólo del inventario), navegación principal, PWA, Staff, portal cliente, helpers de acceso, estilos y scripts HTTP/Chromium. [Catálogo de rutas](02-rutas-ui.json): evidencia textual de guardas de acceso, encabezados localizados, links literales y claves de módulos en cada archivo de la base; las expresiones dinámicas y componentes delegados requieren inspección adicional. No es un análisis automático de accesibilidad ni prueba del permiso efectivo de RLS.

## Cobertura de flujos

| Superficie | Páginas en base | Condición / recorrido a validar |
| --- | ---: | --- |
| Inicio y confirmación | 2 | Sin sesión/configuración, correo confirmado, errores, invitación y alta de empresa autorizada |
| Cuenta / administración | 69 | Selección de empresa, rol, sitio, módulo, enlaces, estados vacíos, acciones, paginación y exportación |
| PWA guardia y supervisor | 16 | Turno confirmado, rondín, captura, cola, pérdida de red, cambios de sesión, QR, autorización |
| Cliente | 1 | Identidad confirmada más grants propios y alcance del portal; puede ser externo a membresías |
| Staff | 1 | Rol de plataforma independiente, empresas, permisos de gestión y auditoría; no concede acceso empresarial |

| Actor (roles declarados, no autorización efectiva) | Entrada principal y alcance de UI observado |
| --- | --- |
| owner | Cuenta, administración, invitaciones, roles fijos, módulos, auditoría, personal, turnos y paneles según opt-in; operaciones propias cuando corresponda al destino |
| admin | Administración y auditoría; no gestión de roles reservada al propietario; personal y turnos; paneles según módulo |
| supervisor | Paneles por asignación, supervisión, asistencia, PWA, revisión; gestión restringida según destino |
| guard | PWA, turnos, credencial personal, rondines, consignas, formularios asignados y capturas sujetas a turno/módulo |
| monitor | Credencial, turnos propios, centro de monitoreo cuando habilitado, comunicación y simulacros cuando habilitados; no panel de programación |
| auditor | Auditoría empresarial; no asumir acceso operativo por la etiqueta del rol |
| operations / hr | Roles catalogados; sin paneles específicos localizados en el menú principal; determinar alcance en F23.03/04 |
| Cliente externo | /client, grants por cliente/instalación, consulta y paginación; no inferir acceso por rol empresarial |
| Staff superadmin / platform_admin / support | /staff, registro/configuración según rol, gestión de Staff sólo superadmin; soporte sin operaciones de gestión |

Las pantallas verifican identidad y contexto en servidor y consultan RPC/RLS; ocultar enlaces no concede ni revoca autorización. Cada destino, acción POST, descarga y cambio de empresa necesita prueba end-to-end autenticada con datos ficticios y al menos dos organizaciones.

## Hallazgos y cambios

| ID | Hallazgo | Corrección o pendiente | Prioridad |
| --- | --- | --- | --- |
| UI-01 | /guard mostraba formularios aun con módulo forms deshabilitado. La bandeja RPC requiere módulo y personal activo. | Se consulta opt-in en servidor con empresa seleccionada; enlace falla cerrado. La elegibilidad personal y las asignaciones siguen verificadas en RPC. | Media |
| UI-02 | /account/shifts mostraba ausencias/sustituciones aun si monitoring estaba deshabilitado; ambos destinos lo requieren. | Enlaces visibles sólo con opt-in confirmado. | Media |
| UI-03 | Calendario de cobertura ofrece programación de turnos al monitor, que no cumple canSuperviseShifts. | Enlace y acceso a ausencias usan el mismo helper que la pantalla destino. | Media |
| UI-04 | AdminShell rotulaba todos los enlaces back como Mis empresas, incluso cuando apuntan a otro panel. | Texto distinto si back no es /account. | Baja |
| UI-05 | Enlaces de emergencias, automatización e integraciones podían parecer operativos aunque las páginas contienen avisos de simulación. | Etiquetas y títulos explícitos desde navegación; sin activación real. | Alta |
| UI-06 | F21 y F22 carecen de páginas/actions/handlers dedicados. | Pendiente: UI preliminar/no vinculante con roles y RPC reales en sandbox; no habilitar nómina, pagos o contratos. | Alta |
| UI-07 | Menú principal largo, jerarquía de navegación y experiencia por rol aún no acreditadas. | Validar flujos reales, permisos de roles operations/hr, selección y cambio de contexto; agrupar sin quitar accesos legítimos. | Media |
| UI-08 | Smoke HTTP cubre rutas en modo sin configuración, pero no flujos con sesiones. PWA verifica worker, QR, colas y simulación de recibos, no pantallas privadas completas. | Smoke ahora descubre pages y exige caso de prueba para cada privada; se añaden comprobaciones públicas reales Chromium. Pendiente pruebas autenticadas. | Alta |
| UI-09 | Se observaron etiquetas y foco visible, lang es-MX, layouts adaptables y regiones/tablas accesibles en partes del código; no existe evidencia de conformidad WCAG global. | Evaluar reflow, teclado, foco, contraste, semántica de tablas, mensajes, zoom, lectores de pantalla y dispositivos en las vistas privadas. | Alta |

## Validación

- [Smoke HTTP](../../scripts/smoke-web.mjs): 87 páginas privadas probadas con redirección 307 y no-store al faltar configuración (más handler de etiquetas); las dos páginas públicas tienen casos propios. Comprobación de descubrimiento de archivos para evitar que nuevas páginas queden sin probe. Los parámetros dinámicos actuales [id] utilizan UUID ficticio; nuevas convenciones de ruta deben añadirse deliberadamente.
- [Chromium](../../scripts/test-pwa-browser.mjs): nuevos casos de acceso público a 320, 768 y 1280 px, nombre accesible de campos, botones inhabilitados sin configuración, región de estado, heading, idioma, disclosure de registro por Enter y ausencia de overflow horizontal. No se exponen fixtures privados ni se relaja autorización.
- Pruebas existentes de dominio, roles y permisos, CI en PostgreSQL 16, smoke HTTP/PWA, typecheck y build continúan obligatorios.
- Para cerrar brechas UI: probar con dos empresas ficticias, roles owner/admin/supervisor/guard/monitor/auditor/operations/hr, cliente externo y los tres Staff, módulos on/off, sesiones vencidas, cambio de empresa en dos pestañas, acceso directo a URL no autorizada, rechazos, RLS, exportaciones, offline, dispositivos móviles y teclado. Capturar evidencia anonimizada. Las pruebas privadas de navegador y accesibilidad completa siguen pendientes hasta contar con entorno aislado autorizado; no usar Supabase ni datos reales.

Estado: auditoría estática y primeras correcciones preparadas, CI pendiente. No implica cierre de F23, piloto, conformidad WCAG, operación de pánico/emergencias real ni producción.

## Acta de integración F23.02 — 2026-12-27

PR [#114](https://github.com/CelizD/Seguridad-Vorantheus/pull/114), cabeza `18628316c529ef4d19aa228aa333ae28ce0f38b8`. Ambos jobs domain/postgres aprobados en [CI #467](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/52166504045) y [CI #468](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/52166523579); fusión squash `d4f870bf804c324a09b242609b4dbe45f522effe`, [CI main #469](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/52166781624) aprobado en ambos jobs. Concluye la entrega de auditoría estática y correcciones acreditadas por CI; UI-06–09 siguen abiertas para cierre integral, incluyendo flujos autenticados y accesibilidad privada. Vercel sigue limitado por cuota (no se alteró configuración). No se declara producción o cumplimiento WCAG.
