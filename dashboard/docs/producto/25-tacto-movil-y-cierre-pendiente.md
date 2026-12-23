# Tacto móvil y condiciones de cierre

La revisión posterior a la publicación web detectó una falla en la captura individual
móvil: un tacto vacío guardaba primero el evento y después intentaba convertir el animal
en `Vaca Descarte`. La categoría no era admitida por ese camino, por lo que podía mostrarse
un error después de haber guardado parte de la operación. Repetirla agregaba otro evento.
Además, un diagnóstico vacío no decide por sí mismo el descarte del vientre.

## Corrección

- El resultado es obligatorio. La interfaz y el repositorio exigen hembra activa con
  categoría Vaca, Vaquillona o Vaca Descarte; no se infiere edad ni sexo faltante.
- Se conserva la identidad del animal, categoría, existencia, lote, peso y sus antecedentes.
  La única escritura del tacto es la observación, en un batch local.
- La captura individual conserva ID y fecha efectiva al reintentar; un segundo envío con
  esos mismos datos devuelve el evento existente. Otro contenido con ese ID requiere revisión.
  El bloqueo del formulario impide confirmar dos veces durante la misma escritura.
- Fuente: captura de campo del operador. Resultado: preñada/vacía, sin unidad monetaria
  ni física. Destinatario: un animal explícito. Fecha: instante de la primera confirmación.
  El evento mantiene el contrato v3 `TACTO` / `tacto:prenada|vacia` y su historial sincronizable.
- La pantalla identifica esta captura como **observación de campo**. No la presenta como
  cambio de un ciclo ni la usa para inventar un servicio o mejorar indicadores reproductivos.
  El diagnóstico oficial del ciclo se registra desde Reproducción del dashboard, que ya
  valida etapa, fecha y permisos por comando. Vincularlo desde el teléfono requiere seleccionar
  explícitamente un ciclo confirmado; no se asigna automáticamente por animal o fecha.
- Se elimina el campo DTe/DTA del traslado interno individual: no se persistía ni emitía
  documento. Los datos documentales de ingresos/egresos siguen en Movimientos del dashboard.
- Se retira `AnimalRepository.updateEstado`, sin consumidores, que permitía una baja local
  sin el comando de negocio ni atomicidad entre evento y animal.
- El formulario se divide en contenedor, hook, tipos y vistas pequeñas. Las vistas no consultan
  WatermelonDB; los fallos operativos conservan referencia y no muestran SQL ni payload.

## Evidencia de código

Tipos, lint, dependencias Expo, assets y plantillas verificados. Jest: **73 casos aprobados**,
21 suites. Incluye validación al entrar al repositorio, resultado obligatorio, macho/ternera/
animal inactivo rechazados, categoría y stock conservados, fallo de escritura, reenvío con
igual identidad y rechazo de contenido distinto. Pesajes conservan atomicidad y el reenvío
no pisa un peso posterior. Sin nuevas dependencias; auditoría nativa: ocho moderadas del
árbol ya documentado, cero altas/críticas de producción.

Se añadió al piloto Android un caso con el APK de producción de prueba: capturar `vacía`,
reiniciar y verificar el evento en SQLite junto con `Vaca · ACTIVO`, dos existencias y el
peso anterior. La evidencia de compilación y ejecución se incorpora al terminar CI; este
archivo no acredita por sí solo una prueba física del lector.

## Condiciones que siguen abiertas

1. Jornada real con Lenovo Tab P12 y lector HID: foco, Enter, lectura, pérdida de red,
   reinicio, reconexión y conciliación con el dashboard. El emulador no homologa el hardware.
2. Responsable y respaldo real para saldos, aperturas, pesos, destinatarios sanitarios e
   históricos pendientes. No se completan por inferencia ni se inventan pagos para cerrarlos.
3. Recuperación integral de Auth/Storage y dispositivo, además del respaldo de tablas
   ya restaurado en una copia; autorización y aceptación del responsable del establecimiento.
4. Mercado/bancos/SIGSA/satélite automáticos requieren proveedor, acceso o calibración.
   Los formularios/CSV y Open-Meteo existentes no equivalen a esas conexiones oficiales.
5. El tacto móvil observado y el diagnóstico de ciclo son operaciones distintas. Sigue
   pendiente el flujo móvil con selección explícita del ciclo y su confirmación oficial.

No se declara el plan completo ni la aceptación de V1 cerrados por aprobar las pruebas.
La publicación web y su evidencia vigente están en [24](24-render-web-y-aceptacion.md).
