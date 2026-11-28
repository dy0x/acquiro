#!/usr/bin/env python3
"""Summarize each independent Swift Testing run and XCTest executable once."""
import re
import sys


def summarize(log):
    swift = sum(map(int, re.findall(r'✔ Test run with (\d+) tests? .*passed after', log)))
    # XCTest repeats counts for nested suites; only its top-level suite is authoritative.
    xctest = sum(map(int, re.findall(r"Test Suite 'All tests' passed[^\n]*\n\s*Executed (\d+) tests?", log)))
    if not re.search(r'✔ Test run with|Test Suite .All tests. passed', log):
        raise ValueError('No completed test runs found')
    return f'Package tests: {swift + xctest} total ({swift} Swift Testing, {xctest} XCTest)'


if __name__ == '__main__':
    print(summarize(open(sys.argv[1]).read()))
