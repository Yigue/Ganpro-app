# Cierre del backlog funcional

Registro de implementación posterior al despliegue descrito en [16](16-despliegue-vercel.md).
El plan completo no se declara cerrado mientras existan condiciones de aceptación pendientes.
La información histórica sin respaldo permanece identificada; no se completa por inferencia.
La publicación y los pasos para aceptación están en [contrato 96](18-publicacion-y-adopcion.md).

## Cambios de esta entrega

| Área | Implementación | Validación y límite |
| --- | --- | --- |
| Comercial | Deducciones documentadas, compensación de comprobantes existentes, crédito fiscal retenido y aplicación a impuestos; reversión con historia. | Bruto, gasto, crédito, cancelación y efectivo separados; reenvío, concurrencia y rollback tardío probados. |
| Empresa | Compra capitalizada con obligación, revaluación prospectiva, venta/baja y resultado frente al valor de libro; correcciones y anulación de incorporación. | Sólo Administración. El capital no se vuelve gasto; pagos y cobros se registran/revierten explícitamente. |
| Presupuesto | Partidas mensuales por actividad/lote, versiones inmutables, real contra plan y registros sin presupuesto. | Mismas fuentes devengadas que el análisis económico; desglose de volumen/precio sólo con cantidades comparables. |
| Investigaciones | Revisión de método/conclusiones, conservación del corte o captura nueva, vínculos entre versiones. | Corte con datos, fuentes, pesos y contexto económico; se rechazan revisiones concurrentes de una misma versión. |
| Reproducción | Preñez adquirida sin servicio inventado, partos múltiples y crías sin caravana/peso obligatorio; destete individual y genealogía. | Comprados no mejoran indicadores propios; no hay parentescos circulares ni cierre de pérdida con crías activas. |
| Operación | Panel administrativo con capacidades, referencias confirmadas, teléfonos y cola paginada de diferencias históricas. | No expone tokens, payloads de recibos, SQL ni errores del proveedor. Las capturas offline sólo se conocen en el dispositivo. |
| Conciliación | Responsable y revisión versionada; origen de peso, descarte documentado de registro inválido, existencia inicial respaldada y destinatarios sanitarios. | No permite cerrar una diferencia que sigue presente. Respeta períodos cerrados y conserva valores/fechas/costos originales. |
| Stock | Filtro por grupo/lote y selección histórica explícita para revisar sanidad de animales vendidos o muertos. | Lote actual del filtro y pertenencia histórica no se presentan como equivalentes. |
| Correcciones físicas | Reversión administrativa de muerte, nacimiento, traslado y parto completo; estados, identidades y hechos originales conservados. | Bloquea hechos posteriores y períodos cerrados. Entre cortes descuenta ajustes respaldados; sin kilos/valor confirmados deja producción/margen pendientes. |

Las categorías comerciales COMISION, FLETE e IMPUESTO_VENTA forman parte de los costos
directos. Una retención recuperable es un crédito, no un gasto; su aplicación a un impuesto
cancela la obligación fiscal sin volver a descontar la venta ni producir un asiento de caja.
El CSV distingue cancelación total, compensación y cobros/pagos o saldo anterior declarado.

Los activos usan amortización mensual lineal, con ajuste de centavos en la última cuota.
Una revaluación cambia la política desde el primer día del mes elegido y conserva la anterior.
Una venta/baja detiene cuotas posteriores; sólo la ganancia/pérdida integra el resultado.
La reversión requiere el período original abierto y cobros previamente revertidos.
Es gestión interna; no constituye contabilidad fiscal ni emisión de comprobantes legales.

## Datos anteriores

La instalación puede fijar automáticamente un destinatario sanitario sólo cuando el registro
original identifica expresamente un animal, no hay receptores contradictorios y el conteo
es individual. Conserva fecha, retiro, dosis, responsable y costo; no consume insumos otra vez.
Las aplicaciones de lote/rodeo no se convierten automáticamente en destinatarios actuales.

Para el resto se habilita revisión respaldada. Un peso colectivo no se marca como individual
para completar indicadores. Un origen desconocido no se convierte en nacimiento/compra.
Una apertura de stock confirmada no genera caja ni una obligación financiera.
Los saldos iniciales, pagos anteriores y la fecha de adopción requieren respaldo del responsable.

## Verificación de la entrega 95–96

La evidencia vigente del contrato 97 y el piloto tablet está en [23](23-verificacion-web-y-piloto-tablet.md).

- 103 casos unitarios web, 101 PostgreSQL/RPC/RLS y 31 Jest móvil aprobados.
- 25 recorridos de navegador aprobados en conjunto, con build de producción y PostgreSQL real
  aislado; Auth/Storage de prueba y clima controlado. Incluyen 360/390 px con texto ampliado.
- Ensayo protegido 83→95: conserva tablas originales y prueba enlace histórico de cría y
  destinatario individual explícito; rechaza base incompleta y repetición.
- Ensayo protegido 95→96: conserva todas las filas/columnas anteriores y rechaza repetición.
- Restauración de 52 tablas reales en PostgreSQL 17 y actualización atómica 83→96 aprobadas.
  Guarda interna compara cada columna original; permite sólo avance del reloj y auditoría añadida.
  Libro, tesorería, manejo y panel administrativo respondieron sin escrituras de negocio.
- Compilación Next, tipos y lint web/móvil aprobados. Evidencia de publicación
  se completa en el registro de despliegue de esta entrega.
- APK Android ARM64 compilada en CI y verificada por checksum; instalación y uso real del
  teléfono siguen pendientes. Ver [piloto y aceptación](19-piloto-android.md).
- El motor WebGL se monta después de hidratar React; el recorrido de dibujo conserva dos
  recargas, cambio de capas y el control que rechaza errores del navegador.
- Benchmark: 10.000 animales y 10.000 comprobantes, cinco consultas por versión. Mediana SQL
  del libro de 5.864 ms antes y 189 ms después; máximos 6.600/221 ms, mismos 10.000 documentos.
  Incluye serialización/RPC local; no mide Next, navegador, WAN ni latencia productiva.

La agregación calcula pagos y compensaciones una vez por corte. Pruebas de saldo, centavos,
históricos, retenciones y reversión protegen la equivalencia. Los aportes/préstamos no aparecen
como cobros operativos, aunque integran el flujo real de caja.

## Condiciones que siguen abiertas

- Recorrido autenticado con el usuario productivo, email y archivos reales; no se envían mensajes
  ni se generan sesiones de otra persona para simular esa aceptación.
- Aceptación nativa: SQLite, teléfono y lector. La APK Android se compila en GitHub sin
  acceso a EAS; iOS y la firma de distribución definitiva requieren acceso del propietario.
  Ver [piloto Android](19-piloto-android.md) y su evidencia de compilación.
- Confirmación de saldos, pesos, orígenes y destinatarios históricos; calendario de adopción.
- Fuentes oficiales, mercado, bancos y satélite requieren proveedor, autorización, protocolo
  o calibración. Las importaciones manuales existentes no se presentan como conexiones oficiales.

Esta entrega conserva establecimiento compartido, roles admin/campo/asesor y protocolo móvil v3.
Las nuevas funciones pasan por comando, clave estable, recibo y auditoría; no hay efectos de
inventario o caja desde observadores. La aceptación de campo sigue siendo un paso distinto
de instalar SQL y publicar una página.

## Operación de las correcciones físicas

Desde la ficha, Administración selecciona el hecho original y explica su respaldo. Un parto
de Reproducción se corrige completo desde Gestión; no se anula una sola cría de un parto múltiple.
El servidor comprueba la versión del hecho y de cada animal, hechos posteriores y ambos períodos.
Una cría cargada por error queda DESCARTE; no se registra una muerte ficticia ni se reutiliza su ID.
Revertir un traslado conserva incluso un origen sin lote/potrero y no cambia cabezas consolidadas.

Los kilos y la valuación de la corrección son opcionales y deben estar respaldados. Restaurar
300 kg y ARS 600 entre dos cortes, con ese mismo ajuste documentado, produce 0 kg de crecimiento
y 0 de ganancia. La corrección no genera comprobantes ni caja y conserva su fecha de registro.
La mortandad excluye la muerte corregida sólo desde el corte que contiene esa corrección.

La base real conserva 361 aperturas, 686 pesos, 80 aplicaciones sanitarias y 309 comprobantes
pendientes de revisión; no son necesariamente registros inválidos. El panel permite asignarlos
y documentar su resolución. Los destinatarios no se reconstruyen con la composición actual del lote.

La revisión de seguridad de Supabase identifica RPC SECURITY DEFINER accesibles a usuarios
autenticados: son las entradas previstas, con rol/aprobación, search_path fijo y pruebas de permisos;
los helpers siguen privados. Recibos y relojes tienen RLS sin políticas de lectura intencionalmente.
Permanece la recomendación de [protección de contraseñas comprometidas](https://supabase.com/docs/guides/auth/password-security#password-strength-and-leaked-password-protection)
en Auth; no se cambió el plan ni la facturación para habilitar una prestación de la plataforma.
