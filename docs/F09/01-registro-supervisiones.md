# F09.01 — Registro de supervisiones

Módulo optativo por empresa, deshabilitado inicialmente. El propietario lo activa en configuración empresarial. La pantalla /account/supervisions permite registrar una revisión de instalación en línea y consultar el historial paginado.

- Cinco puntos fijos: presencia del personal, uniforme, bitácora, equipo y condiciones de la instalación. Cada punto admite conforme, observación o no revisado; al menos uno debe revisarse.
- Solo propietario, administrador y supervisor con asignación vigente. La identidad, rol y hora oficial los establece PostgreSQL.
- El registro no se modifica ni elimina mediante API. Repetir el mismo UUID, actor, instalación y respuestas devuelve el mismo ID; reutilizarlo con otros datos se rechaza. No hay cola offline; una nueva visita usa un ID nuevo.
- La observación visual no es prueba de asistencia, custodia ni incidente. No genera movimientos en esos módulos. Sin GPS, nombres de terceros, fotos, comentarios libres ni comunicación automática.
- Historial con cursor por fecha e ID, máximo 100 por consulta, exclusivamente por instalación. Se muestra hora UTC.
- Auditoría solo de ID de instalación y registro, sin respuestas en details.

## Validación

Migración 033 después de 032. Tests SQL en PostgreSQL y PGlite: opt-in, ciclo, idempotencia, entradas inválidas, matriz de roles, aislamiento entre empresas, revocación de instalación y módulo, suspensión, privacidad e integridad. Smoke web para ruta protegida. CI y pruebas autenticadas de staging pendientes.

## Fuera de alcance

Planificación de visitas, hallazgos con seguimiento, evidencias, modo offline y formularios configurables. No se autoriza piloto ni producción.
