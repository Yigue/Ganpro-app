import tempfile
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path
from unittest.mock import Mock
from system_dialog import dismiss_launcher_dialog


def dialog(title):
    root = ET.Element('hierarchy')
    ET.SubElement(root, 'node', {'resource-id': 'android:id/alertTitle', 'package': 'android', 'text': title})
    ET.SubElement(root, 'node', {'resource-id': 'android:id/aerr_close', 'bounds': '[0,10][100,50]'})
    return root


class SystemDialogTest(unittest.TestCase):
    def test_preserves_evidence_before_closing_only_the_launcher(self):
        adb = Mock(return_value=b'synthetic-screen')
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder)
            self.assertTrue(dismiss_launcher_dialog(dialog("Pixel Launcher isn't responding"), adb, path))
            self.assertEqual(len(list(path.glob('*.xml'))), 1)
            self.assertEqual(len(list(path.glob('*.png'))), 1)
            adb.assert_called_with('shell', 'input', 'tap', '50', '30')

    def test_does_not_dismiss_ganpro_or_other_app_errors(self):
        adb = Mock()
        with tempfile.TemporaryDirectory() as folder:
            for title in ["Ganpro Prueba isn't responding", "Ganpro Prueba keeps stopping", "Chrome isn't responding"]:
                self.assertFalse(dismiss_launcher_dialog(dialog(title), adb, Path(folder)))
            adb.assert_not_called()


if __name__ == '__main__':
    unittest.main()
