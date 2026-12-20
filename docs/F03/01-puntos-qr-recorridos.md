# F03.01 — Configuración de rondines

## Uso
1. En el panel de organización, abrir **Rondines** y seleccionar una instalación.
2. Crear puntos con código visible único por instalación, nombre, instrucciones y, opcionalmente, latitud, longitud y radio de 10–500 metros.
3. Abrir **Imprimir QR**: seleccionar los puntos activos (hasta 100), generar la hoja y usar el diálogo de impresión o Guardar como PDF. Cada A4 contiene hasta seis etiquetas; también se puede descargar cada QR en PNG. Imprimir al 100 %, sin encabezado ni pie del navegador.
4. Crear un recorrido asociado a un puesto de esa instalación. Ordenar de 1 a 50 puntos distintos y especificar la frecuencia (15–480 minutos, 60 por defecto). Guardar y activar explícitamente.
5. Consultar el historial al editar un recorrido: cada revisión conserva su nombre, frecuencia y orden de identificadores. Los nombres actuales de puntos se muestran como referencia; al ejecutar un rondín, F03.02 deberá congelar sus metadatos relevantes.
6. Verificar una etiqueta mediante foto/lector local o entrada del contenido QR. La verificación indica si el código está vigente o revocado; no registra una visita.

## Alcance y seguridad
- Owner/admin administran, rotan e imprimen. Supervisor consulta y verifica solo instalaciones asignadas, sin listado de tokens ni coordenadas exactas.
- El QR de punto contiene únicamente el protocolo SV-POINT:v1 y un UUID aleatorio. Es distinto al QR de credencial de personal; no contiene coordenadas, datos de empresa ni credenciales de acceso.
- Rotar o desactivar revoca el código anterior; reactivar genera uno nuevo. Una edición descriptiva no invalida la etiqueta. No se desactiva un punto mientras un recorrido activo lo necesite.
- Las tablas privadas tienen RLS y sin permisos directos de acceso; las operaciones RPC aplican ámbito de empresa e instalación. Las modificaciones incluyen control de revisión y bloqueo por sitio. Auditoría sin tokens ni ubicación exacta.
- Límites iniciales: 500 puntos y 500 recorridos por instalación, 50 puntos por recorrido, 100 etiquetas por lote. Frecuencia es un dato de configuración, todavía no genera automáticamente recorridos programados.
- Un QR se puede fotografiar o copiar. Su verificación no acredita presencia física; la evaluación de ubicación, turno y secuencia se implementará en F03.02.

## Validación
Aplicar migración 008 después de 007 en ambiente de pruebas con datos ficticios. Ejecutar las pruebas unitarias, SQL, compilación, smoke web y Chromium. Comprobar en un móvil real que los QR impresos se leen, probar permisos con usuarios de dos empresas y verificar tamaño, contraste y papel antes del piloto. El entorno local no equivale a un despliegue activo de Supabase.

El PDF de etiquetas se obtiene mediante el diálogo nativo del navegador; no se almacena en el servidor. Las evidencias fotográficas, PDF operativo por recorrido de hasta 5 MB y sincronización de rondines pertenecen a los próximos incrementos.
