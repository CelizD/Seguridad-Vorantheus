# F10.01 — Motor de formularios y plantillas personalizables

Previo: F09 integrada y cerrada para sandbox con CI #175–#178 aprobados.

## Alcance

- Módulo opt-in forms; propietario lo habilita en configuración empresarial. Cada plantilla pertenece a una instalación y tiene código interno irrepetible en la empresa. Dueño/admin crean y editan; supervisor asignado solo consulta versiones publicadas. No se permite acceso de guardia, monitor ni portal cliente en este incremento.
- Editor ordenable, máximo 20 campos con clave única y etiqueta, tipos texto corto/largo, número, booleano, fecha y selección. Requerido configurable; longitud de texto o rango de número configurables; opciones de selección únicas (2–20). Claves ASCII seguras, fecha real 1900–2100, números en ±1e9, textos hasta 120/1000 caracteres. No hay scripts, HTML, reglas arbitrarias, datos secretos ni condicionales.
- Un borrador por plantilla, hasta 100 versiones. Guardar modifica solo borrador o crea versión nueva; publicar congela los campos y nombre de esa versión. Contador de revisión y bloqueo de fila evitan publicar/editar desde formularios antiguos. El historial conserva versiones publicadas y la versión actual; no se conserva cada edición intermedia del borrador salvo metadatos de auditoría.
- Validación de esquema en PostgreSQL y UI; validación de respuestas por versión mediante RPC de preview sin persistencia. El editor incluye vista previa local; no envía ni conserva valores de muestra. La base valida tipos, obligatoriedad, límites, opciones, fechas y claves inesperadas; no confía en el cliente. No introducir información personal en la vista previa.
- Auditoría registra IDs, versión y revisión, sin campos ni respuestas. Dos tablas privadas con RLS y sin privilegios directos; seis RPC autenticadas con scope del módulo y sitio.

## Validación

Migración 037 después de 036. Tests JS y PostgreSQL/PGlite de tipos, esquema malformado, duplicados, vista previa, versiones, permisos, revocación y auditoría. Smoke web de ruta protegida. CI #181 y #182 aprobados; integrada por PR #44. Staging Auth real pendiente; prueba de concurrencia independiente se reserva para cierre.

Sin captura persistente de respuestas, asignaciones, evidencias, exportación ni modo offline hasta los incrementos siguientes. No autoriza piloto ni producción.
