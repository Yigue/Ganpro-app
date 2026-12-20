"""Run against the release APK on a fresh API33 tablet emulator, using its real SQLite adapter."""
import sys
from device import adb, evidence, launch, report, restart, scan, tap, type_text, wait

cases = []
try:
    adb('install', '-r', sys.argv[1])
    adb('shell', 'svc', 'wifi', 'disable')
    adb('shell', 'svc', 'data', 'disable')
    launch()
    wait('Individual')
    wait('Sin conexión')
    cases.append('release startup without network or configured server')

    # The mounted Scan tab must not steal the keyboard from Settings, including on resume.
    tap('Ajustes', contains=True)
    tap('https://api.ganpro.com')
    type_text('https://invalid.example.test')
    adb('shell', 'input', 'keyevent', 'KEYCODE_HOME')
    launch()
    wait('https://invalid.example.test')
    type_text('/keyboard-draft')
    wait('https://invalid.example.test/keyboard-draft')
    cases.append('settings keeps input focus on navigation and foreground resume')
    # Leave an unsaved draft: no network request, credential or fictitious business operation.
    tap('Escanear', contains=True)
    tap('Lote')
    tap('INICIAR TRABAJO EN MANGA')
    scan('000012345678901')
    wait('Animal 000012345678901')
    scan('000012345678902')
    wait('Animal 000012345678902')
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
    tap('Inventario', contains=True)
    wait('Vaca', contains=True)
    cases.append('registered inventory is observed after cold restart')
    evidence('persisted-inventory')
    report(cases)
    print(f'PASS: {len(cases)} offline Android tablet scenarios')
except Exception:
    report(cases)
    try:
        evidence('failure')
    except Exception:
        pass
    raise
