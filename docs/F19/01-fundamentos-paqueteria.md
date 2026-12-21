# F19.01 — Fundamentos de paquetería y puntos de recepción
Estado: en desarrollo, sandbox; migración 080. No se habilita producción ni piloto.

- Módulo opcional parcels, desactivado por defecto en organizaciones nuevas/existentes. Independiente de activos/mercancías, visitantes y equipos.
- Configuración por empresa, instalación y puesto existente. Una única configuración activa por puesto; alta idempotente por actor/solicitud, retiro irreversible y nueva versión si se vuelve a habilitar. Sin cambios físicos ni permisos de entrega.
- Propietario/administrador activos gestionan; supervisor activo consulta sólo instalaciones asignadas; demás roles no acceden a configuración. Organización activa, módulo habilitado y ámbito exacto obligatorios. Las escrituras bloquean el ámbito, preservan inmutabilidad y se auditan transaccionalmente.
- RPC: register_parcel_receiving_point, retire_parcel_receiving_point, list_parcel_receiving_points. RLS y ausencia de grants directos a tabla/helper; lista proyecta punto, puesto, nombre existente y fechas, filtro de estado y cursor UUID (máximo 51, 50 visibles). No expone actor, solicitud ni datos del destinatario.
- Esta fase no registra paquetes, números de rastreo, destinatarios, documentos, fotos, firmas ni entregas. No verifica contenido, legitimidad ni custodia. La configuración no implica aceptación de mercancías reales.
- Pruebas de opt-in, aislamiento tenant/instalación, roles, alta idempotente, duplicados, retiro/versionado, proyección, auditoría e inmutabilidad. CI pendiente.

## Roadmap propuesto
F19.02: registro de recepción y documentación mínima por turno y punto habilitado; F19.03: custodia, entrega autorizada y trazabilidad; F19.04: historial, privacidad, seguimiento y reportes autorizados; F19.05: auditoría integral, pruebas concurrentes y cierre sandbox. Se deberán validar criterios de privacidad y retención antes de manejar datos reales.
