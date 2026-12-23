# Desarrollo de Ganpro

Aplicar las reglas de openspec/rules/coding-standards.md y, para el dashboard,
dashboard/AGENTS.md y dashboard/docs/COMMANDS_AND_ERRORS.md.

Cada cambio de kilos, existencias, sanidad o dinero debe declarar su fuente,
unidad, fecha efectiva, destinatarios e impacto en los demás módulos.
Las escrituras críticas confirman una sola vez con recibo y auditoría.
Mantener la compatibilidad de datos v3 mediante migraciones aditivas y ensayos
de actualización que preserven identidades, historial y capturas pendientes.

Validar desde la entrada real del caso de uso con datos incorrectos, reenvíos
y conflictos. Una corrección de indicadores necesita un ejemplo numérico.
Una corrección de captura móvil necesita cubrir recuperación de la sesión.
Para formularios, verificar teclado y pantallas de 360 y 390 px.

Usar tipos explícitos y validación de datos externos. Mantener funciones de
negocio compartidas, módulos nuevos de hasta 150 líneas y JSX legible.
Registrar evidencia y condiciones pendientes en el documento de ejecución.
Los ensayos de base usan exclusivamente bases locales con sufijo _tests.

Cambios de dependencias nativas requieren `expo install --check`, tipos/lint/Jest,
`test:assets` y `test:templates`. Mantener los parches de Metro/Expo versionados y
probar prebuild; un bundle no acredita compilación Kotlin, SQLite ni lector real.
CI rechaza alertas altas/críticas en el árbol de producción (`npm audit --omit=dev`).
Registrar y evaluar también las alertas moderadas; no desactivar el control para publicar.

Los errores de validación móvil usan `NativeValidationError` con texto propio de
negocio. No envolver SQL/API en esa clase. Usar `nativeUserMessage` para mostrar
fallos operativos con referencia y `recordNativeFailure` para logs sin payload.
El lector sólo toma foco en la pantalla activa y fuera de formularios.
Cambios de SQLite deben ensayar instalación nueva y ambas variantes históricas
v3 de raciones; conservar archivo completo y estados pendientes para revisión.

Para formularios móviles de comandos aplicar `docs/NATIVE_COMMANDS_AND_ERRORS.md`:
identidad/fecha estables, bloqueo inmediato de doble confirmación y destinatarios explícitos.
