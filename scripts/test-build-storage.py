#!/usr/bin/env python3
import contextlib
import importlib.util
import io
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

spec = importlib.util.spec_from_file_location('storage', Path(__file__).with_name('build-storage.py'))
storage = importlib.util.module_from_spec(spec)
spec.loader.exec_module(storage)


class StorageTests(unittest.TestCase):
    def run_mode(self, *args):
        with patch('sys.argv', ['build-storage.py', *args]), contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
            storage.main()

    def test_low_space_refuses_build(self):
        with patch.object(storage.shutil, 'disk_usage', return_value=type('Usage', (), {'free': storage.GIB})()):
            with self.assertRaises(SystemExit) as error:
                self.run_mode('verify')
            self.assertEqual(error.exception.code, 1)

    def test_existing_derived_data_needs_only_the_incremental_budget(self):
        three = type('Usage', (), {'free': 3 * storage.GIB})()
        with tempfile.TemporaryDirectory() as folder, patch.object(storage, 'ROOT', Path(folder).resolve()), \
                patch.object(storage.shutil, 'disk_usage', return_value=three):
            with self.assertRaises(SystemExit):
                self.run_mode('verify')
            (Path(folder) / storage.INCREMENTAL_CACHES['verify'] / 'Build').mkdir(parents=True)
            self.run_mode('verify')

    def test_local_reuses_the_output_derived_data(self):
        three = type('Usage', (), {'free': 3 * storage.GIB})()
        with tempfile.TemporaryDirectory() as folder, patch.object(storage.shutil, 'disk_usage', return_value=three):
            derived = Path(folder) / 'Derived'
            with self.assertRaises(SystemExit):
                self.run_mode('local', '--output', str(derived))
            (derived / 'Build').mkdir(parents=True)
            self.run_mode('local', '--output', str(derived))

    def test_release_keeps_its_full_budget(self):
        three = type('Usage', (), {'free': 3 * storage.GIB})()
        with tempfile.TemporaryDirectory() as folder, patch.object(storage.shutil, 'disk_usage', return_value=three):
            output = Path(folder) / 'out'
            (output / 'Build').mkdir(parents=True)
            with self.assertRaises(SystemExit):
                self.run_mode('release', '--output', str(output))

    def test_custom_output_volume_is_checked(self):
        with tempfile.TemporaryDirectory() as folder:
            with patch.object(storage.shutil, 'disk_usage', side_effect=[type('Usage', (), {'free': 20 * storage.GIB})(), type('Usage', (), {'free': storage.GIB})()]):
                with self.assertRaises(SystemExit):
                    self.run_mode('release', '--output', str(Path(folder) / 'new-output'))

    def test_cleanup_preserves_archives_and_sources(self):
        with tempfile.TemporaryDirectory() as folder, patch.object(storage, 'ROOT', Path(folder).resolve()):
            for relative in [*storage.CACHES, 'swift/build/testflight', 'assets/data']:
                path = Path(folder) / relative
                path.mkdir(parents=True)
                (path / 'retained').touch()
            self.run_mode('report')
            self.assertTrue((Path(folder) / storage.CACHES[0]).exists())
            self.run_mode('clean')
            self.assertTrue(all(not (Path(folder) / item).exists() for item in storage.CACHES))
            self.assertTrue((Path(folder) / 'swift/build/testflight/retained').exists())
            self.assertTrue((Path(folder) / 'assets/data/retained').exists())


if __name__ == '__main__':
    unittest.main()
