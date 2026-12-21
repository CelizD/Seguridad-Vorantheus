# F13.02 — Recepción, reconocimiento y gestión de alertas simuladas

F13.01 integrada; CI #242/#243 y [CI #244 main](https://github.com/CelizD/Seguridad-Vorantheus/actions/runs/50828306744) aprobados. Este bloque NO es un sistema de emergencia. No hay envío, despacho, notificaciones, recepción en tiempo real ni garantía de atención.

## Flujo
- Cada simulacro almacenado en F13.01 aparece **pendiente**; una lectura o un recibo de DB no equivale a reconocimiento humano.
- Propietario, administrador, supervisor o monitorista asignado a instalación pueden revisar y reconocer explícitamente un ejercicio; después cerrarlo con resultado `completed` o `needs_review`. El originador no puede reconocer ni cerrar su propio simulacro. `needs_review` es un resultado de cierre, no un escalamiento ni una solicitud de ayuda. No se puede saltar ni revertir un estado.
- Migración 053: registro original inmutable y dos eventos independientes, únicos por ejercicio y etapa, FK del cierre al reconocimiento del mismo ejercicio y empresa. Fechas del servidor, actor derivado de sesión; idempotencia por actor y UUID, conflicto si cambia el payload. Se bloquean membresía, empresa, módulo, asignación y registro; si el estado cambió se rechaza. Evento y auditoría atómicos.
- Tabla privada con RLS, sin grants directos de tabla o columna; dos RPC autenticadas y helper privado sin ejecución API. No hay coordenadas, texto libre, nombres ni datos de contacto en la bandeja. Desactivar módulo bloquea gestión y lectura, conserva historial.

## Interfaz
`/account/panic-drills` bandeja de simulacros limitada por instalación, filtro por estado, 50 por página, actualización manual. Presenta fecha de registro, reconocimiento y cierre sólo si provienen del ledger. Se solicita confirmación explícita; el resultado de cierre es obligatorio. Ante error, volver a consultar antes de reintentar. No hay temporizador, SLA, notificaciones, sonido de alarma ni conexión a servicios de emergencia. La PWA de guardia mantiene su recibo de almacenamiento sin afirmar que alguien recibió la alerta.

## Evidencias
Pruebas unitarias de roles/estados, SQL de lectura y transición, aislamiento tenant y sitio, revocación de asignación, auto-reconocimiento, parámetros no simulados, duplicados, reintento, rollback y auditoría; FK e inmutabilidad. Dos carreras reales PostgreSQL con bloqueo observable: reconocimiento concurrente y cierre concurrente. Pruebas web/PWA de regresión.

Pendientes de piloto: Auth real, dispositivos, accesibilidad, redes y fallos, capacidad, privacidad, acuerdos de responsabilidad y protocolos humanos. Siguiente F13.03: escalamiento y seguimiento exclusivamente de simulacros.
