# Despliegue real en Vercel

> Registro histórico del 18/12. La versión posterior está en [publicación del contrato 96](18-publicacion-y-adopcion.md).

Publicado el 18/12/2026 en [Ganpro](https://ganpro-app.vercel.app), después de la
[actualización de Supabase](15-actualizacion-supabase.md). La aceptación operativa
de V1 permanece abierta: publicar no sustituye la conciliación ni la jornada en campo.

## Versión publicada

- Proyecto existente `ganpro-app`, conectado a `Yigue/Ganpro-app`.
- Código: `1869efc75b77363d4ad237b7d50b4bbe6d1c7cff`, rama `fix/caravanas-historicas`.
- Deployment de producción: `dpl_2nc6AW7wdiSxeqRdZ8v6ZrkUPi8M`, estado `READY`.
- Node.js 22.x, igual que CI. Se corrigió la configuración anterior 26.x.
- El dominio principal resuelve al deployment de producción identificado, no sólo a un preview.

Se reconstruyó primero un preview con Node 22 y se comprobó su login y autorización.
Después se construyó el mismo código con destino production. Se conservan las variables
existentes de Supabase y sync, sin publicar valores ni rotar credenciales. La URL pública
de Supabase corresponde a la base actualizada; el ping llega al control real de dispositivos.
No se habilitó el acceso legado ni se desactivaron las protecciones del proyecto.

El PR #4 sigue abierto y su base `v1` no se fusionó. Producción usa el commit exacto
indicado; los commits posteriores de documentación no modifican ese código publicado.
La URL de la rama `v1` puede representar otra versión: usar el dominio principal.

## Comprobaciones desde el dominio principal

| Solicitud sin sesión | Resultado |
| --- | --- |
| `/login` | 200, formulario de ingreso presente |
| `/`, `/stock`, `/finanzas`, `/gestion`, `/config` | 307 hacia login |
| `/mapa`, `/sanidad`, `/analisis` | 307 hacia login |
| Exportación financiera y consulta de análisis | 307 hacia login, sin datos de negocio |
| Ping con credencial de dispositivo inválida | 401, código seguro `UNAUTHORIZED` y referencia |

El log de error observado durante estas verificaciones corresponde al ping inválido
intencional, con la misma referencia de respuesta; no expone SQL ni credenciales.
No se observaron otros errores en la ventana consultada de 15 minutos. Esto no equivale
a una prueba de carga ni a garantizar ausencia de errores con uso real.
No se crearon operaciones, cuentas o dispositivos ficticios en producción.

El código publicado pasó CI web/móvil: 98 unitarias web, 75 PostgreSQL/RLS,
18 de navegador y 30 Jest móvil (221 casos), además de compilaciones y ensayos
de actualización. Las pruebas de navegador usan datos aislados, no la base real.

## Reversión y pendientes

El deployment anterior de referencia es `dpl_4xLPYQaJcVNjkCjoqs8x976TA2U5`
(commit `4578c64df0a5392c804ef1d6517eb37fb8ef7dda`). Antes de revertir,
comprobar su compatibilidad con el esquema actual y los movimientos posteriores.
Una reversión del sitio no revierte datos, migraciones ni capturas del celular.
No eliminar tablas ni restaurar un respaldo sobre operaciones nuevas sin conciliación.

Quedan pendientes el recorrido autenticado con el usuario real, emails y adjuntos reales,
la conciliación de pesos/orígenes/destinatarios históricos y los saldos iniciales.
Las lecturas administrativas SQL sobre la base real respondieron, pero no sustituyen
el recorrido completo con sesión en navegador.
La nueva APK/IPA requiere acceso a Expo/EAS; los bundles aprobados no son instaladores.
También falta la prueba en SQLite, teléfono y lector con reinicio/pérdida de conexión.
Conservar las capturas pendientes de la app anterior durante la transición.
