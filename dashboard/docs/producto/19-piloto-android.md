# Piloto Android sin reemplazar la app de campo

> Registro del primer instalador. El APK universal, la actualización SQLite v4 y el recorrido tablet vigentes se documentan en [23](23-verificacion-web-y-piloto-tablet.md).

El workflow [Android pilot APK](https://github.com/Yigue/Ganpro-app/actions/workflows/android-preview.yml)
compila la app nativa con Gradle en GitHub, sin credenciales de Expo/EAS ni claves de producción.
Genera JavaScript embebido; no necesita Metro ni Expo Go para abrirse.
Compilación aprobada: [run 50662547443](https://github.com/Yigue/Ganpro-app/actions/runs/50662547443),
código `7c59b33c16eaf5299d92f3fbf44b5921c8388aef`. El artifact contiene APK y SHA256SUMS;
también se entregó una copia en la conversación. Vence en GitHub el 03/01/2027.
APK verificada contra el checksum del artifact: 33.927.803 bytes,
SHA256 `210351429c4c98963dfc6f84d940d72bd83b90499d69078d1d6d0de88ee6f6d4`.
Contiene manifest con la identidad del piloto, bundle JavaScript embebido y librerías ARM64/Hermes.
CI verifica las versiones recomendadas por el SDK de Expo antes de compilar; no usa
resolución permisiva de peers. El NDK lo define Expo/React Native, sin una opción ignorada
de expo-build-properties. El plugin de fuentes se declara en la configuración dinámica.

La app conserva SQLite asíncrono y esquema v3. Se desactiva en el plugin únicamente la
inyección del host JSI anterior, que causaba un error Kotlin en React Native 0.81; el adaptador
ya usaba ese puente asíncrono. No se reinicia la base ni se habilita una implementación nueva.
Ver [dependencias y compilación](20-dependencias-y-compilacion.md) para parches y regresiones.

## Identidad e instalación

- Nombre visible: **Ganpro Prueba**.
- Paquete: `com.ganpro.app.preview`, diferente de `com.ganpro.app`.
- Destino de este piloto: Android 8+ ARM64.
- Variante release con firma de desarrollo generada por el proyecto; no es un paquete de Play Store.
- APK y SHA256 se publican como artifact accesible según los permisos del repositorio,
  durante 14 días. No se suben `.env`, credenciales, keystores ni bases del usuario.

La identidad diferente permite instalar al lado de Ganpro. La base SQLite, SecureStore y capturas
de la app anterior permanecen en su sandbox; no se importan automáticamente al piloto.
No desinstalar ni limpiar la app anterior para probar ésta. El token de un teléfono es secreto;
autorizar/revocar desde Configuración y no compartir su URL en capturas o logs de soporte.

`GANPRO_ANDROID_PREVIEW=true` activa únicamente nombre y paquete Android de prueba.
Sin esa variable se conservan nombre Ganpro y paquete com.ganpro.app; la distribución EAS
existente continúa separada. iOS y la firma de distribución definitiva requieren acceso del propietario.

## Recorrido de aceptación

1. Verificar apertura nativa y SQLite sin configurar URL de producción. Cargar un animal genérico,
   identificarlo y registrar una pesada individual; cerrar y abrir la app. Comprobar la captura
   y su identidad. Las capturas de ensayo no se sincronizan con la base del establecimiento.
2. Exportar la recuperación y verificar que contiene capturas/recibos, sin credenciales.
   La exportación no elimina datos ni autoriza a reenviar hechos bajo otro operador.
3. Para el ensayo de sincronización usar una base aislada o capturas reales aprobadas por el
   administrador. No conectar a producción una cola con animales o movimientos ficticios.
   Autorizar el teléfono con su operador real y comprobar conexión/estado confirmado.
4. Cortar señal, capturar una operación real y reiniciar. Al recuperar señal debe conservar la
   misma clave, obtener un único recibo y mostrar el impacto en la ficha web.
5. Probar respuesta perdida después de confirmar en servidor: el reenvío debe devolver ese recibo.
   Si hay una venta web incompatible, conservar la captura para revisión y comprobar su exportación.
6. Revocar el teléfono y confirmar rechazo seguro sin perder pendientes. Hacer la conciliación
   con Administración antes de adoptar el piloto como reemplazo operativo.

El lector/balanza se ensayan con sus equipos reales y protocolo documentado. Una carga por teclado,
prueba Loki o compilación APK no acredita por sí sola comunicación Bluetooth/USB ni recuperación SQLite.
Registrar teléfono/Android, lector, operación, referencia, resultado esperado/observado y respaldo.

Ver [publicación y adopción](18-publicacion-y-adopcion.md) para el circuito de negocio y los saldos pendientes.
