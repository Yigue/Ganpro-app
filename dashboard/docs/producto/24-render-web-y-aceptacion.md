# Render web y aceptación de la V1

La prueba prolongada reprodujo un error de hidratación intermitente que los
recorridos cortos no detectaban. El diagnóstico mostró a React reclamando el
contenedor de la página cuando el cursor ya estaba dentro de ese mismo elemento.
Los polígonos seguían guardados: el fallo estaba en la reconciliación de la interfaz.

## Cambio comprobado

El dashboard pasa a Next 16.5.3 y React/React DOM 19.2.9. La actualización incluye
el renderer de App Router del framework. Se conserva el contenedor original del
dashboard y la carga propia de la ruta Mapa; no se reemplaza el contenido de todos
los formularios por un límite de carga genérico.

- `proxy.ts` sustituye la entrada `middleware.ts` según la convención de Next 16.
  Mantiene el control de sesión y el mismo matcher; sync conserva su autenticación
  por dispositivo. No habilita acceso legado ni cambia roles, permisos o credenciales.
- Desarrollo y build usan Webpack explícitamente para conservar la configuración
  existente y su caché comprimida. No se cambia de motor de build como efecto lateral.
- TypeScript usa el runtime JSX automático y los tipos de desarrollo exigidos por
  Next. Se conserva el conjunto de reglas de ESLint anterior; CI ejecuta lint
  explícitamente porque el build de Next 16 no lo ejecuta por sí solo.
- No se usa `suppressHydrationWarning` ni se omiten errores para aprobar. El caso
  del mapa rechaza errores del navegador y avisos de hidratación de la consola.
- Contrato Supabase 97, geometrías, identidades y operaciones de negocio conservados.
  Esta actualización no requiere otra migración ni otro APK Android.

Referencia de compatibilidad: [guía oficial de Next 16](https://nextjs.org/docs/app/guides/upgrading/version-16).

## Evidencia

Código: `c41f4458f68d1ef18ca744f23bc1ba42e939b5a2`.

- Tipos, lint, build Node 22 y **105 unitarias web** aprobados.
- **26 recorridos de navegador** aprobados localmente sobre el build de producción,
  con PostgreSQL real, PostgREST y Auth/Storage de prueba. Verifican también que los
  formularios terminan de guardar y muestran el resultado, además de validar el dato.
- El caso integrado del mapa dibuja, guarda, recarga **12 veces**, abre la ficha y
  cambia capas, conservando el control de errores y avisos de hidratación.
- Una ejecución adicional de **100 recargas consecutivas** de ese mismo build,
  con selección del potrero y consulta climática controlada, termina con **0 errores
  del navegador y 0 avisos de hidratación**. No modifica React ni el código servido
  al navegador para obtener ese resultado.
- [CI Dashboard aprobado](https://github.com/Yigue/Ganpro-app/actions/runs/51222782990):
  **104 PostgreSQL/RPC/RLS**, ensayos protegidos de actualización hasta 97, unitarias,
  tipos/lint/build, navegador y auditoría de producción sin vulnerabilidades.
- [CI móvil aprobado](https://github.com/Yigue/Ganpro-app/actions/runs/51222782972).
  El APK nativo verificado conserva su código `09083cb` y sus nueve escenarios
  aprobados; ver [piloto vigente](23-verificacion-web-y-piloto-tablet.md).

Producción: https://ganpro-app.vercel.app, deployment
`dpl_8amrww7miDkRdbXbte77YQ8HP99k`, READY y dominio principal asignado al código
verificado. Se comprobó login 200, redirección de rutas privadas a login y ping
inválido de dispositivo 401 con referencia segura, sin operaciones ficticias.

La ejecución prolongada es evidencia de regresión; no equivale a garantizar
que nunca pueda existir un error ni sustituye la aceptación del responsable.

## Aceptación que permanece abierta

1. Lenovo Tab P12 y lector HID reales: emparejamiento, Enter, foco, reinicio,
   recuperación, señal y una sincronización autorizada con recibo único.
2. Datos históricos y corte inicial: respaldos para existencias, pesos,
   destinatarios sanitarios, documentos, caja y deudas; sin completar hechos por inferencia.
3. Jornada y cierre real: venta, cobro parcial, tratamiento, consumo y conciliación
   del resultado con Administración, usando el operador y los respaldos reales.

Los conectores oficiales, bancos y satélite permanecen sujetos a proveedor,
acceso y validación. La firma definitiva/iOS permanece separada del piloto Android.
