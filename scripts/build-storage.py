#!/usr/bin/env python3
"""Check build headroom and report or remove this checkout's disposable caches."""
import argparse
from pathlib import Path
import shutil

ROOT = Path(__file__).resolve().parents[1]
GIB = 1024 ** 3
# Planning budgets, not promises of peak usage. Release keeps archive/export headroom.
BUDGETS = {'fast': 2, 'verify': 8, 'local': 8, 'release': 12}
CACHES = ['swift/Packages/AcquiroCore/.build', 'swift/build/DerivedData',
          'swift/build/VerifyDerivedData']


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('mode', choices=[*BUDGETS, 'report', 'clean'])
    parser.add_argument('--output', type=Path, help='also check the build output volume')
    args = parser.parse_args()
    if args.mode in ('report', 'clean'):
        for relative in CACHES:
            path = ROOT / relative
            print(f'Disposable cache: {path} ({"present" if path.exists() else "absent"})')
            if args.mode == 'clean' and path.exists():
                if path.is_symlink() or any(parent.is_symlink() for parent in path.parents):
                    parser.error(f'Refusing symlinked cache: {path}')
                shutil.rmtree(path)
        print('Archives, IPA exports, source assets, migration fixtures and global Xcode caches are retained.')
        return
    required = BUDGETS[args.mode]
    for target in [ROOT, *([args.output.resolve()] if args.output else [])]:
        existing = target
        while not existing.exists():
            existing = existing.parent
        free = shutil.disk_usage(existing).free / GIB
        print(f'Build storage: {target}: {free:.1f} GiB available; {required} GiB required ({args.mode} planning budget).', flush=True)
        if free < required:
            parser.exit(1, 'Insufficient build space. Run scripts/build-storage.py report; stop active builds before using clean.\n')


if __name__ == '__main__':
    main()
