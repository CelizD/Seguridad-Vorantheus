# STG.01 — Preparación de staging (sin producción)

Estado: preparación del repositorio. Aún no hay proyecto Supabase ni despliegue aprobado/confirmado.

## Entorno recomendado
- Un proyecto Supabase dedicado a staging, nombre sugerido `seguridad-vorantheus-staging`, con datos ficticios y acceso administrativo limitado.
- Un despliegue web HTTPS separado del entorno comercial. Host de ejemplo: `staging-seguridad.vorantheus.com` (propuesto, no creado). No crear dominios ni contratar recursos hasta aprobación.
- Node 22+, dependencias bloqueadas por package-lock, todas las migraciones de `supabase/migrations/` (97 archivos, hasta `202612200097`). Revisar costos, región, límites y respaldo al elegir proveedor.

## Preflight local del entorno web
Copiar .env.example a .env.local (no versionar). Completar SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY, PATROL_EVIDENCE_SERVER_KEY y GUARD_APP_ORIGIN. El último debe coincidir con el origen HTTPS exacto. Añadir temporalmente STAGING_SUPABASE_PROJECT_REF y STAGING_APP_HOST usando los identificadores verificados de forma independiente; confirmar STAGING_CONFIRMED=1 solo tras comprobar que ambos son de staging. Ejecutar:

```sh
npm ci
npm run staging:check
npm test
npm run typecheck
npm run build
```

La comprobación es local, no enumera secretos ni intenta conectar. No autentica claves, no verifica DNS, identidad real del proyecto ni que la clave HMAC esté configurada en la base. Se limita a proyectos hospedados con host supabase.co; adaptar explícitamente para instalaciones privadas. No se debe cargar service_role, DATABASE_URL ni secretos de administración en la web. Usar shell independiente para operaciones privilegiadas.

## Migración y primer acceso
1. Verificar organización, proyecto, referencia y ausencia de datos reales en el panel del proveedor. Confirmar plan/costo antes de crear. Obtener respaldo si ya existe contenido; no reaplicar sobre una base usada.
2. Aplicar únicamente los 97 archivos de supabase/migrations en orden por nombre mediante el gestor de migraciones autorizado. No ejecutar tests/sql/bootstrap.sql, scripts/test-db.sh ni el harness PGlite sobre Supabase. Verificar el historial de migraciones y conservar SHA del commit.
3. Configurar Auth por correo confirmado, URL de sitio de staging y plantilla de confirmación de [F01.02](../F01/02-identidad.md). Usar SMTP de prueba autorizado, no enviar invitaciones a clientes reales.
4. Generar clave de evidencia independiente en un gestor de secretos; configurar la base y la web según [F03.03](../F03/03-evidencias-pdf.md). La clave de servicio solo en la terminal privilegiada, nunca copiarla al repositorio o chat.
5. Tras correo confirmado de la cuenta staff ficticia aprobada, ejecutar `npm run bootstrap:staff -- --approved UUID_USUARIO` en el shell privilegiado. Crear empresas y cuentas ficticias desde Staff. Confirmar que cada guardia, supervisor, monitor y cliente tiene su ámbito.
6. Desde el navegador verificar acceso, confirmación, cierre, selección de organización, rutas privadas y permisos. Completar [F06.05](../F06/05-validacion-piloto.md) antes de admitir piloto.

## Registro de avance
| Control | Estado inicial |
|---|---|
| Commit F06 integrado | CI del PR #26 aprobado |
| Preflight | Pendiente de ejecutar con configuración real |
| Supabase / migraciones | Pendiente |
| Web HTTPS / Auth | Pendiente |
| Clave de evidencia / Staff | Pendiente |
| Pruebas reales de staging | Pendiente |
| Piloto / producción | No autorizado |

No almacenar respuestas con tokens, contraseñas, PII ni llaves. Guardar resultado de controles, referencia del proyecto, SHA y responsables de forma privada.
