# Actualización real de Supabase

Aplicada el 18/12/2026 a Ganpro-app, mediante la conexión autorizada del propietario.
Los detalles del proyecto y los conteos reales se conservan en el respaldo operativo privado.
El proyecto estaba inactivo; fue reactivado en su plan gratuito. No se creó otra base remota ni se cambió el plan.

## Estado y ejecución

El diagnóstico confirmó el esquema anterior a 57, sin registro de migraciones administradas,
compatible con el SQL anterior ejecutado manualmente. Faltaban contratos 60, 62 y 82.
Se respaldaron privadamente esquema, permisos y filas de las 46 tablas públicas de la aplicación.
No se incluyeron en Git datos ganaderos, emails, credenciales ni la copia de ensayo.
El respaldo de aplicación no equivale a un respaldo integral de Auth y archivos de Storage.

Se reconstruyó una copia aislada en PostgreSQL 17 con los datos y permisos reales.
Los paquetes 56→60, 60→62, 62→82 y la corrección 83 pasaron sobre esa copia.
La ejecución real agrupó 57–83 en una sola transacción con bloqueo y comprobaciones
antes/después de identidades, conteos y campos originales, usando tablas temporales privadas.
Las variaciones previstas son la procedencia/tipo de los pesos, sus marcas de actualización,
la auditoría añadida y el reloj de sincronización. Los valores y fechas efectivas se conservan.

SQL de ejecución: SHA256 `6468c069d58ca1415242e00b515cf52e328733e3f7ac531b9a4116cb27f48e47`.
Registro Supabase: `20261218015821_ganpro_v1_upgrade_57_83`.
No volver a ejecutar paquetes de actualización anteriores sobre este proyecto.
El contrato de negocio sigue informando versión 82; la corrección operativa/permisos es 83.

| Comprobación | Resultado |
| --- | --- |
| Fichas, cabezas, eventos y comprobantes | Conteos e identidades conservados |
| Campos originales de negocio | Verificados por checksum dentro de la transacción |
| Caja | Sin cobros ni pagos generados por la actualización |
| RPC ganpro_ ejecutables por anon | 0 |
| Funciones ganpro_ sin search_path fijo | 0 |

Las lecturas de stock, libro, tesorería y gestión se ejecutaron con el rol autenticado
del administrador existente en una transacción de sólo lectura. Todos los contratos respondieron.
No se crearon ventas, pagos, tratamientos ni dispositivos ficticios en el proyecto real.

## Corrección de compatibilidad 83

La instalación real confirmó pgcrypto en extensions y permisos directos sobre funciones.
Eso hacía fallar la autorización de teléfonos y dejaba helpers disponibles como RPC independientes.
83 fija la búsqueda de funciones y revoca también los permisos directos de anon, authenticated
y service_role. Devuelve exclusivamente los RPC previstos a cada rol.
No concede a clientes el intercambio de dispositivos reservado al servidor.

Las pruebas de base pasan 75 casos en PostgreSQL 17. La suite incluye instalación con defaults
Supabase, pgcrypto trasladado a extensions, roles, concurrencia y recibos. La copia real preservó
las filas originales de las 46 tablas, además de los campos de negocio y sus identidades.

## Datos que requieren conciliación

- Registros de peso anteriores conservan valor y fecha, con procedencia pendiente. Confirmar cuáles fueron pesadas individuales antes de utilizarlos como GDP; no se asumió que fueran mediciones.
- Fichas anteriores carecen de evento de alta/compra/nacimiento reconocido. No se inventó una compra o un nacimiento para completar el origen.
- Aplicaciones sanitarias anteriores no tienen destinatarios fijados. Revisar su pertenencia histórica antes de atribuir retiros/costos con precisión individual.
- Los comprobantes anteriores y sus saldos requieren revisión de adopción; la migración no generó cobros ni pagos.

No se detectaron visuales reservadas/RFID duplicados, referencias huérfanas, contradicciones
categoría-sexo, pesos actuales inválidos ni sobrepagos en el diagnóstico previo.

## Controles y pasos siguientes

Se eliminaron los avisos de ejecución anónima y búsqueda mutable de las funciones de Ganpro.
Permanecen RPC autenticados SECURITY DEFINER intencionales, con rol validado; no son helpers abiertos.
También quedan avisos de evaluación de RLS y políticas permisivas múltiples para optimización.
La protección de contraseñas filtradas está desactivada en Auth; revisar su disponibilidad/configuración:
[protección de contraseñas](https://supabase.com/docs/guides/auth/password-security#password-strength-and-leaked-password-protection).

El despliegue web posterior y sus verificaciones están registrados en
[despliegue real en Vercel](16-despliegue-vercel.md). La compilación APK/IPA y la jornada
con teléfono/lector siguen pendientes; no se accedió a Expo/EAS desde esta ejecución.
