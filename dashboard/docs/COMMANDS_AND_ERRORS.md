# Comandos, eventos y errores del dashboard

Alcance: Ganpro-app/v1/dashboard. PostgreSQL/Supabase es compartido con la app
WatermelonDB v3. No introducir modelos de organizaciones ni service role en formularios.

## Agregar una operación

1. Definir tipos y schema Zod en un módulo pequeño antes de la lógica.
2. Crear una server action con `crearAccion(schema, handler, {name, roles, revalidate})`.
   Los roles de escritura son admin/campo; asesor solo lee. El servidor vuelve a validar.
3. Usar `FormDialog` o `useAccion` para enviar `_commandKey`. La clave permanece
   estable ante una respuesta perdida y se renueva después de éxito confirmado.
   `useAccion` conserva también `_operationAt` para que las fechas efectivas no
   cambien al reenviar, incluso después de medianoche. El servidor valida esa
   marca y la mantiene en el contexto; las validaciones SQL siguen siendo obligatorias.
4. Para stock/caja usar `runOperation(supabase, 'nombre.operacion', datos)`.
   Agregar el nombre al dispatcher SQL y una función privada con tipos explícitos.
5. Dentro de la misma transacción validar referencias, estado, carencia, fechas,
   versión y permisos; confirmar todas las filas y auditoría juntas.
6. Revalidar las páginas afectadas después del commit. Un fallo de caché no debe
   informar que la escritura falló. No reintentar automáticamente escrituras.
7. Probar rollback tardío, clave repetida, concurrencia, asesor/anónimo y sync móvil.

`ganpro_command` toma un bloqueo transaccional compartido con sincronización,
verifica rol desde perfiles, guarda recibo actor/nombre/fingerprint/resultado y
rechaza reutilizar una clave con otro contenido. Los helpers no son RPC públicos.
La clave evita duplicaciones por reenvío; no sustituye las reglas del negocio.
Para edición usar la versión recibida del servidor, nunca inventar una nueva.

`applyBatch` sirve para escrituras simples permitidas en varias tablas, dentro de
una transacción. No puede escribir caja ni comprobantes comerciales. Los cambios
de stock y pagos deben usar su comando específico.

## Clasificación de errores

- `InputError`: validación de datos del usuario, mensajes por campo públicos.
- `DomainError`: código de negocio incluido en la lista de mensajes públicos.
- `databaseError`: solo reconoce un mensaje EXACTO `GANPRO_CODIGO` permitido;
  textos SQL, detalles del proveedor y errores desconocidos quedan internos.
- `DataError`: indisponibilidad de DB/API o salida externa inválida; devuelve un
  mensaje general y `requestId`. Nunca devolver `error.message` del proveedor.
- Redirect/notFound de Next conservan su control de flujo.

`requestJson` limita el tiempo de espera y valida la salida externa con Zod.
Una salida inválida del proveedor no es un error de input del usuario.
Los formularios muestran validaciones, conflictos y una referencia para fallos
operativos. No incluyen SQL, URL, stack, tokens, credenciales ni payloads.

## Eventos y diagnóstico

`executeCommand` emite started/succeeded/failed con nombre, referencia, duración
 y código seguro. Se registran como JSON en los logs del servidor (Vercel Logs en
el despliegue); no existe una consola técnica pública en el dashboard.
Los observadores son telemetría: una excepción suya no cambia un commit exitoso.
No hacer desde ellos ventas, pagos, modificaciones de stock o emails.

La auditoría de negocio es `command_audit`, escrita por triggers en la transacción,
con actor, origen, clave y antes/después. Contiene datos del establecimiento y su
lectura requiere perfil autenticado. Los recibos no tienen política de lectura
para clientes. La app actual conserva la identidad del operador y del dispositivo autorizado.
`command_audit.device_id` vincula capturas enviadas por ese teléfono. La clave compartida anterior
sólo puede habilitarse durante una transición controlada y no acredita identidad individual.

## Contratos del campo

- `potreros` son superficies físicas; `lotes` son agrupaciones ganaderas.
- Venta/compra actualizan animales, eventos y obligación financiera juntos.
- El cobro/pago crea asientos; la obligación por sí sola no altera caja.
- Transferencias y saldos de apertura no son ingresos/gastos.
- Correcciones: reversión de pago y anulación con controles; no borrar historial.
- Las fechas de negocio usan Argentina; timestamps móviles continúan en ms.
- El área del mapa se calcula en servidor. Es aproximada y no una mensura legal.

## Verificación local

`npm ci`, `npm run lint`, `npm run typecheck`, `npm test`, `npm run build`.
Para PostgreSQL, navegador y limitaciones del arnés ver `TESTING.md`.
Para aplicar migraciones y conciliar datos anteriores ver `DEPLOYMENT.md`.

Los comandos `supply.*`, `nutrition.*`, `repro.*`, `grazing.*`, `inventory.close`, `bank.*`, `scenario.*` y `document.attach` siguen el mismo dispatcher y recibo. Ver INTEGRATED_WORKFLOWS.md para reglas, compatibilidad móvil y límites del upload.

Los comandos `stock.generic`, `stock.readings` y `health.schedule-status` siguen
el mismo contrato transaccional. Ver [STOCK_AND_OPERATIONS.md](STOCK_AND_OPERATIONS.md)
para identidad pendiente, lectura HID, cotización y aplicación de tareas.

`stock.lot-save` usa el mismo recibo y auditoría. Antes de escribir stock se
comprueban columnas y `ganpro_stock_capabilities()`, incluyendo el dispatcher,
para detectar instalaciones parciales. Las consultas de clima son de sólo lectura,
con errores seguros y referencia en logs, y no producen comandos de inventario.
Ver [STOCK_FIELD_WORKFLOWS.md](STOCK_FIELD_WORKFLOWS.md) para flujos, condiciones
comerciales, calendario anual, recomendaciones climáticas y migraciones 57–60.

Las altas de catálogo, programación, raciones, suplementos y precios usan `batch` para conservar el recibo al reenviar. `repro.service` y `config.paddock` agregan validación transaccional; requieren migraciones 61–62. El corte de tesorería es de sólo lectura y no genera asientos. Ver [correcciones analíticas](producto/13-correcciones-analisis.md).

## Contrato V1, migraciones 63–82

- `company.funding`, `company.reverse` y `company.asset-open`: sólo admin. Capital, interés y correcciones conservan vínculos y recibos; la apertura de un activo no registra caja.
- `counterparty.save` usa versión de edición; los documentos mantienen el nombre histórico.
- `analysis.save` conserva un corte de stock, documentos y precios con fuentes/supuestos; un reenvío devuelve el mismo corte.
- `stock.weight-review`: sólo admin, versión y respaldo obligatorio; conserva valor y fecha de la pesada.
- `health.apply-many` valida el grupo completo y aplica en una transacción con destinatarios fijos.
- Los errores se muestran por etiqueta de campo y el diálogo conserva el borrador. El envío se realiza dentro de una transición React para impedir que el reset automático borre entradas rechazadas.

Cada teléfono usa un token revocable y un operador aprobado. El servidor valida la credencial,
el `device_id` y el rol en cada intercambio. El móvil primero publica sus identidades locales,
luego envía comandos con clave estable y por último actualiza recibos, retiro e información confirmada.
No procesar una cola antes de recuperarla del almacenamiento. Una respuesta HTTP 200 sin recibo válido
no confirma una captura. Una respuesta perdida mantiene la clave; un rechazo de negocio conserva el registro
para revisión. Cambiar de operador no autoriza a reenviar capturas bajo otra identidad.

Las lecturas conservan `captureId`; pesos y traslados locales se escriben por batch atómico.
Los pesos comerciales colectivos no forman parte de la GDP individual. Un peso antiguo sin procedencia
queda identificado para revisión, sin completar su origen a partir de su importe.
Para credenciales usar SecureStore, nunca AsyncStorage ni logs. Las exportaciones de recuperación son
explícitas y contienen capturas/recibos, sin la URL de autorización.

La preparación de push v3 convierte únicamente relaciones opcionales vacías a NULL y el estado legado PENDING a PENDIENTE. No completa referencias requeridas ni transforma tareas terminadas en pendientes.

## Permisos en Supabase administrado (83)

Supabase puede asignar EXECUTE directamente a anon/authenticated/service_role al crear funciones.
Revocar únicamente PUBLIC no elimina esas asignaciones. Cada helper nuevo debe revocar explícitamente
los cuatro destinatarios y conceder sólo la entrada pública necesaria; no abrir una función interna
para evitar un error de permisos. Las funciones ganpro_ tienen search_path fijo con pg_catalog,
public y extensions, ya que pgcrypto reside en extensions en Supabase.

83 conserva para authenticated el dispatcher, consultas autorizadas y gestión administrativa de dispositivos.
Sync y el intercambio de credenciales sólo se conceden a service_role. Los triggers y helpers se ejecutan
bajo el propietario del comando. Antes de publicar, ejecutar las pruebas con los permisos predeterminados
de la plataforma y comprobar también una instalación de pgcrypto fuera de public.

## Cierre funcional, contratos 95–96

`finance.liquidate/offset/offset-reverse/retention-use` separan bruto, deducción, crédito recuperable
y efectivo. Una compensación no crea caja; una aplicación de retención no descuenta dos veces la venta.
`company.asset-purchase/revalue/dispose/reverse/cancel` conservan obligación, capital y amortización;
sólo la ganancia/pérdida de venta integra el resultado. No convertir el capital en gasto operativo.
`budget.save` y `analysis.save` crean versiones: una revisión conserva o reemplaza explícitamente
su corte y rechaza una segunda rama concurrente. Kg presupuestados de venta son kg facturados.

`repro.acquired/birth/parentage` distinguen preñez comprada, parto y parentesco desconocido.
`stock.movement-reverse` y `repro.birth-reverse` requieren contrato 96, rol admin, versiones,
motivo, períodos abiertos y ausencia de hechos posteriores incompatibles. Conservan originales
y referencias; una corrección de inventario no es producción ni ganancia. Valores sin respaldo
quedan NULL y el indicador informa su cobertura. Nunca inferir esos valores desde el precio actual.

`operations.review`, `stock.opening-review/weight-discard` y `health.recipients-review` requieren
respaldo y no permiten cerrar diferencias todavía presentes. El panel operativo muestra referencias
y estado seguro; nunca recibos completos, tokens de dispositivos ni mensajes del proveedor.
Ver [cierre del backlog](producto/17-cierre-del-backlog.md) para reglas y pruebas numéricas.

## Captura móvil y nutrición

Las validaciones locales conocidas usan `NativeValidationError`; nunca envolver
una excepción de SQLite/API en esa clase. `nativeUserMessage` conserva el texto
de validación y convierte lo técnico en mensaje operativo con referencia.
`recordNativeFailure` no registra SQL, URL, payload ni nombres de excepción arbitrarios.
Las consultas tardías no reabren formularios ni conservan la ficha de otro animal.
El foco HID pertenece sólo a Escanear activo, sin formularios; no cerrar globalmente
el teclado. Los reinicios deben conservar identidades de captura y estados pendientes.

Una entrega `nutrition.deliver` expresa kg totales tal cual y lleva lote, potrero,
fórmula, `formula_version` y fecha efectiva. No reintentar con una clave nueva por
perder la respuesta: conservar la original para recuperar su recibo. Una fórmula
cambiada requiere revisión, no reemplazar automáticamente su versión en el envío.

Contrato 97: el bloqueo de la fórmula y su revisión se valida dentro del comando
antes de consumir. La búsqueda de un recibo ya confirmado antecede a esa guarda:
una edición posterior no vuelve a ejecutar la entrega ni invalida el recibo.
La versión enviada corresponde a la fórmula que el operador eligió, no a una
consulta nueva al pulsar Guardar. Los clientes anteriores conservan compatibilidad;
no usar esa compatibilidad para quitar la revisión de los formularios nuevos.

SQLite local v4 archiva completas las dos variantes v3 de `raciones`, con IDs,
columnas y estados pendientes. No borrar/reiniciar para corregir el esquema ni
convertir un plan histórico en una entrega. Ensayar ambas variantes en el adaptador
Android real y conservar la recuperación antes de pedir un pull completo.

Las hojas de manga con puntos de apertura porcentuales fijos desactivan el tamaño
dinámico para no insertar un punto mínimo fuera de pantalla. El recorrido nativo
comprueba los controles de selección/alta, su persistencia y la pesada posterior.
Un mock del componente no acredita posición ni acceso con el teclado nativo.
Ver [verificación vigente](producto/23-verificacion-web-y-piloto-tablet.md).


Los cambios del renderer, contenedores o límites de carga deben verificar también
la finalización visible de las acciones, no sólo su escritura SQL. Un formulario
no puede quedar indefinidamente en «Guardando» después de confirmar. Los ensayos
del mapa conservan los controles de errores de página y avisos de hidratación.
Ver [compatibilidad y aceptación](producto/24-render-web-y-aceptacion.md).
