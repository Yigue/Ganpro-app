# Tratamientos móviles y reintentos de captura

Revisión posterior a [25: tacto móvil](25-tacto-movil-y-cierre-pendiente.md).
No se da por aceptada la operación física con el teléfono/lector ni se completa historia real.

## Problemas corregidos

El buscador sanitario podía aceptar una respuesta anterior después de editar la caravana,
o después de que otra búsqueda hubiera seleccionado otro animal. Ahora cada búsqueda
conserva su secuencia; cambiar el texto, cerrar o cambiar la sesión invalida la anterior.
Se exige animal activo y se informa el error de consulta con referencia segura.

Una dosis vacía se enviaba como `1`. Ahora un medicamento exige cantidad positiva declarada
en la unidad del insumo y una partida del producto, no vencida y con cantidad suficiente en
el último corte confirmado. Se informa el corte. Un procedimiento sin insumo conserva dosis
opcional desconocida como `NULL`; no se inventa una dosis ni se calcula una recomendación
veterinaria. Se acepta coma decimal. Cambiar de operación limpia partida y dosis.

El formulario está dividido en hooks y vistas, con tamaño fijo del panel y scroll/teclado
utilizables. Los errores de catálogo no se presentan como un catálogo vacío válido. Un teléfono
sin autorización no prepara aplicaciones. La interfaz indica que la captura queda pendiente
hasta la confirmación del servidor; no informa una aplicación o un consumo ya realizados.

La cola acepta una identidad de captura estable. Dos envíos con igual clave, dispositivo,
comando y contenido conservan una sola operación y su estado/recibo. Un contenido distinto
con la misma clave exige revisión. El formulario conserva clave y fecha efectiva al reintentar
una escritura fallida y bloquea la doble confirmación simultánea.

## Contrato del hecho

- Fuente: operador en el dispositivo autorizado; destinatario: animal seleccionado explícitamente.
- Fecha efectiva: primera confirmación de la captura. Dosis: cantidad total de ese animal,
  en la unidad de stock del insumo; si no hay medicamento ni dosis declarada queda desconocida.
- Servidor: `health.apply` vuelve a validar autorización, estado, producto, partida y cantidad.
  Confirma destinatarios, retiro, inventario, costo y recibo juntos; una referencia offline
  desactualizada puede quedar en revisión, sin sobrescribir decisiones del dashboard.
- La captura local no crea un log sanitario alternativo ni calcula consumo/costo por su cuenta.
  No requiere migración nueva: conserva contrato servidor 97 y SQLite local 4 / intercambio v3.

## Evidencia

**80 pruebas Jest aprobadas**, 22 suites; tipos y lint aprobados. Incluyen respuesta RFID
fuera de orden, dosis vacía/decimal, partida vencida, falta de autorización, fallo de catálogo,
fallo de guardado con reintento estable y doble confirmación. La cola se prueba con fallo de
almacenamiento, concurrencia, confirmación previa, campos reordenados y contenido incompatible.
Se conservan las verificaciones de tacto sin descarte y pesaje con reenvío.

El piloto Android incorpora el recorrido del panel sanitario con teclado y el bloqueo de
captura sin autorización, además del tacto vacío y las dos actualizaciones SQLite históricas.
La compilación/ejecución del APK se registra cuando termine CI. No sustituye el ensayo físico,
la sincronización productiva con dispositivo real ni la aceptación de saldos e historia.
