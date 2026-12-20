# Seguridad Vorantheus

SaaS multiempresa para empresas de seguridad privada. El producto contemplará panel administrativo, PWA del guardia y supervisor, portal del cliente y Vorantheus Staff.

## Estado del proyecto

- F01.01: esquema inicial multiempresa, permisos, asignaciones por instalación y configuración de módulos opcionales.
- Siguiente: autenticación, onboarding controlado y panel administrativo.
- El MVP cubre 16 de los 32 módulos del documento maestro. El resto se incorpora por fases.

## Tecnología propuesta

Next.js + TypeScript para las interfaces, Supabase Auth y PostgreSQL para identidad y datos, Supabase Storage para los PDF. No hay frontend desplegado todavía.

## Pruebas de la base

Las migraciones se escriben para Supabase. El arnés de integración usa PostgreSQL 16 con una emulación mínima de la identidad de Supabase, exclusivamente para pruebas.

En una **base de datos vacía y desechable**, con `psql` y `DATABASE_URL` configurados:

```sh
ALLOW_DISPOSABLE_DB_TEST=1 npm run test:db
```

Para verificar el catálogo de roles y módulos:

```sh
npm test
```

No requiere instalar dependencias de npm en este incremento. Nunca ejecutar el arnés de prueba en producción.

## Seguridad

No subir claves, fotos de operación, información real de guardias o visitantes, archivos .env ni tokens. La clave service_role debe vivir exclusivamente en el servidor. Los scripts de prueba contienen identidades ficticias.

Más información: [plan de desarrollo](docs/ROADMAP.md), [modelo de permisos](docs/F01/01-multiempresa.md).
