#!/usr/bin/env python3
"""Compare the verse numbers of the 1933 Chinese Deuterocanon with the KJV Apocrypha.

Usage: tool/deuterocanon_versification.py [--all]

Reads assets/data/c1933s.txt and assets/data/kjv-apocrypha.txt and prints, as a Markdown
table, every chapter whose verse numbers differ: the verse counts and the numbers only one
text has. With --all it lists every chapter, marking those whose numbers match. Equal numbers
do not prove the texts line up; see docs/data-sources/deuterocanon-versification.md for the
content check.
"""
import re
import sys
from collections import defaultdict
from pathlib import Path

DATA = Path(__file__).resolve().parents[1] / 'assets/data'
ORDER = ['1Esd', '2Esd', 'Tob', 'Jdt', 'AddEsth', 'Wis', 'Sir', 'Bar', 'SgThree', 'Sus', 'Bel',
         'PrMan', '1Macc', '2Macc']


def read(name: str) -> dict[tuple[str, int], set[int]]:
    chapters: dict[tuple[str, int], set[int]] = defaultdict(set)
    for line in (DATA / name).read_text().splitlines():
        match = re.match(r'(\w+)\.(\d+):(\d+) ', line)
        if match and match[1] in ORDER:
            chapters[match[1], int(match[2])].add(int(match[3]))
    return chapters


def ranges(numbers: set[int]) -> str:
    runs: list[list[int]] = []
    for n in sorted(numbers):
        if runs and n == runs[-1][1] + 1:
            runs[-1][1] = n
        else:
            runs.append([n, n])
    return ', '.join(str(a) if a == b else f'{a}–{b}' for a, b in runs) or '–'


def main() -> None:
    show_all = '--all' in sys.argv
    chinese, kjv = read('c1933s.txt'), read('kjv-apocrypha.txt')
    print('| Chapter | Chinese | KJV | Only in the Chinese | Only in the KJV |')
    print('| --- | --- | --- | --- | --- |')
    for book, chapter in sorted(set(chinese) | set(kjv), key=lambda k: (ORDER.index(k[0]), k[1])):
        c, k = chinese.get((book, chapter), set()), kjv.get((book, chapter), set())
        if c == k and not show_all:
            continue
        same = ' (same numbers)' if c == k else ''
        print(f'| {book} {chapter}{same} | {len(c)} | {len(k)} | {ranges(c - k)} | {ranges(k - c)} |')


if __name__ == '__main__':
    main()
