import csv
import unittest
from pathlib import Path
from demo import Warehouse, batches

class AccountTests(unittest.TestCase):
    def setUp(self):
        self.db = Warehouse()
        self.first, self.second = list(batches())
        self.db.load(*self.first)

    def test_snapshot_and_changes(self):
        self.assertEqual([r[1] for r in self.db.current()], ['Aster', 'Birch'])
        self.db.load(*self.second)
        with Path('samples/expected.csv').open() as f:
            self.assertEqual(self.db.current(), [(k,n,int(v)) for k,n,v in csv.reader(f)])

    def test_replay_and_late_snapshot(self):
        self.db.load(*self.second)
        before = self.db.current()
        self.db.load(*self.second)
        self.db.load('late', self.first[1])
        self.assertEqual(self.db.current(), before)
        self.assertEqual(self.db.count(), 3)

    def test_empty(self):
        self.db.load('empty', [])
        self.assertEqual(self.db.count(), 1)

    def test_bad_batch_rolls_back_then_retries(self):
        before = self.db.current()
        with self.assertRaises(ValueError):
            self.db.load('retry', self.second[1] + [('invalid', '', '1', 'true')])
        self.assertEqual(self.db.current(), before)
        self.assertEqual(self.db.count(), 1)
        self.db.load('retry', self.second[1])
        self.assertEqual(self.db.count(), 2)

    def test_conflicting_version(self):
        key, _, version, flag = self.first[1][0]
        with self.assertRaises(ValueError):
            self.db.load('conflict', [(key, 'Changed', version, flag)])

    def test_conflict_with_saved_version_after_newer_change(self):
        key, _, version, flag = self.first[1][0]
        with self.assertRaises(ValueError):
            self.db.load('mixed', [self.second[1][0], (key, 'Changed', version, flag)])

    def test_reverse_order_and_duplicate(self):
        self.db.load('mixed', self.second[1] + self.first[1] + self.second[1])
        self.assertEqual([r[1] for r in self.db.current()], ['Aster, Ltd', 'Cedar'])

    def test_schema_drift(self):
        from tempfile import TemporaryDirectory
        with TemporaryDirectory() as root:
            folder = Path(root) / 'batch'
            (folder / 'account').mkdir(parents=True)
            (folder / 'account/part.csv').touch()
            (folder / 'model.json').write_text('{"entities":[]}')
            with self.assertRaises(ValueError):
                list(batches(Path(root)))
