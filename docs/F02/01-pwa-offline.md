# F02.01 — PWA instalable y base de funcionamiento offline

## Acceso

La PWA vive en `/guard`, con enlace visible desde Mis empresas al seleccionar una empresa donde el usuario tenga rol activo de guardia o supervisor. El servidor verifica identidad, empresa y rol antes de servir la pantalla. No se crean permisos de guardia para propietarios, Staff ni monitoristas. Los iconos originales provisionales muestran una V coherente con la UI; podrán sustituirse por la marca definitiva.

La aplicación registra `/guard-sw.js` bajo el alcance de guardia y usa `/guard-assets/manifest.webmanifest` (modo standalone e iconos 192 y 512). En despliegue se requiere HTTPS. Instalar vía menú del navegador o añadir a pantalla de inicio en iOS, sujeto a navegador y dispositivo. La primera visita autenticada con conexión instala el service worker. Deshabilitar su registro en páginas administrativas es intencional.

## Política offline

- El service worker precarga únicamente el HTML/CSS públicos de la pantalla sin conexión, manifest e iconos. No guarda HTML privado, RSC, API, cookies, credenciales, respuestas de Supabase ni fotos. Una navegación a guardia intenta la red; solo si la conexión falla se muestra la pantalla pública. Los rechazos HTTP y redirecciones se respetan.
- Al perder red **con la interfaz del guardia ya abierta**, se puede registrar una comprobación técnica. Si se cierra/reabre o recarga la PWA offline, la pantalla genérica no presenta datos de empresa ni permite autenticarse offline. Al reconectar y verificar la misma cuenta/empresa se recupera la cola.
- En IndexedDB, la cola (máximo 250 pendientes por combinación usuario/empresa) conserva identificador aleatorio, dos UUID de ámbito, tipo de comprobación y hora declarada por el cliente. No contiene fotos, ubicación, documentos, nombre, correo ni tokens. El navegador puede eliminar almacenamiento por cuota, limpieza o políticas de privacidad; no se debe usar aún para evidencias críticas.
- La señal entre pestañas bloquea la interfaz ante cambios de empresa o salida; también existe bloqueo local explícito. Es una ayuda de interfaz, no un control de sesión ni cifrado. Solo se recuperan registros de la combinación verificada de cuenta y empresa; los identificadores y cola local no son inaccesibles a usuarios con control del dispositivo. Usar dispositivos de piloto autorizados.

## Sincronización técnica

La comprobación es una prueba del transporte, **no equivale a asistencia, rondín, geolocalización ni evidencia de servicio**. Al guardar primero se confirma la transacción local y se muestra pendiente. Se intenta enviar con conexión, al reconectar, al entrar con pendientes y al pulsar Sincronizar. Sin tareas en segundo plano ni promesa de que una PWA cerrada se sincronice.

`POST /api/guard/sync` solo acepta JSON pequeño del origen permitido con cookie de sesión. Configurar opcionalmente `GUARD_APP_ORIGIN` con el origen HTTPS público exacto si un proxy reescribe Host (sin barra final). Verifica identidad y selección de empresa. La RPC comprueba de nuevo rol, estado de miembro y empresa mediante RLS/helpers. La fecha del cliente es no confiable y se acepta hasta 30 días atrás y 5 minutos adelante como diagnóstico.

El registro de servidor usa clave (organización, usuario, ID de cliente). Reintentar la misma solicitud devuelve el mismo recibo; usar el mismo ID con una fecha diferente se rechaza. Solo se quita de IndexedDB si la respuesta exitosa coincide con ID, usuario y empresa y tiene hora de recibo válida. Ante pérdida de red, sesión, conflicto de ID, respuesta inválida o rechazo conserva todos los pendientes no confirmados. Si la cola se llena, no elimina nada automáticamente.

La tabla privada no es un registro de asistencia y no se expone en el panel. Se conservan recibos de diagnóstico hasta definir retención de piloto. F02.04 ampliará la cola con tipos operativos, conflictos/reconciliación, pruebas con pérdida de conexión y tratamiento explícito de evidencias, retención, borrado, acceso local y recuperación en dispositivos compartidos.

## Pruebas

- `npm test`: persistencia IndexedDB simulada, ámbitos, capacidad, fallos de red, recibo correcto, reintentos y política del service worker.
- `npm run test:db:local` y `npm run test:db`: integración SQL incluyendo idempotencia, aislamiento, roles y suspensión de empresa/miembro.
- `npm run typecheck && npm run build && npm run test:web`: rutas protegidas, manifest, iconos, API/origen y cabeceras.
- `npx playwright install chromium && npm run test:pwa`: prueba del worker en Chromium real, precarga de recursos públicos, navegación offline, ninguna interfaz privada almacenada, persistencia con IndexedDB real tras recargar, simulación de recibo por ámbito y retorno a red. Se registra el worker explícitamente en la prueba porque no hay Supabase configurado; CI instala Chromium.
- Pendiente validar autenticación y recibos extremo a extremo contra Supabase de pruebas, instalación en teléfonos Android/iPhone y reanudación en campo. No se ha desplegado ni conectado una base de datos real.
