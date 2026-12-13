"""Offline reference for the sample account contract."""
import csv
import json
import sqlite3
from pathlib import Path
from uuid import UUID

FIELDS = [('Id', 'guid'), ('name', 'string'), ('versionnumber', 'int64'), ('IsDelete', 'boolean')]


def batches(root=Path('samples')):
    for folder in sorted(root.glob('*/')):
        files = sorted(folder.glob('account/*.csv'))
        if not files:
            continue
        entities = json.loads((folder / 'model.json').read_text())['entities']
        accounts = [e['attributes'] for e in entities if e['name'] == 'account']
        if len(accounts) != 1 or [(a['name'], a['dataType']) for a in accounts[0]] != FIELDS:
            raise ValueError('Unexpected account schema')
        rows = []
        for path in files:
            with path.open(newline='', encoding='utf-8-sig') as source:
                rows.extend(csv.reader(source, strict=True))
        yield folder.name, rows


class Warehouse:
    def __init__(self):
        self.db = sqlite3.connect(':memory:')
        self.db.executescript("""
            CREATE TABLE state(id TEXT PRIMARY KEY, name TEXT, version INTEGER, deleted INTEGER);
            CREATE TABLE completed(batch TEXT PRIMARY KEY);
        """)

    def current(self):
        return self.db.execute('SELECT id,name,version FROM state WHERE deleted=0 ORDER BY id').fetchall()

    def count(self):
        return self.db.execute('SELECT count(*) FROM completed').fetchone()[0]

    def load(self, batch, rows):
        if not rows or self.db.execute('SELECT 1 FROM completed WHERE batch=?', (batch,)).fetchone():
            return
        with self.db:
            seen = {}
            for key, name, raw, flag in rows:
                if str(UUID(key)) != key.lower() or flag.lower() not in ('true', 'false', ''):
                    raise ValueError('Invalid account or deletion flag')
                key, version, deleted = key.lower(), int(raw), flag.lower() == 'true'
                if not 0 <= version < 2**63 or (not deleted and not name.strip()) or len(name) > 160:
                    raise ValueError('Invalid version or name')
                value = (None if deleted else name, deleted)
                if seen.setdefault((key, version), value) != value:
                    raise ValueError('Conflicting changes')
                old = self.db.execute('SELECT name,deleted,version FROM state WHERE id=?', (key,)).fetchone()
                if old and old[2] == version and old[:2] != value:
                    raise ValueError('Conflicting version')
            for (key, version), (name, deleted) in seen.items():
                current = self.db.execute('SELECT version FROM state WHERE id=?', (key,)).fetchone()
                if not current or current[0] < version:
                    self.db.execute('INSERT OR REPLACE INTO state VALUES (?,?,?,?)',
                                    (key, name, version, deleted))
            self.db.execute('INSERT INTO completed VALUES (?)', (batch,))


if __name__ == '__main__':
    warehouse = Warehouse()
    for batch, rows in batches():
        warehouse.load(batch, rows)
        print(batch, *warehouse.current(), sep='\n  ')
