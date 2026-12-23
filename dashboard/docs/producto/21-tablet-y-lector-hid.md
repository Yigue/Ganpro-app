# Tablet Android y lector que funciona como teclado

Equipo indicado por el responsable: Lenovo Tab P12, probablemente, y lector de
caravanas HID (escribe como un teclado). No se confirmó un modelo de balanza.
La prueba física de ese lector continúa pendiente; un emulador no acredita
emparejamiento Bluetooth/USB, batería, alcance ni la configuración del terminador.

## Correcciones de captura

El capturador sólo recibe foco en Escanear, con recuperación terminada y sin un
formulario abierto. Se eliminó el cierre global del teclado; Ajustes y los
formularios conservan su entrada. Se respeta la preferencia de foco automático.
Las lecturas inválidas muestran cómo reintentar sin producir un alta. Las consultas individuales tardías no abren formularios después de navegar.

La ventana contra rebotes se aplica a cada RFID: dos caravanas diferentes no se
descartan por llegar con menos de 300 ms de diferencia. El identificador sigue
siendo texto, incluidos ceros iniciales. Releer una captura procesada conserva
su estado e identidad. Las capturas de la sesión se siguen recuperando desde
almacenamiento. Una consulta interrumpida se vuelve a verificar al reabrir la sesión; no se convierte automáticamente en animal nuevo. Una consulta iniciada termina de completar su ficha aunque
se cambie de pestaña.

Alta individual y masiva permiten **Sin lote**, sin crear un lote ficticio. Sexo
y categoría siguen siendo obligatorios y coherentes; el alta crea el animal y
su evento inicial en una única escritura local. No modifica dinero ni sanidad.
La fecha efectiva es la de captura local; el servidor conserva la validación,
confirmación y conciliación al sincronizar. Los fallos operativos muestran una
referencia segura; una falla de consulta no se interpreta como animal nuevo.

El arranque comprueba que SQLite responda antes de habilitar captura y sync.
Si falla o no responde en 20 segundos, permite reintentar sólo la lectura y
compartir capturas sin depender de SQLite, sin borrarlas y sin incluir credenciales
de configuración. Los errores de interfaz tienen además una recuperación en la raíz.

Los formularios de eventos dejan de reutilizar una ficha anterior: se limpian al
cambiar caravana o reabrir, ignoran respuestas tardías y bloquean el guardado si
no pueden consultar ficha y retiro. Las validaciones locales tienen una clase
explícita; las fallas de SQLite/API muestran un mensaje operativo y referencia,
sin imprimir consulta, URL, cuerpo ni un nombre de excepción arbitrario.

## Verificación automatizada

Tipos y lint aprobados; 61 pruebas Jest, incluidas lecturas rápidas, ceros,
rebotes, consulta fallida, navegación durante la consulta y propiedad del foco.
El workflow Android genera un único APK con ARM64 y x86_64 y ejecuta pruebas de
interfaz sobre Android 13 emulado, perfil tablet, sin red ni servidor configurado.
La compilación y el emulador son jobs separados. Una corrección exclusiva del
arnés puede repetir la prueba sobre un artifact existente, indicando run y SHA
completos; el informe distingue siempre código del APK y código del arnés.
El recorrido usa el adaptador SQLite real, entrada HID por texto + Enter y
force-stop/reinicio; conserva evidencias con datos exclusivamente sintéticos.
El recorrido aprobó nueve escenarios; ver [evidencia vigente](23-verificacion-web-y-piloto-tablet.md). No declara sincronización productiva
ni aceptación física de la Lenovo.

## Preparación de la prueba física

Instalar Ganpro Prueba junto a la aplicación existente; no desinstalar la app de
campo ni borrar sus datos. Configurar el lector en modo teclado con sufijo Enter.
Leer dos caravanas distintas, repetir una, cambiar a Ajustes y escribir, volver
a Escanear y reiniciar. Verificar identificación completa, cantidad de capturas,
alta sin lote y conservación de pendientes. Después ejecutar la jornada con
el servidor autorizado y comprobar recibos/conciliación desde Administración.
Los datos históricos y saldos necesitan su respaldo real; no se completan con
el ensayo sintético.

## Corrección de nutrición y actualización local v4

Se detectaron dos esquemas históricos v3 para `raciones`: una instalación nueva
usaba fórmulas (`nombre`/`descripcion`), mientras una actualización podía conservar
el plan anterior (`lote_id`, suplemento, kg/día/animal). La pantalla consultaba
columnas que no existían en la instalación nueva.

La actualización local v4 conserva la tabla completa anterior como
`raciones_archive_v3`, incluyendo IDs, columnas, fechas y estados pendientes.
Reconstruye únicamente la caché de fórmulas confirmadas y conserva una copia de
recuperación en almacenamiento de la app. Los planes y datos no confirmados se
identifican para revisión en Ajustes y se incluyen al compartir capturas; no se
convierten en entregas, consumos ni costos. La sincronización solicita un corte
completo después de reparar la caché. No se reinicia la base ni se cambia la
identidad del establecimiento, animales, eventos u otras capturas.

La pantalla móvil muestra las fórmulas por nombre y permite conservar entregas
para un **lote y un potrero reales con hacienda** mediante el comando durable
`nutrition.deliver`. «1,5» se captura como **1,5 kg totales tal cual**, sin multiplicar
por cabezas ni simular una dosis diaria. La fecha efectiva es la captura del
operador. Materia seca, insumos y costo se confirman juntos en el servidor;
la captura local no muestra esa confirmación por adelantado ni crea caja.
Se envía la versión de fórmula consultada: el servidor debe rechazar una fórmula
reformulada durante la desconexión. Esa guarda requiere el contrato 97 antes
de adoptar este APK para entregas reales.

Tipos/lint y 61 Jest aprobados. Los dos layouts v3 se ensayaron con SQLite real,
conservación completa del archivo y rollback ante falla tardía. El workflow añade
ambas actualizaciones al recorrido de Android nativo, que aprobó los nueve escenarios;
ver [evidencia vigente](23-verificacion-web-y-piloto-tablet.md). El lector físico y los respaldos de negocio siguen pendientes.


La activación HID vuelve a enfocar al pasar de pantalla o iniciar la sesión;
«Lector listo» se muestra sólo tras confirmar foco nativo. Hay activación manual
también durante la manga. Los terminadores CR/LF vacíos no alteran una lectura
aceptada y un foco tardío de una pantalla inactiva no se marca como disponible.
El ensayo móvil conserva pendiente la validación física del lector.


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
no se desactiva el control. Se exige Node 22.13+ para la carga CommonJS de esa dependencia ESM. Node 22 verifica parse/build a través de `plist` y
`simple-plist`, y el prebuild de Android e iOS se completa. La auditoría queda
sin altas/críticas y con ocho moderadas transitivas de glob/minimatch/semver,
principalmente herramientas de compilación. No se fuerzan versiones mayores de
Expo, Reanimated o Worklets para ocultarlas. Se mantienen en seguimiento.
