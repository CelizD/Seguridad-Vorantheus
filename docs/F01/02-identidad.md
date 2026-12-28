# F01.02 — Identidad, registro autorizado e invitaciones

## Flujo de acceso

1. Una persona registra su cuenta en la página de acceso y confirma su correo. La cuenta sola no crea una empresa ni concede permisos.
2. Vorantheus verifica y aprueba administrativamente la contratación. Un operador autorizado crea la empresa a través del CLI usando un UUID de aprobación (idempotente) y el UUID del propietario con correo confirmado.
3. El propietario inicia sesión, selecciona su empresa y genera códigos individuales para colaboradores; el rol propietario no es invitable.
4. Comparte el código de forma privada al correo correspondiente. El colaborador se registra, verifica correo, inicia sesión y canjea el código.
5. Se crea una membresía activa del rol autorizado. El mismo usuario puede pertenecer a distintas empresas y elegir su contexto de trabajo.

Las invitaciones son válidas por 72 horas. El código aleatorio se devuelve una sola vez y solo su hash SHA-256 permanece en la base. Reemplazar una invitación revoca la anterior; se puede revocar manualmente. Un código incorrecto, vencido, revocado, utilizado o destinado a otro correo verificado no otorga acceso. No reactiva membresías suspendidas ni modifica roles existentes.

## Configuración de un proyecto de prueba (pendiente de realizar)

- Crear un proyecto Supabase de desarrollo separado de producción y aplicar en orden las migraciones de `supabase/migrations`.
- En Authentication, habilitar correo/contraseña, confirmación de correo y una política de contraseña de al menos 12 caracteres. Configurar SMTP para entregas reales y límites de Auth. No habilitar usuarios anónimos.
- Configurar **Site URL** con el origen de la aplicación; por ejemplo, `http://localhost:3000` en desarrollo y el dominio HTTPS autorizado en producción. Configurar plantilla **Confirm signup** con un enlace a `{{ .SiteURL }}/auth/confirm?token_hash={{ .TokenHash }}&type=email`. El GET muestra confirmación y el POST consume el token; no se admite redirección proporcionada por el usuario.
- Configurar también la plantilla **Reset password** con un enlace a `{{ .SiteURL }}/auth/reset?token_hash={{ .TokenHash }}&type=recovery`. Sin ella la recuperación de contraseña no funciona. Al cambiarla se cierran todas las sesiones de la cuenta.
- Copiar `.env.example` a `.env.local` y completar solo URL y clave publishable (o anon). **No usar service_role en la web**. Arrancar con `npm ci && npm run dev`.
- Para provisionar una empresa, usar un entorno de servidor autorizado con `SUPABASE_SERVICE_ROLE_KEY`, la URL del proyecto y referencias aprobadas. Ejecutar:

```sh
npm run provision -- --approved UUID_APROBACION UUID_PROPIETARIO "Nombre de empresa"
```

La aprobación y el UUID del usuario deben haber sido verificados por Vorantheus. Repetir el mismo ID de aprobación con los mismos datos devuelve la misma empresa. Nunca utilizar claves reales en el repositorio; retirar el secreto del entorno de la web. El CLI transitorio se sustituirá por el panel Staff auditado.

## Controles

- Next.js + TypeScript; Supabase Auth SSR. Cookies de sesión HttpOnly, SameSite=Lax y Secure bajo producción HTTPS. Sin cliente Auth en el navegador ni claves privilegiadas en la web.
- Proxy renueva cookies por solicitud; cada acción y página protegida vuelve a verificar al usuario con Auth. No se autoriza a partir de datos de sesión no verificados. Respuestas de identidad privadas, no almacenables. Server Actions y control de origen de Next.
- La cookie de empresa seleccionada es una **preferencia**, nunca una autorización: cada acceso recalcula membresías activas y consulta con RLS. Las operaciones de invitación también validan la empresa esperada en el formulario, evitando cambios accidentales entre pestañas.
- La base valida el correo confirmado y los roles, aun cuando se invoquen las RPC directamente. No hay acceso directo a la tabla de invitaciones ni inserción pública de membresías.
- Cierre de sesión local, revocación de refresh token cuando el servicio responde y eliminación de cookies del navegador. Un JWT ya emitido podría seguir siendo válido hasta que expire; configurar una duración adecuada de tokens. MFA y controles avanzados de sesión se validarán antes de producción.

## Comprobaciones

`npm test` (dominio); `npm run test:db:local` (motor PostgreSQL embebido, identidades ficticias); `npm run test:db` (PostgreSQL 16 desechable); `npm run typecheck`; `npm run build`; `npm run test:web` (smoke sin credenciales).

Pruebas de integración: aprobación exclusiva del servidor e idempotencia, correo confirmado, invitaciones de guardia y admin, aislamiento y revocación, expiración, uso único, bloqueo de roles propietarios y accesos a hashes, ningún acceso de usuarios anónimos ni sin verificación. El arnés SQL emula auth.uid(), no es una prueba de Supabase Auth real.

Antes de integrar a un entorno piloto: comprobar los correos de confirmación, inicio y cierre de sesión, renovación de tokens con el proyecto de prueba, dos usuarios en dos empresas, canje de códigos y cambio de empresa en varias pestañas. No hay envío automático de invitaciones en esta entrega: se comparten códigos de manera manual.

> En F01.03 el onboarding de empresas puede realizarse desde Staff sin clave de servicio en la aplicación web. Véase [Staff y auditoría](03-staff-auditoria.md).
