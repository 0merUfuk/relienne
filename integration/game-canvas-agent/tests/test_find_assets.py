import hashlib
import importlib.util
import json
import tempfile
import unittest
from pathlib import Path

path = Path(__file__).resolve().parents[1] / 'find_assets.py'
spec = importlib.util.spec_from_file_location('find_assets', path)
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)


class SearchTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.game = Path(self.temp.name) / 'game-one'
        self.root = self.game / 'gen-contents'
        self.root.mkdir(parents=True)
        self.path = self.root / 'manifest.json'
        self.asset = self.root / 'bucket.png'
        self.asset.write_bytes(b'picture')
        self.data = {'game': 'game-one', 'last_updated': '2026-10-04', 'assets': [
            {'asset_id':'bucket-ref','file':'bucket.png','status':'reference','locked_reason':'Yellow bucket'},
            {'asset_id':'bucket-candidate','file':'missing.png','status':'candidate','locked_reason':'Bucket experiment'}]}
        self.save()

    def save(self): self.path.write_text(json.dumps(self.data))

    def test_real_metadata_and_missing_asset(self):
        result = module.find(self.game, 'bucket')
        self.assertEqual(result['game'], 'game-one')
        self.assertEqual(result['coverage'], 'partial')
        self.assertEqual([r['status'] for r in result['results']], ['reference','candidate'])
        self.assertEqual([r['file_available'] for r in result['results']], [True, False])
        self.assertIn('Canvas was not searched', result['warnings'][0])

    def test_limit_reports_truncation(self):
        result = module.find(self.game, 'bucket', 1)
        self.assertEqual(result['match_count'], 2)
        self.assertTrue(result['has_more'])
        self.assertEqual(len(result['results']), 1)

    def test_empty_match_is_partial_not_absence(self):
        result = module.find(self.game, 'washer')
        self.assertEqual(result['results'], [])
        self.assertEqual(result['coverage'], 'partial')

    def test_wrong_game_rejected(self):
        self.data['game'] = 'other-game'; self.save()
        with self.assertRaises(ValueError): module.find(self.game, 'bucket')

    def test_unsafe_path_never_exposed(self):
        self.data['assets'][0]['file'] = '../../secret-bucket'; self.save()
        result = module.find(self.game, 'bucket')
        self.assertIsNone(result['results'][0]['path'])
        self.assertTrue(any('unsafe' in w for w in result['warnings']))

    def test_no_writes(self):
        files = [self.path, self.asset]
        before = [hashlib.sha256(p.read_bytes()).hexdigest() for p in files]
        module.find(self.game, 'bucket')
        self.assertEqual(before, [hashlib.sha256(p.read_bytes()).hexdigest() for p in files])

    def test_bad_inputs_and_corruption(self):
        with self.assertRaises(ValueError): module.find(self.game, '')
        with self.assertRaises(ValueError): module.find(self.game, 'bucket', 21)
        self.path.write_text('{broken')
        with self.assertRaises(json.JSONDecodeError): module.find(self.game, 'bucket')
        self.path.write_text('[]')
        with self.assertRaises(ValueError): module.find(self.game, 'bucket')


if __name__ == '__main__': unittest.main()
