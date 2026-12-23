> Actualizaciones posteriores: [Supabase real y corrección 83](15-actualizacion-supabase.md) y [cierre funcional 95–96](17-cierre-del-backlog.md). Los resultados y limitaciones siguientes describen el incremento original.

> Registro histórico de la entrega 82. Para las funciones posteriores, despliegue real,
> pruebas actuales y condiciones aún pendientes consultar [17](17-cierre-del-backlog.md),
> [18](18-publicacion-y-adopcion.md) y [21](21-tablet-y-lector-hid.md).


# Implementación y verificación de Ganpro V1

Esta entrega implementa las correcciones del [informe inicial](AUDITORIA_BASE.md) sobre
Ganpro-app, base `v1`, en el PR #4. La aceptación productiva permanece abierta.
El negocio acordado es cría/recría, hacienda propia y gestión interna de caja, deuda,
costos y rentabilidad, conservando el establecimiento compartido y el esquema móvil v3.

## Entregas del plan

| Etapa | Cambios verificables en código | Condición para aceptar en el campo |
| --- | --- | --- |
| 1. Datos y compatibilidad | Procedencia de peso, registros incompletos preservados, revisión administrativa versionada, corte físico con reversión de kilos; admisión pendiente de cuentas nuevas. | Diagnosticar la base real, revisar usuarios existentes, conciliar pesos históricos y aperturas. |
| 2. Captura móvil y CI | Instalación limpia, observables compatibles, tipos/lint/Jest y bundles Android/iOS en CI; alta y manga por batch atómico, pesos individuales obligatorios, dosis numérica. | Nueva compilación nativa, SQLite y lectura física; confirmar reinicio y suspensión. |
| 3. Conexión y recuperación | Cola de lecturas persistente con identidad estable; credencial en SecureStore; dispositivo revocable por operador; comandos con recibo; sincronización al escribir y recuperar conexión. | Jornada con pérdida de señal/respuesta, cierre y reapertura, credencial revocada y conflicto real de stock. |
| 4. Empresa y conciliación | Clientes/proveedores enlazados con nombre histórico; aporte/retiro, préstamo y capital/interés, reversión vinculada, deuda en tesorería; activos de apertura y amortización mensual. | Conciliar con caja, extractos, cuotas y respaldo de los activos. Declarar saldos previos sin fabricar pagos. |
| 5. Indicadores y decisiones | GDP individual compartida; kilos comerciales separados; materia seca congelada; EV desconocido coherente; cobertura de valuación; simulador con datos/hipótesis visibles; comparación plan/real y análisis guardados con corte exportable. | Calibrar con una campaña conocida y confirmar política de costos/valuación. |
| 6. Experiencia y estructura | Diálogos con foco, Escape y borrador; errores por etiqueta; selección mixta; ficha móvil y actualización real; búsqueda común; gestión por pestaña; cursor único de lectura y reglas para colaboradores. | Prueba con una persona nueva, teclado, teléfono y datos del establecimiento. |

## Correspondencia con las observaciones

| Hallazgo | Corrección y evidencia |
| --- | --- |
| Desbordes en ocho vistas | Anchos mínimos, tablas con scroll propio, tarjetas y acciones adaptables; recorrido a 360/390 px con texto ampliado. |
| Foco y borradores | Diálogo nativo más recorrido circular de Tab/Shift+Tab; cierre seguro; envío React sin reset de entradas rechazadas. |
| Inventario móvil sin ficha/refresco | Ficha por ID, historial observado y corte de retiro; refrescar solicita sincronización. |
| Selección por categorías | Conserva animales fuera del filtro, cuenta por categoría y confirma los cinco animales de una venta mixta. |
| Mensajes y resultado | Etiquetas visibles, aria-invalid, foco del error y enlace al registro confirmado cuando existe una ruta. |
| Reversión entre cortes | Compensación física de compra/venta anulada; 300 kg de venta anulada producen 0 kg de crecimiento. |
| Promedios de compra como pesadas | Eventos estimados/colectivos conservan valor/fecha y quedan fuera de GDP; revisión administrativa con respaldo. |
| Pesaje vacío y captura perdida | Validación de cada peso antes del batch; cola no se limpia para lecturas desconocidas; exportación de recuperación. |
| Estado sanitario y retiro móvil | Sólo tareas pendientes; retiro confirmado sobre destinatarios fijos incluso tras traslado; aplicación sanitaria por comando. |
| Resumen financiero de 100 filas | Se elimina el límite y la tendencia ficticia; se identifica el resumen local filtrado y se muestra caja confirmada con su corte. |
| Supuestos de cría | Sin preñez/destete/peso predeterminados presentados como hechos; validación 0–100 y origen de parámetros. |
| Materia seca/precio faltante | Captura de kg MS al entregar; legado desconocido; costo no disponible si falta un precio. |
| Plan frente a real | Kg vivos/facturados, retorno vivo y precio pactado separados; venta por cabeza conserva unidad y faltantes permanecen desconocidos. |
| EV/valuación | Coeficiente ausente produce desconocido; cobertura de animales con peso y fuente del precio visibles. |
| Admisión | Nuevo perfil pendiente sin lectura empresarial; autorización/suspensión explícita y protección del último admin. |
| Traslado móvil | Origen y destino persistidos en animal_movements junto al animal y su evento; identificador de captura estable. |
| Columnas aditivas del servidor | El contrato de pull admite snapshots JSON de fórmulas, conservando IDs estrictos y valores finitos; no bloquea la sincronización al registrar una entrega nutricional. |
| Referencias móviles anteriores | Relaciones opcionales vacías se envían como NULL; el alta nueva sin lote conserva ausencia real. PENDING se interpreta como pendiente y se envía como PENDIENTE. |
| Envío/cola | Una sincronización por vez; escritura programa otro envío; persistencia antes de confirmar captura; respuesta perdida conserva clave. |
| Paginación | Cursor por ID único; más de 1000 filas con fechas empatadas, alta posterior al cursor y proveedor sin progreso. |
| Dependencias y pruebas nativas | React/renderer alineados, observables de WatermelonDB, parche JSX, CI móvil y repositorio real Loki en pruebas. |
| Error operativo móvil | Pantalla de recuperación y prueba de conexión muestran un mensaje seguro con referencia; red/SQL/credenciales no se imprimen en la interfaz. |
| Dosis e importes | Dosis numérica y decimal local validado; 12,50 conserva 12.50 y texto ambiguo es rechazado. |
| Código obsoleto/reglas | Retiro de caminos de vacunación libre y cálculos ficticios; módulos compartidos y AGENTS.md en raíz. |
| Cierre y documentación | Migraciones aditivas 63–82, ensayo protegido 62→82, registro de evidencia y pendientes. |

## Decisiones operativas utilizadas

Administración confirma dinero; Campo prepara comprobantes y registra hechos físicos/sanitarios;
Asesor autorizado consulta. Es el valor inicial aplicado para cerrar el plan, sujeto a validación
por el responsable. No se habilita caja al rol Campo por tener permiso para registrar una venta.

Los activos existentes usan valor de apertura y residual declarados, vida útil restante y primer mes.
La amortización es lineal por mes vencido; el último mes absorbe los centavos. Esta política es una
hipótesis de gestión interna. El alta patrimonial no crea un pago. No se incluye un circuito contable
completo de compras, bajas y revaluaciones de activos; sus comprobantes/pagos se documentan por separado.

Los análisis guardados conservan stock actual, documentos del período y precios disponibles.
La fecha del corte y el período consultado son conceptos distintos. Fuentes, método y supuestos son
manuales, trazables y exportables; no se afirma investigación automática ni recomendación comercial garantizada.

## Actualización de una base existente

1. Respaldar y ensayar una copia; ejecutar el diagnóstico de capacidades sin escritura.
2. El último diagnóstico compartido por el usuario carecía del contrato 60. No demuestra que 57–59 falten.
3. Si la base tiene 01–56 completas y ningún cambio posterior, aplicar 56→60; después 60→62 y 62→82.
4. Si tiene 01–60 completas, empezar por 60→62. Si tiene 01–62 completas, usar únicamente 62→82.
5. Si hay cambios parciales, los paquetes se detienen. Comparar funciones/columnas y completar sólo lo faltante sobre una copia; no forzar la guarda ni repetir paquetes completos.
6. Los pesos previos sin respaldo quedan pendientes de procedencia. IDs, valores y fechas se conservan. Revisar desde la ficha; no convertir todos a individuales automáticamente.
7. Desplegar el dashboard con 82 instalado; revisar perfiles existentes, autorizar cada teléfono y compilar la nueva app con SecureStore/Expo Crypto.
8. Mantener `GANPRO_ALLOW_LEGACY_SYNC=false`. Durante una transición excepcional, la clave compartida se habilita explícitamente y se retira al terminar; no atribuye un operador.
9. Probar stock, tratamientos, caja, deuda, corte y recuperación antes de usar el sistema como registro único.

El paquete 62→82 es transaccional y se detiene si detecta ausencia de la base o cambios 63+.
No migra una base con cualquiera de esos números instalados parcialmente.
Las migraciones no ejecutan seed/reset ni fusionan identidades duplicadas.

## Evidencia y aceptación pendiente

Verificación local de esta entrega (Node 24; CI configurado con Node 22):

| Comprobación | Resultado |
| --- | --- |
| Instalación móvil `npm ci` con parches | Aprobada, sin resolución permisiva de peers |
| Tipos/lint web y móvil | Aprobados, sin advertencias de lint |
| Unitarias dashboard | 98 aprobadas |
| PostgreSQL 16, RPC, RLS y dispositivos | 72 aprobadas; migraciones 01–82 sobre base vacía |
| Navegador con build de producción | 18 aprobadas; incluye 28 combinaciones de ruta/ancho a 360/390 px con texto ampliado |
| Jest móvil | 30 aprobadas; incluye registro atómico/reenvío en WatermelonDB/Loki |
| Bundles Expo Android/iOS | Exportados con la configuración y dependencias actuales |
| Actualizaciones 60→62 y 62→82 | Aprobadas con datos previos; base incompleta y repetición rechazadas |

Son 218 casos automatizados distintos, más los dos ensayos de actualización y las compilaciones.
La exportación de un bundle JavaScript/Hermes no es una compilación APK/IPA ni una prueba del teléfono.
El arnés local usa PostgreSQL/PostgREST reales, Auth/Storage de prueba y clima controlado.
WatermelonDB/Loki prueba batches e identidades; no reemplaza SQLite ni un lector físico.
No se dispuso de credenciales productivas Supabase/Vercel y no se ejecutó SQL allí.

Siguen abiertos la aprobación de saldos y usuarios reales, política de imputación/valuación,
recepción de emails y Storage reales, restauración de respaldo y jornada con el teléfono/lector.
La recuperación móvil conserva y exporta capturas en revisión; una captura conflictiva se concilia con
el administrador, sin sobrescribir automáticamente la venta realizada desde la web.
Los estudios climáticos conservan fuente y límites; NDVI, SIGSA oficial y conectores bancarios automáticos
siguen como ampliaciones del backlog, sin simular esas integraciones.

## Alcance que no se da por cerrado

El backlog completo no se marca como entregado por aprobar estos ensayos.
COM-02 conserva pendiente la liquidación con deducciones/retenciones compensadas: hoy la cotización,
desbaste, condiciones y obligación están conectados; los gastos comerciales se cargan como comprobantes
separados y no se descuentan automáticamente de un cobro. Una compensación sin movimiento de caja
necesita su contrato específico antes de habilitarse.
FIN-03 cubre financiación y activos de apertura; el ciclo completo de compras, bajas y revaluaciones
patrimoniales requiere otra entrega. Las versiones de preguntas tienen soporte de almacenamiento,
pero la pantalla actual crea/exporta cortes; no se presenta como un editor de investigaciones automático.
OPS-02/04 y la transición APP-04 requieren respaldo, datos reales y dispositivo para su aceptación.
