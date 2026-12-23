# Nutrición conectada y compatibilidad del piloto

El contrato 97 de Supabase se aplicó el 20/12/2026 como
`ganpro_v1_upgrade_97_nutrition_formula_guard`, después de respaldar/restaurar una
copia de las 52 tablas de aplicación y ensayar la actualización. Se verificó que
las 52 tablas productivas conservan todos los registros y valores anteriores.
No se crearon operaciones, fórmulas, cobros, usuarios ni dispositivos ficticios.

## Fórmula al momento de la captura

Cada modificación de ingredientes incrementa `raciones.formula_version`. La entrega
web y la captura móvil envían esa versión. Si otra persona reformula antes de
confirmar, el servidor devuelve conflicto sin descontar insumos ni crear costo.
No permite resetear la revisión directamente. Los helpers siguen privados.

Una respuesta perdida conserva su clave: reenviar una entrega ya confirmada devuelve
el mismo recibo aunque después se reformule. Diez kg de fórmula con 90 % de MS y
costo unitario ARS 1 conservan 9 kg de MS y ARS 10; no consumen otros diez kg.
En navegador se verificó una entrega de 1,5 kg con 80 % de MS y ARS 2/kg: 1,2 kg de
MS y ARS 3. Fuente: fórmula/insumo declarados; fecha efectiva de operación; destino:
lote y potrero con hacienda. No mueve cabezas ni crea caja. El consumo y costo
quedan confirmados juntos y no se recalculan por una edición posterior.

La selección web conserva la revisión mostrada; un refresco no autoriza
silenciosamente una fórmula distinta. El formulario permite fracciones de kg.
La pantalla móvil distingue una captura pendiente de un consumo confirmado.

## SQLite móvil

Ver [tablet y lector HID](21-tablet-y-lector-hid.md). La versión local 4 repara las
dos variantes de raciones v3 conservando la tabla original completa, una copia
para compartir y la necesidad de revisión de los planes antiguos. Preserva
animales, historial, IDs, capturas y el protocolo de intercambio de los clientes v3.
Las fórmulas no se confunden con un plan por cabeza y día ni con una entrega real.
El servidor solicita/valida los mismos comandos; no se habilitó sync legado.

## Evidencia

- PostgreSQL/RPC/RLS: 104 casos aprobados, incluidos conflicto de fórmula, recibo
  recuperado y permisos. Ensayo 96→97 conserva columnas/filas originales, rechaza
  repetición y revierte una falla tardía.
- Copia real: 52 tablas restauradas en PostgreSQL 17 y actualizadas sin diferencias
  en las columnas anteriores. La misma comprobación aprobó después de aplicar en Supabase.
- Base productiva: 361 animales y 309 comprobantes; 0 tablas públicas sin RLS y 0
  RPC ganpro_ ejecutables por anónimo. Cero asientos de caja no demuestra saldo real cero.
- Advisors: permanecen 3 avisos informativos de tablas internas con RLS sin lectura,
  12 gateways SECURITY DEFINER previstos y la recomendación de protección de
  contraseñas comprometidas de Auth. No se cambió facturación ni se abrieron helpers.
- Tipos, lint y build web aprobados; 105 unitarias y 26 recorridos de navegador
  aprobados, incluidas entrega fraccionada/conflicto y pantallas de 360/390 px.
  El piloto Android se registra al finalizar.

El respaldo privado incluye esquema/datos de aplicación y referencias de Auth;
no contiene contraseñas/sesiones ni los binarios de Storage. Sigue pendiente
aceptar los datos históricos, saldos y jornada física con Lenovo Tab P12/lector.

## Recarga del mapa

El ensayo de navegador detectó una recuperación intermitente de hidratación al
recargar el mapa. Ahora el servidor y la primera pasada del cliente muestran el
mismo marcador de carga; WebGL se monta después sobre un nodo nuevo. La señal de
vista preparada espera al encuadre inicial y a la capa de potreros cargada.

El ensayo enfocado en Node 22 aprobó dibujo, guardado, recargas repetidas, selección de
ficha, cambio de capas, exportación y ausencia de errores de página. La geometría,
los IDs y los cálculos de superficie no cambiaron. La validación completa aprobó en [CI Dashboard](https://github.com/Yigue/Ganpro-app/actions/runs/50902796915); ver [publicación vigente](23-verificacion-web-y-piloto-tablet.md).


La revisión prolongada posterior detectó otra recuperación intermitente en el
contenedor de la página, aunque el caso corto aprobara. La actualización del
renderer y las verificaciones de doce/cien recargas están en
[render web y aceptación](24-render-web-y-aceptacion.md). El contrato nutricional
y la información guardada no cambian por actualizar el framework.
