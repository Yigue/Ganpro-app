"""Black-box Android UI helpers. Only synthetic pilot data; no production URL or credentials."""
import json
import os
import re
import subprocess
import time
import xml.etree.ElementTree as ET
from pathlib import Path

PACKAGE = 'com.ganpro.app.preview'
ARTIFACTS = Path('android-evidence')
ARTIFACTS.mkdir(exist_ok=True)


def adb(*args, binary=False):
    result = subprocess.run(['adb', *args], capture_output=True, timeout=35, check=True)
    return result.stdout if binary else result.stdout.decode('utf-8', errors='replace')


def snapshot():
    adb('shell', 'uiautomator', 'dump', '--compressed', '/sdcard/ganpro-ui.xml')
    return ET.fromstring(adb('shell', 'cat', '/sdcard/ganpro-ui.xml'))


def matching(root, label, contains=False):
    for node in root.iter('node'):
        values = [node.get('text', '').casefold(), node.get('content-desc', '').casefold()]
        expected = label.casefold()
        if any(expected in value if contains else expected == value for value in values):
            return node
    return None


def wait(label, contains=False, seconds=40):
    deadline = time.monotonic() + seconds
    while time.monotonic() < deadline:
        try:
            root = snapshot()
            node = matching(root, label, contains)
            if node is not None:
                return root, node
        except (subprocess.SubprocessError, ET.ParseError):
            pass
        time.sleep(0.5)
    raise AssertionError(f'Android UI did not show: {label}')


def tap(label, contains=False):
    # Android can keep the tab bar behind the IME; dismiss it like the system Back gesture.
    if label in ['Escanear', 'Inventario', 'Ajustes', 'Potreros', 'Sanidad', 'Dashboard', 'Finanzas']:
        hide_keyboard()
    root, node = wait(label, contains)
    parents = {child: parent for parent in root.iter() for child in parent}
    target = node
    while target.get('clickable') != 'true' and target in parents:
        target = parents[target]
    if target.get('clickable') != 'true':
        target = node
    numbers = list(map(int, re.findall(r'\d+', target.get('bounds', ''))))
    if len(numbers) != 4:
        raise AssertionError(f'No tappable bounds: {label}')
    left, top, right, bottom = numbers
    coordinates = [(left + right) // 2, (top + bottom) // 2]
    trace = ARTIFACTS / 'actions.jsonl'
    with trace.open('a') as output:
        output.write(json.dumps({'label': label, 'coordinates': coordinates}) + '\n')
    adb('shell', 'input', 'tap', *map(str, coordinates))
    time.sleep(0.4)


def type_text(text):
    # subprocess argv, not shell interpolation. Scenarios use only ASCII test values.
    adb('shell', 'input', 'text', text)


def scan(rfid):
    type_text(rfid)
    adb('shell', 'input', 'keyevent', 'KEYCODE_ENTER')


def launch():
    adb('shell', 'am', 'start', '-n', PACKAGE + '/.MainActivity')


def restart():
    adb('shell', 'am', 'force-stop', PACKAGE)
    launch()


def evidence(name):
    (ARTIFACTS / (name + '.png')).write_bytes(adb('exec-out', 'screencap', '-p', binary=True))
    (ARTIFACTS / (name + '.xml')).write_text(ET.tostring(snapshot(), encoding='unicode'))


def report(cases):
    (ARTIFACTS / 'result.json').write_text(json.dumps({
        'package': PACKAGE, 'apk_source_sha': os.environ.get('APK_SOURCE_SHA'),
        'harness_source_sha': os.environ.get('HARNESS_SOURCE_SHA'), 'source': 'synthetic offline Android UI', 'cases': cases,
        'physical_reader_verified': False, 'production_sync_verified': False,
    }, indent=2))


def reveal(label, contains=False):
    for _ in range(5):
        root = snapshot()
        node = matching(root, label, contains)
        if node is not None:
            return
        bounds = list(map(int, re.findall(r'\d+', root.find('node').get('bounds'))))
        left, top, right, bottom = bounds
        adb('shell', 'input', 'swipe', str((left + right) // 2), str(int(bottom * .82)),
            str((left + right) // 2), str(int(bottom * .38)), '450')
    raise AssertionError(f'Could not reveal: {label}')


def hide_keyboard():
    state = adb('shell', 'dumpsys', 'input_method')
    if 'mInputShown=true' in state or 'isInputViewShown=true' in state:
        adb('shell', 'input', 'keyevent', 'KEYCODE_BACK')
