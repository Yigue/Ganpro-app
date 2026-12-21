
## Hallazgos del recorrido nativo del 21 de diciembre

El ensayo sobre el APK `9d2ae02` confirma arranque sin servidor, escritura en
Ajustes al volver de Inicio, lectura de dos RFID con ceros iniciales y recuperación
tras force-stop. Detectó que el alta masiva quedaba casi fuera de pantalla:
el tamaño dinámico agregaba un punto de apertura mínimo antes del 60 % definido.
Se fijan los puntos explícitos en los formularios de manga, con desplazamiento
para los datos del alta. La selección, datos, estilos y escritura masiva quedan
separados; cada módulo nuevo tiene menos de 150 líneas. La prueba nativa se
repite sobre un APK nuevo antes de entregarlo.

La auditoría de dependencias volvió a bloquear CI por una alerta alta nueva de
`plist` transitiva de Expo/xcode. Se fija `plist` 5.0.1, conservando Expo SDK 54;
no se desactiva el control. Node 22 verifica parse/build a través de `plist` y
`simple-plist`, y el prebuild de Android e iOS se completa. La auditoría queda
sin altas/críticas y con ocho moderadas transitivas de glob/minimatch/semver,
principalmente herramientas de compilación. No se fuerzan versiones mayores de
Expo, Reanimated o Worklets para ocultarlas. Se mantienen en seguimiento.
