#!/usr/bin/env python3
import importlib.machinery
import importlib.util
from pathlib import Path
import unittest
import tempfile
import subprocess
from unittest.mock import patch

ROOT = Path(__file__).resolve().parent


def load(name, filename):
    loader = importlib.machinery.SourceFileLoader(name, str(ROOT / filename))
    spec = importlib.util.spec_from_loader(name, loader)
    module = importlib.util.module_from_spec(spec)
    loader.exec_module(module)
    return module


class RetroTests(unittest.TestCase):
    def test_all_runs_and_no_nested_xctest_double_count(self):
        summary = load('summary', 'test-summary.py')
        log = """Test Suite 'Child' passed.
 Executed 6 tests
Test Suite 'All tests' passed.
 Executed 6 tests
✔ Test run with 664 tests in 0 suites passed after 1 seconds.
✔ Test run with 218 tests in 13 suites passed after 1 seconds.
"""
        self.assertEqual(summary.summarize(log), 'Package tests: 888 total (882 Swift Testing, 6 XCTest)')
        with self.assertRaises(ValueError):
            summary.summarize('build failed')

    def test_device_selectors_cache_results_and_identity(self):
        device = load('device', 'device-test')
        cmd = device.command('physical-id', '/cache with spaces', '/results/run.xcresult',
                             ['AcquiroUITests/ListenUITests/testGrowth'], True)
        self.assertIn('test-without-building', cmd)
        self.assertIn('/cache with spaces', cmd)
        self.assertIn('-only-testing:AcquiroUITests/ListenUITests/testGrowth', cmd)
        self.assertIn('ACQUIRO_BUNDLE_ID=com.dyox.acquiro.dev', cmd)
        self.assertIn('/results/run.xcresult', cmd)
        self.assertNotIn('test', cmd)
        self.assertIn('test', device.command('id', '/cache', '/result', ['AcquiroUITests'], False))

    def test_merge_checks_and_failed_verification_preserve_recovery(self):
        merge = load('merge_ticket', 'merge-ticket')
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            def git(*args):
                return subprocess.check_output(['git', *args], cwd=root, text=True, stderr=subprocess.DEVNULL).strip()
            git('init', '-b', 'integration')
            git('config', 'user.email', 'test@example.invalid')
            git('config', 'user.name', 'Test')
            (root / 'swift').mkdir()
            verify = root / 'swift/verify'
            verify.write_text('#!/bin/sh\nexit 0\n')
            verify.chmod(0o755)
            git('add', '.')
            git('commit', '-m', 'base')
            git('checkout', '-b', 'ticket')
            (root / 'change').write_text('ticket')
            git('add', '.')
            git('commit', '-m', 'ticket')
            git('checkout', 'integration')
            with patch.object(merge, 'ROOT', root), patch('sys.argv', ['merge-ticket', 'ticket', '--into', 'integration']):
                merge.main()
            self.assertEqual(git('show', 'HEAD:change'), 'ticket')
            self.assertEqual(git('status', '--porcelain'), '')
            git('checkout', '-b', 'bad-ticket')
            verify.write_text('#!/bin/sh\nexit 1\n')
            git('add', '.')
            git('commit', '-m', 'failing verification')
            git('checkout', 'integration')
            before = git('rev-parse', 'HEAD')
            with patch.object(merge, 'ROOT', root), patch('sys.argv', ['merge-ticket', 'bad-ticket', '--into', 'integration']):
                with self.assertRaises(SystemExit):
                    merge.main()
            self.assertEqual(git('rev-parse', 'HEAD'), before)
            self.assertTrue((root / '.git/MERGE_HEAD').exists())
            git('merge', '--abort')
            self.assertEqual(git('status', '--porcelain'), '')


if __name__ == '__main__':
    unittest.main()
