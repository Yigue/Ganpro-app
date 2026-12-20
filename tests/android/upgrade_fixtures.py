"""Synthetic SQLite fixtures for both v3 layouts. Never opens an existing user database."""
import json
import sqlite3
from pathlib import Path


def build_fixture(blueprint, layout, path):
    assert path.name.endswith('_tests.db') and not path.exists()
    db = sqlite3.connect(path)
    db.row_factory = sqlite3.Row
    db.executescript(blueprint['sql'])
    db.execute('PRAGMA user_version=3')
    if layout == 'legacy':
        db.execute('DROP TABLE raciones')
        db.execute('CREATE TABLE raciones (id PRIMARY KEY,_changed,_status,lote_id,suplemento_id,kg_dia_animal,fecha_inicio,fecha_fin,notas,activa,created_at,updated_at)')
        db.execute("INSERT INTO raciones VALUES ('legacy-plan','kg_dia_animal','created','lot','supply',1.5,100,NULL,'Captura sin conexión',1,100,200)")
    else:
        db.execute("ALTER TABLE raciones DROP COLUMN formula_version")
        db.execute("INSERT INTO raciones (id,_changed,_status,nombre,descripcion,activa,created_at,updated_at) VALUES ('old-recipe','','synced','Mezcla anterior','Fórmula anterior',1,100,200)")
        db.execute("INSERT INTO raciones (id,_changed,_status,nombre,descripcion,activa,created_at,updated_at) VALUES ('pending-recipe','nombre','created','Sin confirmar','Pendiente',1,100,200)")

    def insert(table, values):
        defaults = {key: None if col.get('isOptional') else '' if col['type'] == 'string' else 0
                    for key, col in blueprint['tables'][table]['columns'].items()}
        defaults.update({'id': '', '_status': 'synced', '_changed': ''})
        defaults.update(values)
        columns = ','.join('"' + key + '"' for key in defaults)
        db.execute(f'INSERT INTO "{table}" ({columns}) VALUES ({",".join("?" for _ in defaults)})', list(defaults.values()))
    insert('animals', {'id': 'upgrade-animal', 'id_caravana': 'UPG01', 'rfid': '000099999999999', 'estado': 'ACTIVO', 'sexo': 'H', 'categoria': 'Vaca', 'peso_actual': 260.75})
    insert('eventos', {'id': 'old-weight', 'animal_id': 'upgrade-animal', 'tipo': 'PESAJE', 'valor': 260.75, 'timestamp': 1700000000000, 'notas': 'Captura anterior conservada'})
    db.execute("INSERT INTO local_storage VALUES ('fixture-origin','preserve-original')")
    db.commit()
    expected = {name: [dict(row) for row in db.execute(f'SELECT * FROM "{name}"')]
                for name in ['raciones', 'animals', 'eventos']}
    db.close()
    return expected


def rehearse(blueprint, folder):
    cases = []
    for layout in ['canonical', 'legacy']:
        path = folder / (layout + '_tests.db')
        expected = build_fixture(blueprint, layout, path)
        db = sqlite3.connect(path)
        db.row_factory = sqlite3.Row
        db.executescript('BEGIN;' + blueprint['migration'] + 'COMMIT;')
        assert [dict(row) for row in db.execute('SELECT * FROM raciones_archive_v3')] == expected['raciones']
        assert [dict(row) for row in db.execute('SELECT * FROM animals')] == expected['animals']
        assert [dict(row) for row in db.execute('SELECT * FROM eventos')] == expected['eventos']
        db.close()
        failed = folder / (layout + '_rollback_tests.db')
        original = build_fixture(blueprint, layout, failed)
        db = sqlite3.connect(failed)
        db.row_factory = sqlite3.Row
        try:
            db.executescript('BEGIN;' + blueprint['migration'] + 'INSERT INTO missing_test_table VALUES (1);COMMIT;')
            raise AssertionError('Expected the synthetic late failure')
        except sqlite3.OperationalError:
            db.rollback()
        assert [dict(row) for row in db.execute('SELECT * FROM raciones')] == original['raciones']
        assert not db.execute("SELECT name FROM sqlite_master WHERE name='raciones_archive_v3'").fetchall()
        db.close()
        cases.append(layout + ': preservation and late-failure rollback')
    return cases


if __name__ == '__main__':
    import sys
    import tempfile
    blueprint = json.loads(Path(sys.argv[1]).read_text())
    with tempfile.TemporaryDirectory(prefix='ganpro_sqlite_tests_', dir=Path(sys.argv[1]).parent) as temporary:
        print(json.dumps(rehearse(blueprint, Path(temporary))))
