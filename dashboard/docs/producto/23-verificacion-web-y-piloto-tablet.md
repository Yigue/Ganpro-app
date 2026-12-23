# Verificación de publicación y piloto tablet — 23/12/2026

La primera versión necesita aceptación de campo y de saldos respaldados antes de
usarse como registro único. Esta página reúne la evidencia reciente; los registros
16–20 conservan la historia de las entregas anteriores.

## Dashboard publicado

- Dominio: https://ganpro-app.vercel.app.
- Código publicado: `c41f4458f68d1ef18ca744f23bc1ba42e939b5a2`.
- Producción `dpl_8amrww7miDkRdbXbte77YQ8HP99k`, estado READY y dominio principal asignado.
- [CI Dashboard aprobado](https://github.com/Yigue/Ganpro-app/actions/runs/51222782990):
  105 unitarias web, 104 PostgreSQL/RPC/RLS, 26 recorridos de navegador, tipos,
  lint, build, auditoría y ensayos protegidos de actualización hasta contrato 97.
- El mismo conjunto de 26 recorridos pasó localmente con Node 22 y Chromium,
  Next 16.5.3 y React 19.2.9.
  El mapa conserva dibujo, doce recargas, selección, capas y exportación sin
  errores ni avisos de hidratación; la prueba adicional de cien recargas está en
  [24](24-render-web-y-aceptacion.md). Se prueba también conflicto de fórmula y kg fraccionados.
- Desde producción: login 200; las rutas privadas, incluida exportación y
  consulta de análisis, redirigen a login; ping de dispositivo inválido 401 con
  mensaje operativo y referencia. No se usan sesiones de otras personas ni se
  crean datos de negocio para verificarlo.
- Se conservaron las variables y protecciones existentes. No se crearon enlaces
  de acceso temporal ni se habilitó sincronización legada para esta publicación.
- Supabase: contrato 97 ya aplicado con preservación de las 52 tablas anteriores;
  ver [nutrición y compatibilidad](22-nutricion-conectada-y-compatibilidad.md).

El PR #4 sigue abierto contra `v1`. Publicar el commit probado no fusiona la rama.
La referencia anterior para evaluar una reversión web es
`dpl_6n3wAMnJvg7hMthKrdL6h5gUTJy7` (`a67ae01`). Una reversión web no revierte la base;
revisar compatibilidad antes de hacerlo y conservar las capturas de los teléfonos.

## Piloto Android

- Código del APK: `e3c748700c63e4b58cc6a017e3ecbde37a62c07b`. Arnés: `cfc29b8cbe27b3fa41d4188f603ba437bed5a35b`.
- [Compilación Gradle aprobada](https://github.com/Yigue/Ganpro-app/actions/runs/51232391848/job/158248704979),
  ARM64 + x86_64, bundle embebido, paquete `com.ganpro.app.preview`.
  Artifact `17620933062`, disponible hasta el 06/01/2027.
- APK: **51.437.422 bytes**, SHA256
  `353074ca805512d07ac64c93aa82c8ce16be8b75eb8e84825e126bdad201fc23`.
- [13 escenarios nativos aprobados](https://github.com/Yigue/Ganpro-app/actions/runs/51464016295):
  arranque offline, foco tras Inicio, HID en ráfaga con ceros iniciales/duplicados,
  cola recuperada, alta masiva sin lote, inventario y pesada de 250,5 kg tras reinicio;
  tacto vacío conservando categoría/stock/peso, formulario sanitario, precio manual
  persistido y comprobante con importe/tercero completos y bloqueo sin autorización.
  Ambas variantes v3→v4 conservan animales, eventos, IDs y archivo íntegro de raciones.
- Evidencia Android `17718777605`. Los campos manuales se escriben
  con ritmo de teclado humano y se comparan completos, incluidos espacios; RFID
  mantiene el envío en ráfaga + Enter. El arnés registra y cierra únicamente el ANR
  de Pixel Launcher del emulador; un bloqueo de Ganpro sigue haciendo fallar la prueba.
- [CI móvil aprobado](https://github.com/Yigue/Ganpro-app/actions/runs/51464022293):
  **94 Jest**, 25 suites, tipos, lint, SDK, assets/plantillas y bundles Android/iOS.
  Auditoría de producción sin altas/críticas; ocho moderadas transitivas documentadas.
- [Regresión web actual del PR](https://github.com/Yigue/Ganpro-app/actions/runs/51464022279):
  105 unitarias, **107 PostgreSQL/RPC/RLS** y 26 recorridos de navegador. El código
  publicado en Vercel continúa siendo el indicado arriba; esta revisión no cambia SQL.

Los cambios de captura, transacciones y errores están en [27](27-capturas-moviles-y-aceptacion.md).
Las reglas para colaboradores están en `docs/NATIVE_COMMANDS_AND_ERRORS.md` de la raíz.
La verificación en emulador no certifica teclado/lector físicos ni sincronización productiva.

## Aceptación que requiere el equipo real

Equipo indicado: probablemente Lenovo Tab P12, lector de caravanas que actúa
como teclado. Configurar sufijo Enter. El emulador verifica la aplicación con
SQLite real y entrada de texto + Enter, pero no acredita el enlace Bluetooth/USB.

1. Instalar **Ganpro Prueba** junto a la aplicación existente, sin desinstalarla
   ni borrar sus datos. El piloto usa `com.ganpro.app.preview`; no importa
   automáticamente la cola del paquete original.
2. Antes de conectar a producción, leer dos caravanas distintas y repetir una;
   comprobar los ceros iniciales y el conteo sin duplicados. Registrar sin lote,
   consultar la ficha y pesar. Reiniciar y verificar la conservación.
3. Cambiar a Ajustes, escribir, ir a Inicio y volver. El lector sólo debe tomar
   foco en Escanear y fuera de formularios; comprobar «Lector listo» antes de leer.
4. Autorizar el dispositivo con su operador real y verificar una captura real,
   pérdida de señal/respuesta, reenvío con el mismo recibo y conciliación web.
   No sincronizar la cola ficticia usada para aprender la aplicación.
5. Administración confirma el corte inicial y los saldos con respaldo. Las cifras
   históricas pendientes del diagnóstico no se resuelven inventando pesos,
   nacimientos, destinatarios sanitarios o cobros.

La firma definitiva/iOS y las fuentes de bancos, mercado, SIGSA o satélite
requieren acceso, protocolo o proveedor. Ninguno se presenta como integración
oficial completada a partir de las pruebas sintéticas.
