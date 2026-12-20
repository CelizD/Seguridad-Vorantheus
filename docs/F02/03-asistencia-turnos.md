# F02.03 — Asistencia y gestión de turnos

## Flujo de uso
1. El propietario/administrador invita al personal, completa su expediente y le asigna una instalación y puesto (F01.02, F01.03, F02.02).
2. Opcionalmente configura la ubicación de asistencia por instalación: centro GPS y radio entre 25 y 2,000 m. Guardar/quitar la regla afecta **solo a nuevos turnos**.
3. En Turnos y asistencia, programa un turno individual indicando colaborador/puesto, fecha y hora locales de inicio y fin, zona horaria y tolerancia de retardo (0–60 min; 10 por defecto). Si es nocturno, indica la fecha siguiente para el fin.
4. El colaborador ve sus turnos en línea desde Mis turnos, también dentro de la PWA (/guard/shifts). Puede marcar entrada y salida. Si corresponde, la aplicación solicita una única lectura de ubicación al pulsar el botón.
5. Administración consulta todos los turnos de su empresa; supervisores solo los de las instalaciones asignadas. Todos pueden reducir el periodo por fecha local de la instalación/turno. Si hay más de 500 resultados, se advierte y se pide reducir el rango.

## Reglas de MVP
- Propietario y admin programan/cancelan; supervisor consulta su ámbito, y guardia/supervisor/monitorista registran exclusivamente sus propias marcas. Staff de plataforma no obtiene permisos de empresa por su rol Staff.
- Requiere expediente y membresía operativa activa (correo verificado) y asignación vigente al puesto. No se permiten turnos superpuestos para el mismo colaborador en la misma empresa. Intervalos adyacentes son válidos y pueden existir múltiples guardias en un puesto. Las empresas están aisladas, por lo que no se comparan agendas de distintos tenants.
- Duración máxima 24 h reales; programación desde 60 min atrás hasta 180 días hacia delante, sin crear turnos terminados. Zonas mexicanas seleccionables y UTC, Tijuana como predeterminada. Al convertir en PostgreSQL se rechazan minutos locales omitidos o repetidos por cambios de horario en las zonas admitidas. Inicio/fin persistidos como instantes UTC junto a zona IANA. El cálculo usa hora del servidor.
- Entrada desde 60 min antes del inicio hasta antes del fin, una sola entrada y salida por turno. Si hay un turno abierto de ese colaborador y empresa, deberá cerrarlo primero. La salida exige entrada; puede completarse después del fin y, si retiraron la asignación, todavía se admite la salida propia de un turno abierto si la membresía operativa sigue activa.
- Cancelación solo sin marcas y antes del fin; se conserva el registro y auditoría. Para reprogramar, cancelar y crear otro. Una persona suspendida no puede crear/repetir marcas. Los históricos se conservan.
- Estados derivados: programado, esperando entrada, entrada pendiente con retardo, en servicio, salida pendiente, concluido, sin registro de entrada y cancelado. El retardo usa tolerancia y se muestra en minutos desde el inicio; el tiempo entre marcas es tiempo transcurrido, **no** horas remunerables ni cálculo de nómina. Estado sin entrada no equivale a sanción laboral automatizada.
- Los registros se confirman con UUID de recibo y fecha del servidor. Claves únicas por turno/tipo y solicitud; la repetición devuelve la marca original, no la modifica. Las mutaciones se serializan mediante una escritura de control de la fila de membresía; las asignaciones se bloquean durante su uso. No se admiten marcas retroactivas aportando un reloj del cliente.

## Ubicación y minimización de datos
No hay seguimiento continuo. La API Geolocation requiere permiso y contexto seguro (HTTPS/localhost de prueba). Si el dispositivo no entrega una lectura válida, el colaborador puede reintentar o registrar explícitamente sin ubicación. Con regla de sitio, el servidor calcula la distancia geodésica aproximada y clasifica:
- Dentro: distancia + precisión declarada ≤ radio.
- Fuera: distancia − precisión declarada > radio, con precisión ≤100 m.
- Imprecisa: precisión >100 m o intervalo de incertidumbre cruza el radio.
- Sin ubicación: regla configurada pero sin muestra.
- Sin regla: instalación sin referencia en el momento de programar.

Fuera, imprecisa y sin ubicación permiten conservar la marca con advertencia para revisión humana. Aplica política de revisión, no decisión de acceso, sanción o prueba de presencia; sensores y GPS pueden fallar o ser simulados. No se persisten latitud/longitud del dispositivo en tablas de asistencia, auditoría, caché PWA o IndexedDB: se guardan distancia, precisión redondeadas y clasificación. Las coordenadas configuradas de instalaciones se almacenan como referencia privada y se fijan al programar el turno. Revisar configuración de logs/red, retención y avisos de privacidad antes del piloto: las coordenadas originales viajan al servidor para comparar y pueden existir en infraestructura de observabilidad si se habilitan registros de solicitudes. No enviar datos reales en pruebas.

## Validación
Aplicar solo en sandbox Supabase la migración `202612200006_shifts_attendance.sql` luego de F02.02. Tablas privadas con RLS, RPC con grants explícitos y verificación de roles, tenant, membresía y asignación. Auditoría de programación/cancelación, cambios de reglas y marcas sin GPS exacto ni muestras.

Pruebas: `npm test` (validación de fechas, roles, ubicación, lector), `npm run test:db:local` (PGlite, suite de turnos y regresiones), CI PostgreSQL16, TypeScript, compilación web, HTTP, Chromium con ubicación simulada y PWA sin caché privada. El shim de Storage/Auth es exclusivamente de tests.

Pendiente: sandbox Supabase real con cuentas ficticias, Android/iOS instalado y GPS físico; ensayos de concurrencia de solicitudes y transición de zona en el entorno real; caída de red durante marcas (confirmar mediante consulta/reintento); política de revisión/corrección y jornadas en piloto. No se ha desplegado ni ejecutado migración en producción.

F02.04 añadirá cola operativa offline, reintentos, conflictos, tiempos de captura frente a recepción y validación de campo. **F02.03 es online-only:** cuando no hay conexión no se afirma que una marca está guardada; la pantalla offline no muestra turnos, y la cola F02.01 solo conserva diagnósticos. Informes de turnos consolidados/PDF y entrega-recepción corresponden a próximas fases.
