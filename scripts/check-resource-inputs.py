#!/usr/bin/env python3
"""Fail on missing native resources, dictionary banks or retained licence inputs."""
from pathlib import Path
import re

root = Path(__file__).resolve().parents[1]
spec = root / 'swift/project.yml'
paths = [root / 'swift' / p for p in re.findall(r'^      - path: (.+)$', spec.read_text(), re.M)]
paths += [root / 'assets/data/chinese_dictionary_overrides.json']
for folder, pattern in [('cedict_yomitan', 'term_bank_*.json'),
                        ('chinese_blcu_frequency_yomitan', 'term_meta_bank_*.json'),
                        ('chinese_cuv_frequency_yomitan', 'term_meta_bank_*.json')]:
    directory = root / 'assets/data' / folder
    banks = list(directory.glob(pattern))
    assert banks, f'Missing dictionary banks: {directory}'
    paths += banks + [directory / 'index.json']
# These notices and corresponding source remain even where not bundled by Swift.
paths += [root / p for p in ['assets/legal/kjv-speech-source.zip',
          'assets/legal/kjv-speech-notice.txt', 'assets/legal/kjv-gpl-2.0.txt',
          'assets/data/character_components/COPYING', 'assets/data/character_components/GPL']]
for path in paths:
    assert path.exists(), f'Missing input: {path}'
    if path.is_file():
        assert path.stat().st_size, f'Empty input: {path}'
print(f'Validated {len(paths)} resource, dictionary and licence inputs')
