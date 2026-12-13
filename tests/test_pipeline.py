import json
import unittest
from pathlib import Path


class PipelineTests(unittest.TestCase):
    def setUp(self):
        self.items = {}
        for path in Path('synapse').glob('*/*.json'):
            item = json.loads(path.read_text())
            self.assertEqual(item['name'], path.stem)
            self.items[path.stem] = item['properties']
        self.steps = self.items['load_accounts']['activities']

    def test_connections(self):
        def walk(node):
            if isinstance(node, dict):
                if 'referenceName' in node:
                    self.assertIn(node['referenceName'], self.items)
                for child in node.values():
                    walk(child)
            elif isinstance(node, list):
                for child in node:
                    walk(child)
        walk(self.items)

    def test_control_flow(self):
        gate = self.steps[-1]['typeProperties']
        self.assertIn('greater(length', gate['expression']['value'])
        self.assertIn('exists', self.steps[1]['typeProperties']['items']['value'])
        chain = gate['ifTrueActivities']
        self.assertEqual([s['name'] for s in chain], ['ReadModel','CheckModel','Stage','Apply'])
        for sequence in [self.steps, chain]:
            for prev, current in zip(sequence, sequence[1:]):
                self.assertEqual(current['dependsOn'], [
                    {'activity':prev['name'],'dependencyConditions':['Succeeded']}])
        for step in chain[-2:]:
            self.assertIn('pipeline().RunId', json.dumps(step))

    def test_sql_contract(self):
        sql = Path('sql/azure_sql/setup.sql').read_text()
        for step in self.steps[-1]['typeProperties']['ifTrueActivities']:
            if step['type'] == 'SqlServerStoredProcedure':
                self.assertIn('CREATE PROCEDURE ' + step['typeProperties']['storedProcedureName'], sql)
