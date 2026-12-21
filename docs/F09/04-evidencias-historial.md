# F09.04 — Evidencias e historial

F09.03 integrada con [PR #41](https://github.com/CelizD/Seguridad-Vorantheus/pull/41), CI [#169](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50740117732), [#170](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50740138165) y [#171 main](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50740484946) aprobados.

## Evidencia de hallazgos
- Fotografía opcional; no certifica presencia, identidad ni resolución. Reutiliza captura con ocultamiento manual irreversible antes de enviar, recomposición JPEG en servidor y eliminación de metadatos por re-encoding. No subir originales, rostros, placas, datos médicos ni documentos personales.
- JPEG procesado de 100 a 64 000 bytes, máximo 3 fotos por revisión y 20 por hallazgo. Base privada (bytea) conforme al patrón de relevos, no bucket público. La fila del hallazgo se bloquea y crea una versión lógica no modificada para proteger el cupo incluso bajo aislamiento de snapshot. El hash SHA-256 corresponde al archivo normalizado.
- Propietario/administrador agregan evidencia en estados abierto, asignado o pendiente de verificación. Supervisor solo cuando es el reportante de un hallazgo abierto o el responsable actual de uno asignado. El cierre impide nuevas fotos hasta una reapertura. Reintentos exactos autorizados conservan recibo, sin cambios de estado.
- Detalle, historial y descargas: mismo alcance que F09.03 (gestores de la empresa; supervisor reportante o responsable vigente por instalación). Exige autorización vigente y módulo activo en cada RPC. La reasignación retira acceso al antiguo responsable salvo que sea también reportante.
- HMAC con dominios supervision-photo y supervision-read, ligado a actor, empresa, sitio, hallazgo, revisión/solicitud/digest o foto. Reutiliza PATROL_EVIDENCE_SERVER_KEY y configuración DB de F03.03; no se introduce otra clave. Servidor comprueba tamaño, formato, hash, origen y sesión. Descarga privada no-store, sin URL pública ni registro del binario en auditoría.
- Metadatos de fotos e historial de acciones paginado por revisión, sin bytes en listados. El archivo conserva la revisión original; no se modifica ni elimina desde la API.

## Pruebas y pendientes
Migración 036 después de 035. Pruebas de firmas, cuotas, replay exacto, revisión obsoleta, archivo y digest, acceso entre roles, revocación y reasignación, auditoría y cursor. Smoke web para ruta privada, origen y ausencia de configuración. Sin aprobación de staging Auth real ni del piloto. Pruebas independientes de concurrencia en F09.05; antes de datos reales, definir retención/eliminación autorizada, respaldo y capacidad, y probar redacción en dispositivos. No hay modo offline ni descarga masiva.
