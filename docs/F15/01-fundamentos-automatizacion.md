# F15.01 — Fundamentos del módulo de automatización

F14 cerrada técnicamente para sandbox. F15.01 registra únicamente borradores de simulación; no existe motor de ejecución, evaluación ni integración externa.

## Modelo y permisos
- Migración 062: preferencia empresarial `automation` inicialmente deshabilitada para empresas existentes y nuevas; sólo propietario la modifica. Habilitar permite configurar borradores, nunca activar ejecución.
- Catálogo privado de reglas por empresa e instalación, código ASCII normalizado único en instalación, modo fijo `simulation`. Sin código, SQL, expresiones libres, URLs, credenciales, destinatarios ni horarios programados. Tres condiciones propuestas con comparación mayor o igual:
  - `coverage_gap`: personas faltantes respecto a cobertura objetivo por puesto, 1–1000. Fuente futura: cobertura/monitoring.
  - `form_pending_minutes`: tiempo desde asignación todavía pendiente, 1–43200 minutos. Fuente futura: formularios; no supone fecha de vencimiento contractual.
  - `maintenance_open_minutes`: tiempo desde apertura de mantenimiento no completado, 1–43200 minutos. Fuente futura: equipo/activos; no certifica seguridad del equipo.
- Dos acciones previstas exclusivamente como vistas previas: `review_preview` y `notice_preview`. No generan tareas, comunicados, alertas, llamadas, cambios de turno ni accesos físicos.
- Propietario/administrador crean y archivan; supervisor asignado consulta borradores sin archivar de sus instalaciones. Guardias, monitoristas, operaciones, auditor, HR y portal cliente excluidos de este incremento. No se consulta ni evalúa información de origen todavía; la disponibilidad/permiso de los módulos fuente deberá comprobarse en F15.02.
- Actor derivado de auth.uid() y membresía activa; FK compuesta de ámbito, bloqueos de membresía/empresa/módulo/instalación para mutaciones. Alta idempotente por actor/UUID, conflicto si cambia regla o ámbito. Archivo definitivo e idempotente sin reutilizar código. No existe edición, restauración, publicación ni activación de regla.
- RLS sin grants directos incluso service_role; tres RPC autenticadas SECURITY DEFINER, search_path vacío. CHECK fija modo simulation y combos de umbral, tipo y acción. Auditoría transaccional de creación/archivo sin contenido libre.
- Pantalla /account/automation y preferencia empresarial; catálogo paginado 50 filas + una para detectar siguiente.

## Verificación y riesgos
SQL: opt-in, rol, alcance, modos y acciones rechazadas, umbrales, conflictos, rollback, auditoría, archivo, revocación, ausencia de envío y grants; dominio y smoke web de ruta protegida. Datos sintéticos. No se acredita capacidad, funcionamiento Auth real ni ejecución (no existe). Las condiciones y vistas previas son una propuesta de alcance para desarrollar F15.02; se requiere autorización explícita y controles adicionales antes de evaluar fuentes reales, activar procesos o integrar servicios. El módulo no sustituye controles humanos, atención de emergencia ni protocolos de seguridad. No usar datos reales en sandbox.
