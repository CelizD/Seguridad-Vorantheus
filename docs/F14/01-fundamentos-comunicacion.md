# F14.01 — Fundamentos de comunicación interna

F13 cerrada técnicamente sólo para sandbox y simulacros. El módulo de comunicación no sustituye canales de emergencias.

## Alcance
- Migración 057: preferencia empresarial `communication` inicialmente deshabilitada para empresas existentes y nuevas; sólo propietario puede modificar la preferencia.
- Catálogo privado de canales por empresa e instalación, código ASCII normalizado único por instalación, tres categorías fijas: operations, handover, announcements. No nombres personales, texto de mensajes ni destinos externos. No introducir información confidencial en códigos.
- Propietario y administrador crean y archivan; supervisor, monitorista y guardia activos consultan sólo canales activos de sus instalaciones asignadas. Otros roles y portal cliente excluidos. Archivo definitivo sin borrar ni reutilizar el código; sin restauración en este incremento.
- Actor derivado de auth.uid(), no del navegador. FKs de alcance; idempotencia de alta por actor/UUID y rechazo de conflicto; archivo idempotente. Bloqueo de membresía, empresa, módulo e instalación en escrituras. Auditoría transaccional sin texto de mensajes. RLS sin acceso directo y tres RPC autenticadas, SECURITY DEFINER con search_path vacío.
- Consulta paginada por código (50 visibles, 51 para detectar siguiente); pantalla /account/communication y preferencia en configuración empresarial. La revocación de rol/asignación/módulo bloquea nuevas consultas; no revoca datos ya vistos.

## Verificación
Pruebas de dominio, SQL con dos empresas y dos instalaciones, alta y archivo, aislamiento, denegación de roles, revocación, reintentos, rollback, auditoría, integridad y grants; smoke web de ruta protegida. El CI PostgreSQL usa datos sintéticos.

## Fuera de alcance en F14.01
No hay mensajes, notificaciones, confirmaciones de lectura, adjuntos, push, tiempo real, cola offline, exportaciones, llamadas, despacho ni integración con pánico. La mensajería interna autorizada se documenta en [F14.02](02-mensajeria-interna.md). Retención, moderación, capacidad, autenticación real, pruebas de campo y privacidad requieren validaciones adicionales antes de piloto o producción.
