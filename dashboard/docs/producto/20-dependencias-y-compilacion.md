# Dependencias y compilación reproducible

> Registro de la entrega `7c59b33`. La revisión posterior de plist y sus comprobaciones está en [tablet y captura](21-tablet-y-lector-hid.md) y la evidencia vigente en [23](23-verificacion-web-y-piloto-tablet.md).

Incremento de seguridad sobre el cierre funcional: código
`7c59b33c16eaf5299d92f3fbf44b5921c8388aef`. Se conserva el contrato Supabase 96,
el esquema móvil v3 y los datos anteriores. No hay una migración de datos por actualizar librerías.

## Cambios comprobados

| Área | Cambio | Comprobación |
| --- | --- | --- |
| Mapa | MapLibre 5.24.1, con corrección del sanitizador | Dibujo, persistencia, dos recargas, selección del polígono y capas en navegador |
| Validación | Zod 4.6.7 en web/móvil; claves de records explícitas | 103 unitarias web y regresiones de sync; formularios reales en navegador |
| Web | Next 15.5.31 y PostCSS 8.5.35, incluido el procesador interno de Next | Instalación limpia, tipos/lint/build y 25 recorridos en CI |
| Pruebas web | Vitest 5 y configuración Oxc ES2022; PostgreSQL con un único worker | 101 casos RPC/RLS aprobados sin carreras de fixtures |
| App | Versiones recomendadas por Expo SDK 54; preset Babel declarado | `expo install --check`, tipos/lint y bundles Android/iOS |
| Navegación | React Navigation 7, tema con fonts e insets inferiores | Nueva prueba de las siete pestañas con área segura; 31 Jest en total |
| SQLite | Plugin `disableJsi:true` y adapter `jsi:false` | Conserva el puente asíncrono ya utilizado; prebuild sin la API obsoleta JSIModulePackage |

La compilación Kotlin anterior fallaba por un import de JSIModulePackage generado por el plugin.
No se habilita JSI ni se cambia el adaptador/datos para silenciar ese fallo: se declara la
configuración asíncrona existente, compatible con el host generado por React Native 0.81.
Autolinking permanece habilitado; el piloto usa un paquete Android diferente del de campo.

## Parches y versiones de herramientas

- WatermelonDB fija una versión anterior de Babel runtime: se usa una revisión corregida
  dentro de la misma versión mayor, sin modificar el esquema ni la identidad de registros.
- `image-size` 2 recibe buffers o usa su API asíncrona `fromFile`. Metro mantiene ambos
  caminos, incluidas imágenes dentro de ZIP; los archivos no gráficos no se envían al lector.
  Hay parches separados para Metro 0.83.6 y el Metro 0.83.3 de Expo.
- `tar` 8 recibe un iterador asíncrono. El parche de Expo CLI mantiene streaming, checksum,
  selección de archivos, filtros y renombrado de la plantilla. No acumula el archivo completo
  en memoria ni habilita preservación de rutas inseguras.
- Expo Metro usa PostCSS actualizado dentro de la misma versión mayor. Node 22 es la base de CI.

Los parches se aplican con el `postinstall` normal de `npm ci`; no se necesitan flags que
ignoren conflictos de peers. Sus versiones están fijadas por el lockfile. Al actualizar un padre,
revisar/regenerar su parche y ejecutar las comprobaciones antes de publicar.

`test:assets` valida icono, splash y archivo no gráfico en los dos motores. `test:templates`
prueba extracción real, checksum, renombrado, selección y rechazo de archivo inválido.
El workflow Android comprueba además el host generado y el applicationId del piloto antes de compilar.
Estas verificaciones complementan la compilación; no sustituyen SQLite ni el lector en un teléfono.

## Auditoría y condiciones pendientes

Con el lockfile de esta entrega, la auditoría web completa reportó 0 avisos. El árbol móvil
de producción reportó 0 altos/críticos y 21 moderados, principalmente en cadenas de herramientas
del SDK. Deben revisarse por alcance al preparar la siguiente actualización de Expo/React Native;
no se declara ausencia de vulnerabilidades por aprobar el umbral de CI.

CI ejecuta `npm audit --omit=dev --audit-level=high` y rechaza nuevos avisos altos/críticos.
No usar una actualización forzada general para ocultarlos: comprobar API, peers, bundling,
prebuild y aceptación del circuito afectado. Mantener respaldos y pruebas de actualización v3.

Referencias de las correcciones: [MapLibre](https://github.com/advisories/GHSA-jrc7-96c5-q579),
[Zod](https://github.com/advisories/GHSA-mrhx-c7xc-m3w5) y
[PostCSS](https://github.com/advisories/GHSA-r28c-9q8g-f849).
La recomendación de protección de contraseñas comprometidas de Supabase Auth continúa
dependiendo de la configuración/prestación de la plataforma; no se modificó la facturación.
