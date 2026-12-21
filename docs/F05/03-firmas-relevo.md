# F05.03 — Firmas operativas de entrega y recepción

- Cada participante traza su propia firma en pantalla, revisa y acepta expresamente el texto versionado `handover-v1`. Solo coordenadas normalizadas, sin presión, tiempos ni identificación biométrica.
- Solo el operador del lado correspondiente y con turno confirmado/asignación vigente puede registrar una firma nueva. Es obligatoria su fotografía confirmada; para el receptor, también la recepción preliminar. No se altera la asistencia ni se impide marcar salida.
- La firma es inmutable; reintentos idénticos devuelven el recibo original. Se guarda la versión de consentimiento, los hashes SHA-256 del trazado y de la instantánea del registro (empresa, puesto, participantes por ID, turnos, conteos preliminares, tiempos aplicables y hash de fotografía propia). Los conteos no constituyen el PDF final.
- RLS y revocación de acceso directo, HMAC de servidor con dominio separado `handover-signature`. El supervisor puede consultar estados por instalación pero nunca firmar por otro. Listas sin trazos ni fotografías. No se exponen archivos de firma hasta diseñar el documento maestro protegido.
- Captura en línea sin cola persistente, borrador solo en memoria. Si se pierde la respuesta se puede reintentar con el mismo trazo y UUID mientras siga abierta la pantalla.
- No es una firma criptográfica personal, firma electrónica avanzada ni prueba biométrica; no afirma validez jurídica. Antes del piloto: revisión de consentimiento, política de retención y alternativa autorizada para personas que no puedan trazar una firma; pruebas reales de dispositivos. PDF maestro y limpieza/retención quedan en el siguiente bloque.
- Migración 018 después de 017. Pruebas en sandbox con datos ficticios.
