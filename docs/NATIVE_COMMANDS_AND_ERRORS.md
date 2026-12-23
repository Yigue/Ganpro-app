# Comandos, capturas y errores móviles

Aplicar junto a `AGENTS.md` y `dashboard/docs/COMMANDS_AND_ERRORS.md`.
La app conserva capturas; la confirmación de negocio corresponde al servidor.

## Formularios de comandos

1. Definir el input y validar datos/unidades antes de escribir. No sustituir un faltante
   por una dosis, pago, lote, peso o ingreso inventado. Un dato desconocido es `NULL`.
2. Usar `useCommandCapture(session)` para una sesión explícita de formulario. Valida primero
   y ejecuta la escritura dentro de su callback. El hook conserva UUID/fecha ante fallo,
   impide doble confirmación y sólo reinicia la identidad al abrir otra sesión.
3. Pasar la clave a `enqueue(nombre, datos, key)` y usar la fecha del callback para el hecho.
   No generar otra clave/fecha al reintentar el mismo hecho. No reintentar en un observador.
4. La cola persiste antes de confirmar la captura. Igual clave, dispositivo y contenido
   conservan una operación/estado/recibo; diferente contenido exige revisión. Persistir
   localmente no equivale a confirmar inventario, costo, deuda o caja.
5. Deshabilitar campos y cierre mientras se guarda. Una selección masiva confirma sólo
   sus IDs capturados; no marcar otras lecturas resueltas después como procesadas.

Ejemplo:

```tsx
const capture = useCommandCapture(visible);
async function save() {
  if (!validInput) return;
  await capture(async ({key, fecha}) => {
    setSaving(true);
    try {
      await useCommandQueue.getState().enqueue('finance.document', {...validated, fecha}, key);
      onCaptured(); // sólo captura pendiente; nunca «cobro realizado»
    } catch (error) {
      setError(nativeUserMessage(error, 'finance.capture', 'No se pudo conservar el comprobante.'));
    } finally {setSaving(false);}
  });
}
```

Entradas actuales: comprobantes, entregas nutricionales, sanidad masiva y sanidad individual.
Esta última mantiene su mutex/identidad propios con el mismo contrato probado. Las capturas
SQLite directas requieren identidad estable y batch atómico; no se convierten en comandos
alternativos que dupliquen el mismo hecho al sincronizar.

## Errores y asincronía

- Sólo `NativeValidationError` con texto propio de negocio se muestra literalmente.
  No envolver errores SQL/API en esa clase. `nativeUserMessage` conserva referencia y
  `recordNativeFailure` registra sólo información técnica permitida, sin payload ni token.
- La búsqueda de un animal debe invalidarse al cambiar caravana, cerrar o cambiar de sesión.
  Una respuesta anterior no puede reemplazar un destinatario más reciente.
- Un fallo de catálogo/retiro/ficha bloquea la acción que depende de ese dato. No se interpreta
  como catálogo vacío, ausencia de retiro ni guardado exitoso en modo demo.
- El servidor valida de nuevo permisos, versiones, períodos, destinatarios e inventarios
  y confirma efectos/recibo en una transacción. Datos offline viejos pueden requerir revisión.

## Regresiones mínimas

Entrada inválida, doble toque antes del siguiente render, fallo de almacenamiento, reintento
con igual clave/fecha, contenido cambiado, respuesta perdida y recuperación tras reinicio.
Para sanidad masiva verificar dosis por animal frente al consumo total. Para dinero conservar
centavos declarados y separar comprobante de pago. Añadir prueba nativa cuando se cambia
captura, foco o SQLite: un bundle o un mock no prueban un teclado/lector ni un APK.
