# F05.05 — Auditoría integral y puerta de cierre de F05

**Estado: en validación.** F05.01–F05.04 integradas; el cierre técnico de F05 queda condicionado al CI del PR de auditoría, integración a main y CI posterior. No constituye aprobación de producción ni de piloto.

## Evidencias precedentes

| Bloque | PR | CI de aceptación del PR | CI posterior en main | Migración |
| --- | --- | --- | --- | --- |
| F05.01 Relevo preliminar | [#17](https://github.com/CelizD/Seguridad-Vorantheus/pull/17) | [#71](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50707776673) | [#72](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50710320011) | 016 |
| F05.02 Fotos protegidas | [#18](https://github.com/CelizD/Seguridad-Vorantheus/pull/18) | [#75](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50710676156) | [#76](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50710885751) | 017 |
| F05.03 Firmas | [#19](https://github.com/CelizD/Seguridad-Vorantheus/pull/19) | [#81](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50711333394) | [#82](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50711540421) | 018 |
| F05.04 PDF maestro | [#20](https://github.com/CelizD/Seguridad-Vorantheus/pull/20) | [#87](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50712693530) | [#88](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50712885934) | 019 |

CI #79 falló por la secuencia de prueba de la firma entrante; ocurrió antes de la entrada confirmada. El PR #19 corrigió la prueba sin relajar autorización. CI #85: PostgreSQL y 67 pruebas Node aprobados, TypeScript falló por estrechamiento de tipo del PDF de descarga. PR #20 corrigió la lectura del payload sin suprimir validación del hash, tamaño ni encabezado. CI #87 completo aprobado.

## Matriz de aceptación F05.05 (pendiente de nuevo CI)

| Verificación | Evidencia automatizada |
| --- | --- |
| RLS y mínimo privilegio | 4 tablas privadas con RLS y sin grants de anon/authenticated/service_role; 13 RPC solo authenticated y SECURITY DEFINER con search_path explícito vacío; 6 helpers internos revocados |
| Identidad de turno, mismo puesto, dos guardias | Preparación y recepción aplicadas a turnos reales de fixture, foto y firma propias; casos de actor incorrecto, firma sin foto o recepción, turno sin entrada y salida confirmada |
| Integridad de evidencias | Hash de foto, trazado y snapshot; HMAC contextual; reenvíos exactos y rechazo de una segunda firma; PDF conserva recibos después de retirar bytes temporales |
| Integración F02/F03/F04/F05 | Guardia registra asistencia, inicia y cierra rondín incompleto, registra bitácora, visitante e incidente, prepara relevo, firma; entrante confirma recepción y firma |
| Puerta del PDF maestro | No prepara con rondín sin PDF ni con asistencia pendiente de revisión. Se conserva el PDF de rondín separado; el manifiesto incluye su hash. Un fixture SQL de pendiente representa la condición previa (no simula un flujo de revisión real) |
| Aislamiento y revocación | Otra empresa, supervisor trasladado a otra instalación, guardia suspendido; rechazo de preparación, commit y descarga del supervisor aun con HMAC anteriormente válido |
| Atomicidad e idempotencia | Manifest obsoleto no retira evidencia, commit repetido devuelve PDF original; solo una fila y auditoría. Hash, tamaño, RLS y no-store |
| Privacidad | Sin bytes de fotos/trazos/PDF, secretos o textos operativos en audit details; guardias solo estado del documento maestro; supervisor asignado descarga |
| Validación del PDF | Generación real de PDF-lib con datos sintéticos, apertura, paginación A4 de texto largo, límites, rechazo de firmas adulteradas y turnos/entradas incoherentes |
| Seguridad del commit | Migración 020: bloqueos compartidos de membresía/asignación antes de bloqueo del turno y relevo; revalidación de alcance |

Suites: `tests/sql/f05_contract.sql`, `tests/sql/f05_integral.sql`, suites de cada bloque y `tests/handover-master.test.mjs`. La prueba SQL usa un PDF sintético válido ya utilizado por rondines; generación PDF real se acredita por prueba Node independiente. No es una prueba de concurrencia de sesiones independientes ni un flujo completo de navegador autenticado.

## Pendientes antes de piloto o producción

- Validar autenticación real, revocación de sesiones, cámaras, firma táctil, accesibilidad, alternativa de firma autorizada, flujos de turnos sin relevo/cancelaciones y revisión visual del PDF en dispositivos reales.
- Aprobar tratamiento de datos personales y retención, incluyendo WAL/backups y descargas. La limpieza transaccional afecta tablas activas, no elimina archivos ya descargados ni respaldos.
- Validar sincronización de dispositivos: el servidor no conoce capturas locales no enviadas; supervisor debe revisar colas antes de confirmar. Capturas F05 en línea.
- Validar concurrencia con sesiones distintas y límites de frecuencia/carga; no afirmar ausencia de vulnerabilidades por CI.
- El PDF no adjunta los PDF de rondines y bloquea generación al exceder límites (4 MB, 180 páginas y límites de registros). No hay reconstrucción unilateral ni firma electrónica avanzada.
- El criterio de piloto de 95% de turnos con PDF maestro requiere medición real; no acreditado.

## Puerta de cierre

1. CI íntegro del PR F05.05 (domain + postgres) aprobado.
2. Integración autorizada y CI íntegro de main aprobado.
3. Registrar commit, CI, acta y riesgos; entonces cerrar F05 para sandbox.
4. F06: centro de monitoreo reducido, portal de cliente, pruebas de campo y piloto según roadmap; no despliegue de producción automático.
