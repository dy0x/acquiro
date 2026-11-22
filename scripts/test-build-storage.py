#!/usr/bin/env python3
"""Check low-space refusal and cleanup boundaries using temporary outputs."""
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
