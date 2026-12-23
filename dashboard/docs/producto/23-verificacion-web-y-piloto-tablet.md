# Verificación de publicación y piloto tablet — 21/12/2026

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

- Código del APK: `09083cbea6b436e94f783e408dfbcaa4e2a00e51`.
- [Compilación Gradle aprobada](https://github.com/Yigue/Ganpro-app/actions/runs/50904854579/job/157134495033),
  ARM64 + x86_64, bundle JavaScript embebido, paquete `com.ganpro.app.preview`.
  Artifact `17484316796`, disponible hasta el 04/01/2027.
- APK: **51.418.626 bytes**, SHA256
  `2affc4d8072bbe98e203f7910a5a9d72841cdebb4c323f510a1cd762603a7c64`.
- [Recorrido tablet aprobado](https://github.com/Yigue/Ganpro-app/actions/runs/50910038732):
  **9 escenarios** en Android 13, SQLite nativo, datos sintéticos, sin servidor.
  Arnés `157db2e446afa819f98d1d5352941e0987f7d388`, mismo APK verificado por checksum;
  evidencia `17485543251`. La compilación y el recorrido son ejecuciones separadas.
- Confirma arranque offline; foco en Ajustes al volver de Inicio; RFID con ceros y
  duplicados; recuperación de cola; alta masiva sin lote; inventario al reiniciar;
  pesada individual **250,5 kg** e historial conservados tras reiniciar; y ambas
  actualizaciones v3→v4 con preservación exacta de animales, eventos, IDs y archivo
  íntegro de raciones. La caché sólo reconstruye fórmulas confirmadas.
- [CI móvil del código del APK](https://github.com/Yigue/Ganpro-app/actions/runs/50904866783)
  y [CI móvil del arnés](https://github.com/Yigue/Ganpro-app/actions/runs/50910045073)
  aprobados: 61 Jest, tipos, lint, SDK, assets/plantillas y bundles Android/iOS.
  La auditoría de producción queda sin altas/críticas y con ocho moderadas transitivas.

El ensayo detectó el alta masiva fuera de pantalla, corregida antes de compilar
este APK. También se corrigió el arnés: confundía el título «Registrar Evento» con
el botón «REGISTRAR EVENTO» al ignorar mayúsculas. Ahora elige el control real,
valida el peso escrito, exige un área visible y comprueba que el formulario cierre.
La captura posterior y el SQLite recuperado confirman el guardado; no se omite el
control de historial para obtener un resultado aprobado.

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
