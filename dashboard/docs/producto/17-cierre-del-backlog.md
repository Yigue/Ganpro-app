# Cierre del backlog funcional

Registro de implementación posterior al despliegue descrito en [16](16-despliegue-vercel.md).
El plan completo no se declara cerrado mientras existan condiciones de aceptación pendientes.
La información histórica sin respaldo permanece identificada; no se completa por inferencia.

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

## Verificación en curso

- 101 casos unitarios web y 93 PostgreSQL/RPC/RLS aprobados en la base local aislada.
- Ensayo protegido 83→95: conserva tablas originales y prueba enlace histórico de cría y
  destinatario individual explícito; rechaza base incompleta y repetición.
- Cinco recorridos nuevos de navegador aprobados individualmente. La ejecución conjunta
  detectó una prueba antigua que suponía tres terneras en todo el campo; se está aislando por lote.
- Compilación Next, tipos y lint aprobados en los incrementos verificados; repetir con el cierre.
- Benchmark: 10.000 animales y 10.000 comprobantes, cinco consultas por versión. Mediana SQL
  del libro de 5.864 ms antes y 189 ms después; máximos 6.600/221 ms, mismos 10.000 documentos.
  Incluye serialización/RPC local; no mide Next, navegador, WAN ni latencia productiva.

La agregación calcula pagos y compensaciones una vez por corte. Pruebas de saldo, centavos,
históricos, retenciones y reversión protegen la equivalencia. Los aportes/préstamos no aparecen
como cobros operativos, aunque integran el flujo real de caja.

## Condiciones que siguen abiertas

- Completar y verificar correcciones físicas de nacimiento/muerte/traslado y su efecto entre cortes.
- Recorrido autenticado con el usuario productivo, email y archivos reales; no se envían mensajes
  ni se generan sesiones de otra persona para simular esa aceptación.
- Compilación nativa con acceso seguro a Expo/EAS y prueba de SQLite, teléfono y lector.
  La configuración preview usa la instalación normal, sin ignorar conflictos de dependencias.
- Confirmación de saldos, pesos, orígenes y destinatarios históricos; calendario de adopción.
- Fuentes oficiales, mercado, bancos y satélite requieren proveedor, autorización, protocolo
  o calibración. Las importaciones manuales existentes no se presentan como conexiones oficiales.

Esta entrega conserva establecimiento compartido, roles admin/campo/asesor y protocolo móvil v3.
Las nuevas funciones pasan por comando, clave estable, recibo y auditoría; no hay efectos de
inventario o caja desde observadores. La aceptación de campo sigue siendo un paso distinto
de instalar SQL y publicar una página.
