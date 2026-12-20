"""Exercise v3→v4 inside the actual Android SQLite adapter, with synthetic app data only."""
import json
import re
import sqlite3
import subprocess
import tempfile
from pathlib import Path
from device import PACKAGE, ARTIFACTS, adb, launch, tap, wait, evidence
from upgrade_fixtures import build_fixture


def upgrade_cases(blueprint_path):
    assert PACKAGE == 'com.ganpro.app.preview', 'Never clear a field application'
    blueprint = json.loads(Path(blueprint_path).read_text())
    adb('root')
    adb('wait-for-device')
    results = []
    with tempfile.TemporaryDirectory(prefix='upgrade_tests_', dir=ARTIFACTS) as temporary:
        folder = Path(temporary)
        for layout in ['canonical', 'legacy']:
            source = folder / (layout + '_source_tests.db')
            expected = build_fixture(blueprint, layout, source)
            adb('shell', 'am', 'force-stop', PACKAGE)
            assert 'Success' in adb('shell', 'pm', 'clear', PACKAGE)
            package_info = adb('shell', 'dumpsys', 'package', PACKAGE)
            uid = re.search(r'userId=(\d+)', package_info).group(1)
            destination = '/data/user/0/' + PACKAGE + '/watermelon.db'
            adb('push', str(source), '/data/local/tmp/ganpro_fixture_tests.db')
            adb('shell', 'cp', '/data/local/tmp/ganpro_fixture_tests.db', destination)
            adb('shell', 'chown', uid + ':' + uid, destination)
            adb('shell', 'chmod', '660', destination)
            adb('shell', 'restorecon', '-R', '/data/user/0/' + PACKAGE)
            launch()
            wait('Individual')
            tap('Inventario', contains=True)
            wait('1 animales activos')
            tap('UPG01')
            wait('pesaje 260.75', contains=True)
            tap('Cerrar ficha')
            tap('Ajustes', contains=True)
            wait('registros anteriores de nutrición requieren revisión', contains=True)
            evidence('upgrade-' + layout)
            adb('shell', 'am', 'force-stop', PACKAGE)
            copy = folder / (layout + '_native_tests.db')
            copy.write_bytes(adb('exec-out', 'cat', destination, binary=True))
            # Preserve WAL if Android has not checkpointed the just-closed app.
            for suffix in ['-wal', '-shm']:
                exists = subprocess.run(['adb', 'shell', 'test', '-f', destination + suffix], capture_output=True, timeout=15).returncode == 0
                if exists:
                    Path(str(copy) + suffix).write_bytes(adb('exec-out', 'cat', destination + suffix, binary=True))
            db = sqlite3.connect(copy)
            db.row_factory = sqlite3.Row
            assert db.execute('PRAGMA user_version').fetchone()[0] == 4
            for table in ['animals', 'eventos']:
                assert [dict(row) for row in db.execute(f'SELECT * FROM "{table}"')] == expected[table]
            assert [dict(row) for row in db.execute('SELECT * FROM raciones_archive_v3')] == expected['raciones']
            recipes = [dict(row) for row in db.execute('SELECT * FROM raciones')]
            assert len(recipes) == (1 if layout == 'canonical' else 0)
            if recipes:
                assert recipes[0]['id'] == 'old-recipe' and recipes[0]['nombre'] == 'Mezcla anterior'
                assert recipes[0]['_status'] == 'synced' and recipes[0]['created_at'] == 100
            assert db.execute("SELECT value FROM local_storage WHERE key='fixture-origin'").fetchone()[0] == 'preserve-original'
            db.close()
            results.append('native v3 ' + layout + '→v4 preserves stock, events, IDs and complete nutrition archive')
    return results
