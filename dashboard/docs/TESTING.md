# Verificación del dashboard

Requiere Node 22, npm y PostgreSQL 16. Ejecutar desde `dashboard`.

```bash
npm ci
npm run lint
npm run typecheck
npm test
npm run build
```

## PostgreSQL real

Crear una base LOCAL vacía cuyo nombre termine en `_tests`; por ejemplo,
`ganpro_dashboard_tests`. No usar una copia operativa para ejecutar fixtures.

```bash
export GANPRO_TEST_DATABASE_URL=postgres://ganpro:ganpro_local_test@127.0.0.1:55440/ganpro_dashboard_tests
npm run test:db:migrate
npm run test:db
```

El migrador rechaza bases ya inicializadas; no hace DROP ni reset. El fixture de
las pruebas SÍ vacía tablas de esa base aislada entre casos. Ambos rechazan hosts
que no sean localhost/127.0.0.1 y nombres sin sufijo `_tests`.
`tests/db/bootstrap.sql` simula roles, auth.users/auth.uid y metadatos de Storage para que
las migraciones y RLS se prueben sobre PostgreSQL real. No es una migración de producción.

Cobertura: doble venta concurrente, idempotencia, rollback por cuenta inválida,
sexo/referencias/identidades, retiro sanitario, stock/caja/deudas conciliados,
sobrepago concurrente, transferencias, centavos, reversión, asesor/anónimo,
medición/geometría/conflicto de mapa, adopción anterior, anulación, último admin,
aplicación sanitaria/calendario y sync v3 con dependencias, reenvíos y baja obsoleta.

Caso administrativo: apertura de 100 cabezas, 8 nacimientos, compra de 10, muerte
de 2 y venta de 20 = 96. Venta de $14m/cobro $6m, compra de $4m, gasto de $2m/pago
$1,5m y apertura de caja $3m = $8m por cobrar, $4,5m por pagar y $7,5m en caja.
Trasladar 15 animales cambia la ocupación, sin cambiar el total del campo.

## Navegador

El workflow `.github/workflows/dashboard.yml` es el ejemplo reproducible completo.
Además del PostgreSQL inicializado, ejecutar PostgREST v12.2.12 conectado con el
rol `authenticator`, public schema, anon role y el secreto LOCAL definido en
`tests/e2e/local-services.mjs`. Publicar REST en `127.0.0.1:55441`.

```bash
node tests/e2e/local-services.mjs
```

Ese proceso escucha `127.0.0.1:55442`: proxy REST real y **emuladores Auth y Storage de pruebas**.
Solo admite usuarios `admin/advisor/field@test.invalid`, clave `local-test-only`.
No usarlo ni publicarlo como autenticación real. Auth Supabase/GoTrue y el servicio Storage productivo, email de
confirmación y recuperación no se validan con este arnés. Las políticas de Storage sí se prueban con RLS real.

En otra terminal, con la misma configuración durante build y start:

```bash
export NEXT_PUBLIC_SUPABASE_URL=http://127.0.0.1:55442
export NEXT_PUBLIC_SUPABASE_ANON_KEY=local-anon-key
npm run build
node tests/e2e/start-dashboard.mjs
```

```bash
npx playwright install --with-deps chromium
npm run test:e2e
```

Si Chromium ya está instalado, se puede usar `GANPRO_CHROMIUM_PATH=/usr/bin/chromium`.
El navegador atraviesa Next SSR/server actions, Supabase SDK, PostgREST, RPC y RLS
reales: login del arnés, resumen, apertura de caja, mapa WebGL, dibujo/guardado y
recarga, capas, exportación CSV y ausencia de edición para asesor.
No equivale a probar la base productiva ni un teléfono real. Las teselas requieren
Internet y el dibujo puede seguir visible aunque falle un proveedor raster.

## Resultado local de esta entrega

- 64 pruebas unitarias (incluyen errores/API/fechas/CSV, consumos e historial).
- 47 pruebas PostgreSQL/RLS/sync/circuitos integrados sobre migraciones completas desde una base vacía.
- 9 recorridos Playwright aprobados con Chromium local y arnés Auth/Storage descrito arriba.
- Lint sin advertencias, TypeScript y build de Next aprobados.

Las pruebas no aplicaron migraciones ni datos a Supabase/Vercel reales.

La ampliación integra compras, consumos y entrega atómica; retiro después de traslados; genealogía y destete; rotaciones y descanso; cortes físicos y resultados; conciliación bancaria; comprobantes privados y rollback de planes. El navegador agrega compra/consumo/archivo y verifica el ancho de celular. Ver INTEGRATED_WORKFLOWS.md.

La ampliación de campo verifica alta unificada y lote ganadero, selección de genéricos,
conteos por categoría, desbaste, plazo, método acordado frente a pago real, capacidades
del dispatcher y calendario anual. Los datos meteorológicos se validan por unidades
y consistencia de fechas; la UI del mapa utiliza una respuesta climática controlada
en Playwright para no depender de una red externa en CI. La consulta real de
Open-Meteo y su API autenticada se comprueban por separado en el entorno local.
En entornos Node 24 con proxy de salida, iniciar la prueba local con
`NODE_USE_ENV_PROXY=1`, conservando proxy/CA/NO_PROXY heredados. Esa opción es del
entorno de pruebas; no es una variable requerida por el producto en Vercel.

## Incremento de integridad y plan de producto (18/11/2026)

78 unitarias, 53 PostgreSQL/RLS y 10 Playwright aprobadas; lint, tipos y build Next aprobados.
Ver [detalle y límites](producto/12-verificacion.md). No se ejecutaron cambios en Supabase/Vercel productivos ni una compilación nativa completa.

## Correcciones analíticas (24/11/2026)

89 unitarias, 59 PostgreSQL/RLS y 12 Playwright aprobadas; lint, tipos y build Next aprobados.
`npm run test:db:upgrade` verifica 60→62 en una base temporal local creada por el ensayo y eliminada al finalizar; nunca resetea la base indicada por la variable de conexión.
Ver [alcance y actualización](producto/13-correcciones-analisis.md). No se ejecutaron migraciones en Supabase productivo ni una compilación nativa completa.

## V1 y cliente móvil

`npm run test:db:upgrade` comprueba 60→62 y `npm run test:db:upgrade:v1` comprueba 62→82.
Ambos crean/eliminan únicamente una base hija local `_tests`; conservan registros de ejemplo,
rechazan una base incompleta y la repetición del paquete. El segundo verifica la procedencia pendiente
de los pesos antiguos conservando ID, valor y fecha.

Desde la raíz: `npm ci`, `npm run typecheck`, `npm run lint`, `npm test -- --runInBand`.
El trabajo Mobile exporta bundles Android/iOS con Expo; no compila APK/IPA ni comprueba un lector real.
Las pruebas de repositorio usan WatermelonDB/Loki en memoria con autoguardado desactivado;
SQLite, permisos nativos, suspensión y recuperación del lector requieren el ensayo del teléfono.

El iniciador de navegador crea una credencial service_role local de prueba para `/sync/command`.
Sólo acepta bases locales `_tests`, fuerza Supabase de prueba y escucha en loopback. No exporta la clave
ni se utiliza para arrancar un deployment. Los formularios cerrados siguen montados para conservar borradores;
los tests deben buscar controles dentro del diálogo visible, evitando coincidencias con opciones ocultas.

Las fixtures ahora reproducen los GRANT EXECUTE predeterminados de Supabase.
La migración 83 cierra los helpers a clientes y conserva los RPC autorizados.
La prueba de reloj usa directamente clock_timestamp(), sin exigir un helper interno como API pública.
Las tres regresiones de runtime cubren grants explícitos a anon, pgcrypto en extensions y el intercambio
reservado al servidor. Probarlas también en PostgreSQL 17, como el proyecto real.
