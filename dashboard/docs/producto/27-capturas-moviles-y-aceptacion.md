# Capturas móviles y cierre de la revisión — 23/12/2026

Actualiza la evidencia móvil de [23](23-verificacion-web-y-piloto-tablet.md),
[25](25-tacto-movil-y-cierre-pendiente.md) y [26](26-tratamientos-y-reintentos.md).
La aceptación real y los conectores externos conservan sus condiciones pendientes.

## Correcciones de esta revisión

- Tacto exige resultado y vientre activo; guarda observación con identidad estable sin
  decidir descarte ni cambiar categoría, existencia o peso. El ciclo oficial se diagnostica
  desde Reproducción del dashboard; la app no adivina servicio/ciclo.
- Sanidad individual invalida búsquedas anteriores, conserva dosis desconocida cuando es
  opcional y exige cantidad/unidad/partida válida para un medicamento. No asigna dosis 1.
- Sanidad masiva valida selección sin repetidos, dosis individual y consumo total de la
  partida. Dos animales a 6 ml requieren 12 ml; una partida con 10 ml no alcanza. La cantidad
  enviada sigue siendo por animal; el servidor congela destinatarios, retiro, costo y consumo.
- La finalización de la cola masiva se limita a los IDs efectivamente capturados. Una
  consulta de identidad resuelta después no marca como aplicado un animal ajeno al hecho.
- Comprobantes y entregas nutricionales conservan clave/fecha al reintentar y bloquean
  doble confirmación antes del siguiente render. La cola mantiene un recibo y rechaza
  contenido diferente con la misma identidad. Captura pendiente no significa cobro o consumo.
- Los importes de comprobantes conservan hasta dos decimales declarados, sin redondear una
  precisión extra. `12,50` conserva `12.50`; `0,01` conserva `0.01`; `2.675` requiere corrección.
- Formularios de sanidad, alimento, comprobantes y precios tienen altura fija, scroll y
  teclado utilizables. El campo de precio usa un componente estable: escribir no lo remonta
  ni pierde foco en cada dígito. Su fuente sigue siendo MANUAL, no un proveedor automático.
- Se separan formularios, hooks y vistas. Las reglas y el ejemplo para colaboradores están
  en `docs/NATIVE_COMMANDS_AND_ERRORS.md`. No se agregan dependencias ni una migración.

## Verificación de código

**94 Jest aprobadas**, 25 suites; tipos y lint sin errores/advertencias. Se conservan
las revisiones SDK/assets/plantillas. **107 pruebas PostgreSQL** aprobadas en 22 archivos,
con contrato 97 y base local aislada: incluyen observación v3 sin cambios al stock/ciclo,
comando sanitario con retiro/costo/inventario y dosis opcional desconocida. El ejemplo de
2,5 ml conserva ARS 25 de costo y deja 7,5 ml / ARS 75; no crea asiento de caja.

El arnés del APK incorpora tacto vacío, formulario sanitario y formularios financieros con
teclado/precio manual persistido, además de las lecturas, pesaje e instalación/actualización
SQLite anteriores. Compilación y ejecución nativa se registran al terminar CI; no se acredita
el equipo físico, una conexión productiva ni la aceptación del establecimiento por este texto.

## Qué requiere evidencia externa

Jornada con Lenovo Tab P12 y lector HID/Enter, confirmación de un hecho real con su único
recibo y conciliación de históricos/saldos con respaldos. También resta acreditar recuperación
integral de Auth/Storage/dispositivo. No se inventan animales, destinatarios, pagos ni saldos
para cerrar el plan. El flujo móvil de selección oficial del ciclo y los conectores de bancos,
mercado, SIGSA o satélite son capacidades adicionales con sus requisitos documentados.
