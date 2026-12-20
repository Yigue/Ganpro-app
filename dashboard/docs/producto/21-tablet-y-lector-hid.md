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

## Verificación automatizada

Tipos y lint aprobados; 44 pruebas Jest, incluidas lecturas rápidas, ceros,
rebotes, consulta fallida, navegación durante la consulta y propiedad del foco.
El workflow Android genera un único APK con ARM64 y x86_64 y ejecuta pruebas de
interfaz sobre Android 13 emulado, perfil tablet, sin red ni servidor configurado.
La compilación y el emulador son jobs separados. Una corrección exclusiva del
arnés puede repetir la prueba sobre un artifact existente, indicando run y SHA
completos; el informe distingue siempre código del APK y código del arnés.
El recorrido usa el adaptador SQLite real, entrada HID por texto + Enter y
force-stop/reinicio; conserva evidencias con datos exclusivamente sintéticos.
La ejecución se registrará al finalizar. No declara sincronización productiva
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
