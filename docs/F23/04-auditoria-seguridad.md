# F23.04 — Auditoría integral de seguridad, permisos, privacidad y aislamiento multiempresa

Estado: **abierta**. Línea base: main 46bf9848, CI #474 aprobado; trabajo exclusivo en sandbox. No se acredita producción, cumplimiento normativo, seguridad de una infraestructura real ni cierre de F23.

## Inventario y controles

| Superficie | Evidencia y comprobación de este incremento |
|---|---|
| 97 tablas de aplicación | Catálogo RLS; ausencia de grants directos a anon y a authenticated/service_role en sv_private. No presume que toda política individual sea correcta. |
| 286 firmas RPC previstas | Verificación exacta de EXECUTE para anon/authenticated/service_role, incluida la revocación de funciones retiradas; contexto SECURITY DEFINER con search_path vacío, salvo bootstrap invoker retirado. |
| Funciones sv_private | Enumeración efectiva de roles, seis helpers de política permitidos y search_path vacío en definers. Sin acceso directo a datos privados. |
| Identidades | Regresión transaccional sintética: admin en A y guardia en B, sitio asignado, empresa C ajena, suspensión de membresía/empresa, correo no confirmado, soporte de plataforma sin rol de empresa. |
| Archivos privados | 21 handlers identificados por inventario estático; endurecimiento de tres GET (reporte de rondín, foto personal, etiquetas) y cabecera CORP compartida; smoke negativo para siete rutas de artefactos. |
| Auditoría/privacidad | Regresión de visibilidad de auditoría por rol, prohibición de lectura directa y soporte sin permiso. No se usan datos personales reales. |

## Hallazgos y medidas

- SEC-01: faltaba rechazo explícito de Fetch Metadata cross-site en tres GET sensibles. Se deniega antes del acceso al recurso y se conserva no-store; CORP same-origin en respuestas privadas de evidencia y foto. Defensa adicional, no sustituye sesión, origen de mutaciones ni RPC/RLS.
- SEC-02: consultas de foto personal y PDF de rondín admitían parámetros adicionales o duplicados. Se exige conjunto exacto y unicidad; se mantiene la autorización existente.
- SEC-03: verificación de esquema no comprobaba todos los grants efectivos de helpers privados ni distinguía todos los privilegios de service_role. Se extiende el chequeo de catálogo sin migrar ni modificar datos.
- SEC-04: las pruebas previas cubrían actores separados y múltiples módulos. Se añade una identidad con roles distintos simultáneos, revocación por membresía/empresa y separación de staff.

## Evidencia y límites

- npm test y smoke web comprueban regresiones estáticas y HTTP sin configuración externa; el smoke no acredita sesión real autenticada ni entrega de archivo.
- PostgreSQL desechable: ejecutar runners existentes con opt-in; la nueva prueba revierte sus datos. PGlite se registra pero no sustituye PostgreSQL y no demuestra carreras.
- No se habilitan funcionalidades productivas, secretos, integraciones, notificaciones reales, ni se conecta a Supabase de producción.

## Pendientes de auditoría integral

- Autenticación, refresh y revocación real en staging aislado; Data API real y políticas Storage/buckets y metadatos, incluidos usuarios suspendidos.
- Pruebas negativas autenticadas de todas las rutas, exports y RPC por matriz rol/empresa/instalación; exposición de errores y minimización de campos.
- Revisar permisos externos, protección de main, dependencias, secretos y rotación, registros y retención/eliminación autorizada; no afirmar cumplimiento legal sin evaluación independiente.
- F23.05–06: infraestructura, continuidad, recuperaciones, brechas y deuda. F23.07: matriz de aceptación y acta condicionada.
- CI de este incremento pendiente; no fusionar ni cerrar hasta verificarlo y registrar riesgos restantes.
