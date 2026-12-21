# F17.01 — Fundamentos y catálogo autorizado de indicadores
F16 cerrada técnicamente para sandbox (PR #78; CI #321 y #322). F17 es independiente de QSS. Este incremento establece definiciones, no calcula valores.
- Migración 072: módulo `indicators` opt-in, deshabilitado por defecto para empresas existentes y nuevas. Sólo propietario habilita/deshabilita mediante configuración existente y auditoría de preferencias.
- Catálogo v1 fijo, por empresa activa e instalación válida. Propietario y administrador pueden consultar; ningún otro rol, cliente, staff o service_role obtiene acceso por la RPC. No hay API de escritura de indicadores ni consultas arbitrarias.
- Proyección cerrada: clave, versión, módulo fuente, unidad, tipo temporal y habilitación de la fuente. No se consultan filas operativas, no se exponen actores, identificadores de activos, GPS, notas, recibos ni cifras. El estado de la fuente no implica disponibilidad de cálculo.
| Clave | Fuente | Unidad | Definición propuesta v1 |
| --- | --- | --- | --- |
| patrol_completion_pct | monitoring; estadísticas F06 | % por periodo | 100 × completados / (completados + incompletos), por fecha UTC de inicio; excluir en curso. Sin denominador: sin datos, no 0%. No mide rondines nunca iniciados. |
| coverage_gap_posts | monitoring; cobertura F07 | cantidad instantánea | Número de puestos con objetivo definido y cobertura confirmada inferior al objetivo; no inferir cobertura a partir de proyecciones. |
| maintenance_open_count | equipment; F08 | cantidad instantánea | Mantenimientos abiertos hasta el instante y sin cierre; no equivale a número de equipos únicos ni a indisponibilidad. |
- F17.02: cálculo agregado servidor, fuentes vigentes, intervalos acotados y semántica sin datos/ceros explícita; sin mezclar instantáneas con periodos. F17.03: visualización y seguimiento; F17.04: reportes y privacidad, política de celdas pequeñas y exportación si autorizada. F17.05: auditoría integral y cierre sandbox.
- Página protegida y navegación por rol/opt-in. Validación exacta de proyección, SQL de aislamiento, revocación, empresa suspendida, fuentes y grants; smoke de ruta protegida. No se acreditan Auth real, cálculos, retención, operación piloto ni producción. No genera rankings de personas, alertas ni acciones.
