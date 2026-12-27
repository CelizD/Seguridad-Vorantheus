# STG.02 — Kit de conexión manual (Supabase + Vercel)

## 1. Crear proyecto de staging
En Supabase, crea un proyecto dedicado en tu organización, por ejemplo `seguridad-vorantheus-staging`. Elige región/costo según el plan disponible. Comprueba el identificador de proyecto y que no contiene información real. Guarda la contraseña de PostgreSQL en un gestor de secretos. No reutilices el proyecto de QSS, BARBERTHEUS u otro sistema.

### Migraciones
Desde un clon de este repositorio, con el CLI oficial de Supabase instalado y autenticado:

```sh
# Solo si aún no existe supabase/config.toml:
supabase init
supabase link --project-ref TU_REFERENCIA_DE_STAGING
supabase migration list
supabase db push --dry-run
```

Comprueba que el destino corresponde al proyecto nuevo y que las migraciones son precisamente las 97 de `supabase/migrations/`. Si hay una historia inesperada o una base no vacía, detente: no uses reset, repair ni include-all para forzar cambios. Cuando el destino y la lista hayan sido verificados:

```sh
supabase db push
supabase migration list
```

Alternativa manual: aplica cada archivo SQL en orden solo en la base nueva de staging; si usas SQL Editor ten en cuenta que no registra automáticamente la historia del CLI. No mezcles métodos sin reconciliar la historia. No ejecutes `tests/sql/bootstrap.sql` o el arnés de CI contra Supabase.

Ejecuta el contenido de [verify-schema.sql](../../supabase/checks/verify-schema.sql) en SQL Editor de staging. Es una comprobación de solo lectura para 97 tablas esperadas, RLS, privilegios directos y 195 reglas de permisos sobre RPC. Si falla, no despliegues. Esta comprobación no sustituye el historial de migraciones, los tests multiempresa, los asesores del proveedor ni la validación Auth real.

## 2. Configurar Auth
Activa confirmación de correo, deshabilita acceso anónimo, usa contraseña de al menos 12 caracteres y configura el origen HTTPS exacto del despliegue staging. Para confirmar altas, usa la plantilla documentada en [F01.02](../F01/02-identidad.md). Usa SMTP de pruebas autorizado. No expongas `sv_private` en los esquemas de la Data API.

## 3. Configurar clave de evidencias
Genera una clave única de 32 bytes hexadecimales (64 caracteres minúsculos) en terminal confiable. No la guardes en Git ni chat. En una terminal privada con SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY y PATROL_EVIDENCE_SERVER_KEY de staging, ejecuta:

```sh
npm ci
npm run configure:evidence -- --approved
```

Conserva la clave de evidencia para el servidor web. No uses service_role en Vercel.

## 4. Importar en Vercel
Importa `CelizD/Seguridad-Vorantheus` como un proyecto exclusivo de staging. Framework Next.js, directorio raíz del repositorio, Node.js 22.x, instalación npm ci. `vercel.json` define un build con preflight obligatorio; la CI normal no exige secretos.
En el proyecto staging agrega estas variables de servidor:

| Variable | Valor |
| --- | --- |
| SUPABASE_URL | https://TU_REFERENCIA_DE_STAGING.supabase.co |
| SUPABASE_PUBLISHABLE_KEY | Clave publishable (o anon) del proyecto |
| PATROL_EVIDENCE_SERVER_KEY | Misma clave privada configurada en la base |
| GUARD_APP_ORIGIN | Origen HTTPS exacto, sin barra final |
| STAGING_SUPABASE_PROJECT_REF | Referencia de staging confirmada |
| STAGING_APP_HOST | Host exacto de staging, sin protocolo |
| STAGING_CONFIRMED | 1, solo tras verificar los dos destinos |

El proyecto staging puede usar inicialmente su URL estable de Vercel o el subdominio propuesto `staging-seguridad.vorantheus.com` si lo configuras. El dominio no se crea automáticamente. El build se bloqueará si faltan variables o si detecta claves privilegiadas. No utilizar la configuración de staging para un proyecto de producción. Las URLs de preview aleatorias no equivalen al origen de operaciones configurado; usar el host estable y limitar accesos.

## 5. Primer administrador y validación
Registra y confirma una cuenta ficticia de Staff en staging. Desde la terminal privilegiada (nunca desde Vercel), con las credenciales de staging:
```sh
npm run bootstrap:staff -- --approved UUID_USUARIO_CONFIRMADO
```
Crear empresas A/B, usuarios y datos sintéticos desde Staff, y ejecutar la [matriz F06.05](../F06/05-validacion-piloto.md). No activar acceso de clientes reales, pánico ni cargas de PII. Verificar latencia, restauración y funcionamiento en móviles antes del piloto.

## Documentación del proveedor
- [Supabase CLI](https://supabase.com/docs/reference/cli/introduction)
- [Vercel: configuración vercel.json](https://vercel.com/docs/project-configuration/vercel-json)

## Qué queda pendiente
Ningún servicio ha sido conectado por el código del repositorio. Los destinos, las credenciales, la ejecución real de las migraciones, el enlace a Vercel, las pruebas de Auth, las pruebas de dispositivos y el go/no-go requieren ejecución y comprobación posterior por el responsable.
