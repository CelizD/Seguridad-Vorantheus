# Producción — preparación

Estado: **no autorizada**. Este documento explica la configuración técnica; no sustituye la validación de [F06.05](../F06/05-validacion-piloto.md) ni F23.

## Preflight
El build de Vercel ejecuta `npm run deploy:check`. Sin `DEPLOY_TARGET` aplica las reglas de [staging](../STAGING/02-conexion-manual.md). Para producción, en el entorno **Production** de un proyecto dedicado:

| Variable | Valor |
| --- | --- |
| DEPLOY_TARGET | production |
| PRODUCTION_SUPABASE_PROJECT_REF | Referencia del proyecto de producción, distinto del de staging |
| PRODUCTION_APP_HOST | Host exacto, sin protocolo |
| PRODUCTION_CONFIRMED | 1, solo tras verificar los dos destinos |
| SUPABASE_URL | https://REFERENCIA.supabase.co |
| SUPABASE_PUBLISHABLE_KEY | Clave publishable (o anon) |
| PATROL_EVIDENCE_SERVER_KEY | Clave propia de producción, distinta de la de staging |
| GUARD_APP_ORIGIN | https://HOST, sin barra final |

No definir `STAGING_CONFIRMED` ni claves privilegiadas. La comprobación es local: no se conecta a los servicios ni puede saber si la clave de evidencia se reutiliza.

## Antes de publicar
- Migraciones aplicadas y [verify-schema.sql](../../supabase/checks/verify-schema.sql) en PASS.
- Plantillas **Confirm signup** y **Reset password** de [F01.02](../F01/02-identidad.md), SMTP propio y límites de Auth.
- Respaldo restaurado en un entorno aislado.
- Aviso de privacidad, términos y plazos de retención aprobados.

## Pendiente en el producto
MFA para Staff y propietarios, monitoreo de errores, CSP con nonces y borrado o retención de datos personales.
