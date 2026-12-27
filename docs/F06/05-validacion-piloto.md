# F06.05 — Validación integral y preparación del piloto

Estado: candidato técnico de sandbox, no lanzamiento comercial. La suite de F06 integró las migraciones 001–024 y añadió una prueba de coherencia entre monitoreo, ubicación puntual, estadísticas y portal. No sustituye Supabase Auth real, pruebas de dispositivos, restauración ni aceptación del cliente.

## Matriz de aceptación
| Caso | Evidencia automatizada | Campo / pendiente |
|---|---|---|
| Roles internos y cliente | tests/sql/f06_integral.sql: propietario, supervisor, monitor, dos guardias, dueño ajeno, cliente y no verificado | probar login confirmado y revocación con sesiones reales de staging |
| Aislamiento y módulos | suites F01–F06: otro tenant, otra instalación, permisos revocados, módulo desactivado | repetir con dos empresas ficticias y enlaces copiados |
| Asistencia y rondín | entrada, QR, muestra reciente, ronda incompleta y salida; coherencia de cuatro vistas | cámara real, GPS denegado, QR revocado, offline y reenvío |
| Portal | datos agregados, cliente ajeno denegado, revocación | usuario externo sin membresía interna; comprobar ausencia de nombres, fotos y GPS |
| Evidencias y PDF | suites F03/F05, pruebas de dominio | abrir PDF individual (≤5 MB) y maestro; confirmar borrado temporal, almacenamiento y descarga |
| Operación offline | pruebas de cola y Chromium existentes | Android/iOS, corte de red, reinicio, rechazo, sincronización y pérdida cero |
| Seguridad y rendimiento | RLS, SQL y auditoría, npm audit en CI | medición p50/p95, concurrencia, límites, copias y restauración; revisión de privacidad |
| Alertas | estadísticas 7/30 días, transición del turno | comprobar fechas UTC (día actual parcial); no son avisos push ni emergencias |

## Preparación del entorno aislado
1. Crear un proyecto Supabase de staging separado y un despliegue HTTPS no productivo; limitar accesos, habilitar confirmación de correo y configurar URLs de retorno exactas.
2. Aplicar en orden todas las migraciones de `supabase/migrations/` (97 archivos, hasta `202612200097`) contra un proyecto vacío de staging y ejecutar `supabase/checks/verify-schema.sql`. No ejecutar scripts/test-db.sh ni bootstrap.sql sobre staging o producción: simulan auth sobre una base desechable.
3. Configurar variables según .env.example; claves privadas solo en el entorno de provisioning, nunca en el navegador. Configurar evidencia con scripts/configure-patrol-evidence.mjs de acuerdo con F03.03. Verificar backup y restauración aislada antes de probar.
4. Crear empresas A/B, clientes y sitios distintos, puestos, turnos y cuentas ficticias. Asignar supervisor/monitor solo a A1; conceder portal a una identidad confirmada independiente. Configurar QR de prueba.
5. Ejecutar flujo completo entrada → rondín → evidencia → salida/relevo → PDF maestro; comparar panel y portal. Repetir con conexión interrumpida y reintento. Probar revocaciones e intentos fuera de ámbito. Usar fotos ficticias; nunca INE, rostros o placas reales.
6. Medir latencia de las cuatro consultas con volumen representativo y registrar p50/p95, errores, filas y concurrencia; objetivo inicial propuesto p95 ≤ 2 s en staging, sin acceso cruzado. Medir también sincronización y generación PDF por separado.
7. Registrar cada prueba con fecha, SHA, entorno, rol, resultado, evidencia anonimizada y responsable; no adjuntar secretos. Si un caso falla, abrir incidencia y no marcar aprobado.

## Piloto de dos semanas — indicadores ya definidos en ROADMAP
- ≥90% rondines completos / rondines realizados.
- 100% registros recuperados / registros pendientes válidos tras sincronización (conflictos explícitos no se pierden).
- ≥95% turnos con PDF maestro / turnos elegibles finalizados.
- PDF por rondín ≤5 MB (límite técnico implementado 4 MB).
- ≥1 consulta semanal del portal por cliente participante.
- ≥80% de guardias usan la PWA sin ayuda tras dos semanas.
- Registrar denominadores y exclusiones; sin muestra, indicador no evaluado. Revisar diariamente pérdida de registros y accesos indebidos.

## Go / no-go
Bloquean piloto real: fuga de datos, pérdida de registros, corrupción de PDF, permisos o revocación fallidos, falta de restauración probada o consentimiento/aviso de privacidad pendiente. Resolver antes de introducir datos reales. El responsable de Vorantheus y el cliente deben aprobar explícitamente alcance, retención, dispositivos y soporte. No prometer rastreo continuo, alarma de pánico, INE automatizada o borrado IA de placas; siguen fuera del MVP.

| Validación | Resultado |
|---|---|
| CI del candidato | Consultar el PR y los jobs del SHA exacto |
| Staging Supabase y dispositivos | Pendiente |
| Carga representativa y recuperación | Pendiente |
| Aprobación piloto / producción | Pendiente |

Ante incidencia crítica, suspender pruebas, preservar evidencia sin PII, revocar sesiones/credenciales comprometidas y restaurar en entorno aislado si procede. No hacer rollback destructivo de migraciones; preparar corrección y comprobar restauración.
