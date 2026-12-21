"""Run against the release APK on a fresh API33 tablet emulator, using its real SQLite adapter."""
import sys
from activity import launch, restart, home_and_resume
from device import adb, evidence, report, scan, tap, type_text, wait, reveal, hide_keyboard

cases = []
try:
    adb('install', '-r', sys.argv[1])
    adb('shell', 'cmd', 'connectivity', 'airplane-mode', 'enable')
    adb('shell', 'svc', 'wifi', 'disable')
    adb('shell', 'svc', 'data', 'disable')
    assert adb('shell', 'settings', 'get', 'global', 'airplane_mode_on').strip() == '1'
    launch()
    wait('Individual')
    wait('Guardado local · Servidor sin configurar')
    cases.append('release startup in airplane mode without a configured server')

    # The mounted Scan tab must not steal the keyboard from Settings, including on resume.
    tap('Ajustes')
    tap('https://api.ganpro.com')
    type_text('https://invalid.example.test')
    home_and_resume()
    wait('https://invalid.example.test')
    type_text('/keyboard-draft')
    wait('https://invalid.example.test/keyboard-draft')
    cases.append('settings keeps input focus on navigation and foreground resume')
    # Leave an unsaved draft: no network request, credential or fictitious business operation.
    tap('Escanear')
    tap('Lote')
    tap('INICIAR TRABAJO EN MANGA')
    wait('Lector listo')
    scan('000012345678901')
    wait('Animal 000012345678901')
    wait('Lector listo')
    scan('000012345678902')
    wait('Animal 000012345678902')
    wait('Lector listo')
    scan('000012345678901')
    wait('2 animales')
    cases.append('HID Enter preserves leading zeros and deduplicates queue entries')
    restart()
    wait('Animal 000012345678901')
    wait('Animal 000012345678902')
    wait('2 animales')
    cases.append('offline queue survives force-stop and cold restart')
    evidence('recovered-queue')

    tap('Registrar 2 animales nuevos')
    tap('Seleccionar todos')
    tap('CONTINUAR CON 2 SELECCIONADOS →')
    tap('Vaca')
    wait('Sin lote')
    tap('REGISTRAR 2 ANIMALES')
    wait('Procesar lote de 2 animales')
    cases.append('bulk registration commits two animals and initial events to native SQLite without a lot')
    restart()
    wait('Procesar lote de 2 animales')
    tap('Inventario')
    wait('2 animales activos')
    tap('Sin caravana ·', contains=True)
    wait('RFID: 000012345678901')
    wait('alta inicial', contains=True)
    tap('Cerrar ficha')
    cases.append('registered inventory is observed after cold restart')
    evidence('persisted-inventory')
    tap('Escanear')
    tap('Individual')
    wait('Lector listo')
    scan('000012345678901')
    tap('Pesaje')
    tap('Ej: 320')
    type_text('250.5')
    wait('250.5')
    hide_keyboard()
    reveal('REGISTRAR EVENTO')
    evidence('weighing-before-save')
    tap('REGISTRAR EVENTO')
    wait('Lector listo')
    restart()
    tap('Inventario')
    wait('2 animales activos')
    tap('Sin caravana ·', contains=True)
    wait('pesaje 250.5', contains=True)
    wait('Peso de ficha (puede ser estimado): 250.5 kg')
    cases.append('individual weighing and animal weight persist together in native SQLite after restart')
    evidence('persisted-weighing')
    from upgrade_tablet import upgrade_cases
    cases.extend(upgrade_cases('pilot-artifact/sqlite-schema.json'))
    report(cases)
    print(f'PASS: {len(cases)} offline Android tablet scenarios')
except Exception:
    report(cases)
    try:
        from device import ARTIFACTS
        (ARTIFACTS / 'app-errors.txt').write_text(adb('logcat', '-d', '-v', 'brief', 'AndroidRuntime:E', 'ReactNativeJS:E', 'libc:F', '*:S'))
        evidence('failure')
    except Exception:
        pass
    raise
