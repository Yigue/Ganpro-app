# Adopción y despliegue

La entrega actual requiere las migraciones 01–95 y las cuatro migraciones de correcciones físicas
del 20/12/2026 (contrato 96), además de la nueva app Expo.
Consultar [cierre V1](producto/14-cierre-v1.md) para la transición de dispositivos y los pendientes de aceptación.

La aplicación sobre el proyecto Ganpro-app está registrada en [actualización real de Supabase](producto/15-actualizacion-supabase.md).
La publicación posterior está registrada en [despliegue real en Vercel](producto/16-despliegue-vercel.md).
El cierre funcional posterior y sus límites están en [cierre del backlog](producto/17-cierre-del-backlog.md).
Versión actual: [contrato 96 y adopción](producto/18-publicacion-y-adopcion.md).
App de prueba: [APK Android, identidad separada y aceptación](producto/19-piloto-android.md).
Para otra base o una instalación nueva:

1. Respaldar y ensayar una copia de la base actual, incluyendo tablas móviles.
2. Aplicar las migraciones del dashboard en orden. Las 01–05 ya existentes no se
   reejecutan en una base que las tiene registradas. La transición V1 incorporó 63–83. Los paquetes 56→60, 60→62 y 62→82 están congelados por tramo y tienen precondiciones; después de 82 aplicar 83 para los permisos de Supabase y pgcrypto; no usarlos para completar una instalación parcial sin diagnosticarla.
   Para una base 83 completa, aplicar `upgrade-83-to-95.sql` y después `upgrade-95-to-96.sql`.
   Ambos paquetes se detienen ante instalación parcial o repetición. Los nombres de las cuatro
   migraciones físicas provienen del CLI; su timestamp no es el número del contrato de capacidades.
3. Si hay caravanas/RFID duplicados, la migración 08 se detiene: resolverlos con
   el responsable del campo, conservando trazabilidad; no fusiona datos sola.
   Los FK NOT VALID preservan huérfanos anteriores para conciliación explícita;
   revisar esos registros y luego VALIDATE CONSTRAINT. No declarar datos limpios
   solo porque la migración termina.
4. Probar pull/push con una copia del celular antes de producción. Se conserva
   esquema v3 y tablas nativas, pero ahora se rechazan duplicados y conflictos
   también en altas/bajas. Conservar las claves de sync solo en servidor/celular.
5. Desplegar el dashboard con las variables Supabase existentes, usando Node 22.
   No exponer service role ni incluir archivos de pruebas en credenciales reales.
6. Conciliar movimientos anteriores desde Finanzas. Declarar lo ya pagado/cobrado
   y la fecha de adopción. Se adopta la misma fila, sin duplicar ingresos/gastos
   ni generar dinero ficticio. Registrar saldos iniciales de caja por separado.
7. Comparar stock, deudas y caja con los registros del establecimiento. Recién
   entonces tomar estos saldos como base operativa. Cerrar períodos revisados.

## Límites explícitos

- Un establecimiento compartido (id=1), roles nativos admin/campo/asesor.
- Importes del libro en ARS con centavos; no es contabilidad fiscal completa,
  facturación electrónica ni conciliación bancaria automática.
- El análisis económico conservado usa datos históricos originales. El margen
  es parcial sin inventario de apertura/cierre validado; no es rentabilidad final.
- Valuación por pesos promedio y precios configurados, estimativa. Sin un precio
  o peso de categoría, no se presenta un total completo. El histórico de cabezas
  usa altas/bajas registradas y categoría actual; no reconstruye categorías pasadas.
- Registros móviles v3 anteriores siguen fuera del libro nuevo hasta conciliación.
  La app actual envía comprobantes y tratamientos mediante comandos, consulta el retiro confirmado y permite seleccionar partidas sanitarias. La administración de cuentas y asientos permanece en el dashboard. Ver INTEGRATED_WORKFLOWS.md antes de habilitar circuitos gestionados.
- Mapas necesitan WebGL e Internet; proveedores externos pueden fallar. Capas
  calles/CARTO-OSM, satélite/Esri y relieve/OpenTopoMap conservan atribuciones.
  Geometría simple sin agujeros ni cruce de antimeridiano; área esférica aproximada.
- No incluye integración oficial SIGSA/DTE ni elimina las herramientas existentes.
- Los módulos avanzados de reproducción/nutrición/proyección se conservan; no se
  presentan como una auditoría exhaustiva del ERP ni como cierre contable.

Activos, liquidaciones, presupuestos y correcciones son gestión interna. La publicación conserva
el esquema móvil v3 y no acredita por sí sola una compilación SQLite/lector ni saldos conciliados.

No revertir migraciones eliminando tablas con movimientos reales. Una reversión
requiere respaldo, conciliación y un plan específico de preservación de datos.

Ver [Circuitos integrados](INTEGRATED_WORKFLOWS.md) para adopción de insumos, partidas, cortes y Storage privado.

## Administrador inicial y admisión

En una base ya utilizada se conservan los perfiles y la aprobación de usuarios existentes.
Revisar esa lista antes de habilitar el despliegue. Las cuentas nuevas quedan pendientes.
En una base vacía, crear y confirmar la cuenta del responsable con Auth real y, desde el SQL Editor
controlado por el propietario del proyecto, asignar explícitamente ese email:

```sql
UPDATE public.perfiles
SET rol = 'admin', aprobado = true
WHERE email = 'REEMPLAZAR_POR_EMAIL_DEL_RESPONSABLE';
```

Verificar que afectó exactamente a la persona prevista. A partir de ahí usar Configuración.
El último administrador aprobado no se puede suspender, quitar ni degradar.
No existe promoción automática del primer autorregistro.
