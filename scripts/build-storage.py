#!/usr/bin/env python3
"""Check build headroom and report or remove this checkout's disposable caches."""
import argparse
from pathlib import Path
import shutil

ROOT = Path(__file__).resolve().parents[1]
GIB = 1024 ** 3
BUDGETS = {'fast': 2, 'verify': 8, 'local': 8, 'release': 12}
# A build that reuses its DerivedData is incremental and needs well under 1 GiB.
INCREMENTAL_BUDGET = 2
INCREMENTAL_CACHES = {'verify': 'swift/build/VerifyDerivedData', 'local': 'swift/build/DerivedData'}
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
    if args.mode == 'local' and args.output:
        cache = args.output.resolve()
    else:
        cache = ROOT / INCREMENTAL_CACHES[args.mode] if args.mode in INCREMENTAL_CACHES else None
    if cache is not None and cache.is_dir() and any(cache.iterdir()):
        required = min(required, INCREMENTAL_BUDGET)
        print(f'Build storage: reusing {cache}, so only the incremental budget applies.', flush=True)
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
