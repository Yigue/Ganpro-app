# Publicación y adopción del contrato 96

> Registro de la entrega anterior. La publicación vigente del contrato 97 y el piloto tablet se documentan en [23](23-verificacion-web-y-piloto-tablet.md).

Publicado el 20/12/2026 en [Ganpro](https://ganpro-app.vercel.app).
El [PR #4](https://github.com/Yigue/Ganpro-app/pull/4) conserva base `v1` y sigue abierto.
No se fusionó ni se trabajó sobre Campo-app.

## Versión comprobada

- Código web: `7c59b33c16eaf5299d92f3fbf44b5921c8388aef`.
- Deployment: `dpl_BSynYwJje9SwiV6PCvUB6ZaWaDU6`, destino production, estado READY.
- Dominio principal asignado a ese deployment; Next.js 15.5.31 y runtime Node 22; build de aproximadamente un minuto.
- Supabase: `20261220174451_ganpro_v1_upgrade_84_96`, aplicada después del ensayo.
- SHA256 del paquete atómico ensayado/aplicado:
  `9232e325c3fc848a1006ae9192caa7581f62a9fb3ef1c6c199622d15f35e65f4`.

Las variables existentes y la protección del proyecto se conservaron. No se habilitó sync
legado, no se fabricaron usuarios/ventas/pagos y no se copiaron datos de otro proyecto.
El preview del mismo código fue reconstruido con destino production; no se promovió
un build con variables de preview. Los commits posteriores de documentación/piloto Android
no cambian el código web publicado identificado arriba.

## Evidencia

| Comprobación | Resultado |
| --- | --- |
| Unitarias web | 103 aprobadas |
| PostgreSQL/RPC/RLS | 101 aprobadas; PostgreSQL 17 local aislado |
| Navegador | 25 aprobadas en conjunto; incluye 360/390 px y recargas del mapa |
| App | 31 Jest aprobadas; tipos/lint, assets/plantillas y bundles Android/iOS en CI |
| Android | APK ARM64 compilada y artifact publicado; identidad separada Ganpro Prueba |
| Compilación web | Next build y CI aprobados para el commit publicado |
| Actualizaciones | 83→95 y 95→96 conservan datos y rechazan repetición/base incompleta |
| Copia real | 52 tablas restauradas; actualización 83→96 con guarda de columnas/filas originales |
| Base productiva | 361 animales, 309 comprobantes, 0 asientos de caja; 0 tablas públicas sin RLS y 0 RPC ganpro_ ejecutables por anónimo |
| Consultas autorizadas | Contrato 96, libro, tesorería, manejo y panel de operación legibles |

CI web: [run 50662552401](https://github.com/Yigue/Ganpro-app/actions/runs/50662552401).
CI móvil: [run 50662552364](https://github.com/Yigue/Ganpro-app/actions/runs/50662552364).
Ver [dependencias y compilación](20-dependencias-y-compilacion.md) para el refuerzo de seguridad.

En el dominio principal, login respondió 200; páginas privadas, exportación financiera y
consulta de análisis devolvieron 307 a login. Una credencial de teléfono inválida respondió
401 con código seguro y referencia. El único error observado en la ventana de logs consultada
fue ese rechazo intencional, con la referencia correspondiente. No hay drains externos
configurados; esta verificación puntual no equivale a monitoreo continuo ni a una prueba de carga.
El enlace temporal creado por el conector se revocó después de la comprobación.

La copia incluye datos/esquema de aplicación y referencias necesarias de perfiles; no contiene
contraseñas/sesiones de Auth ni binarios de Storage. Su restauración local no prueba una
recuperación completa de todos los servicios de Supabase.

## Orden para aceptar la V1

1. **Conciliar el punto de partida.** El responsable confirma fecha de adopción y saldos
   de cuentas/deudas con extractos y comprobantes. En Configuración → Operación se revisan
   361 aperturas, 686 pesos, 80 aplicaciones y 309 documentos anteriores. Se asigna responsable,
   se adjunta respaldo y se conserva como pendiente lo que no pueda demostrarse.
2. **Ensayar una jornada de campo.** Primero capturas de prueba sin conexión productiva;
   después una operación real autorizada. Probar reinicio, pérdida de señal/respuesta,
   reenvío, recibo, conflicto con una venta web y recuperación de la captura original.
   Conservar intacta la instalación anterior y sus pendientes durante la transición.
3. **Cerrar un circuito real completo.** Seleccionar hacienda propia, registrar venta con
   kg físicos/facturados y deducciones, comprobar deuda, cobrar parcialmente y comparar saldo
   y extracto. Conciliar también un tratamiento, consumo y corte físico sin duplicar costos.
4. **Aceptar un cierre de negocio.** Verificar tres cortes físicos, corrección entre cortes,
   caja/deudas y costos con el administrador. Explicar diferencias y aprobar la política de
   valuación/amortización. Sólo entonces tomar el sistema como registro operativo único.

Saldos, orígenes, destinatarios y pesos antiguos no se completan automáticamente sin prueba.
Las integraciones oficiales, fuentes de mercado, bancos y satélite requieren acceso/licencia,
protocolo o calibración; no se presentan las importaciones manuales como conexiones oficiales.

## Reversión

Referencia web anterior: `dpl_3pvrjnXnUQYdEKuJV1ZaTHF3AMxM` (código `cf1447e`).
Antes de volver a ella, evaluar compatibilidad con los nuevos datos y operaciones 95–96.
También evaluar las correcciones de dependencias que se perderían en esa reversión.
Revertir el sitio no revierte la base ni la cola de un teléfono. No eliminar tablas ni
restaurar encima de movimientos posteriores sin conciliación y plan de preservación.
