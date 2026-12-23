"""Record and dismiss only the disposable emulator launcher's ANR, never an app ANR."""
import re
import xml.etree.ElementTree as ET


def dismiss_launcher_dialog(root, adb, artifacts):
    title = next((node for node in root.iter('node')
                  if node.get('resource-id') == 'android:id/alertTitle'
                  and node.get('package') == 'android'), None)
    if title is None or title.get('text') != "Pixel Launcher isn't responding":
        return False
    close = next((node for node in root.iter('node')
                  if node.get('resource-id') == 'android:id/aerr_close'), None)
    assert close is not None, 'Launcher ANR has no explicit Close app control'
    bounds = list(map(int, re.findall(r'\d+', close.get('bounds', ''))))
    assert len(bounds) == 4, 'Launcher control has no bounds'
    prefix = 'launcher-anr-' + str(len(list(artifacts.glob('launcher-anr-*.xml'))))
    (artifacts / (prefix + '.xml')).write_text(ET.tostring(root, encoding='unicode'))
    (artifacts / (prefix + '.png')).write_bytes(adb('exec-out', 'screencap', '-p', binary=True))
    left, top, right, bottom = bounds
    adb('shell', 'input', 'tap', str((left + right) // 2), str((top + bottom) // 2))
    return True
