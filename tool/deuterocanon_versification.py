#!/usr/bin/env python3
"""Compare the 1933 Chinese Deuterocanon with the KJV Apocrypha, and show the verse maps.

Usage:
  tool/deuterocanon_versification.py [--all]      count comparison, as a Markdown table
  tool/deuterocanon_versification.py --maps       summary of the maps
  tool/deuterocanon_versification.py --show Jdt 16  each Chinese verse beside its KJV English

Reads assets/data/c1933s.txt, assets/data/kjv-apocrypha.txt and the maps in
swift/Packages/AcquiroCore/Sources/BibleKit/DivergentChapters.swift. The count table lists every
chapter whose verse numbers differ (--all lists every chapter). --maps and --show read the maps
the same way the app does and fail if a map names a KJV verse the file lacks. Equal numbers do
not prove the texts line up; see docs/data-sources/deuterocanon-versification.md.
"""
import re
import sys
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DATA = ROOT / 'assets/data'
MAPS = ROOT / 'swift/Packages/AcquiroCore/Sources/BibleKit/DivergentChapters.swift'
ORDER = ['1Esd', '2Esd', 'Tob', 'Jdt', 'AddEsth', 'Wis', 'Sir', 'Bar', 'SgThree', 'Sus', 'Bel',
         'PrMan', '1Macc', '2Macc']
CASES = {'book1Esd': '1Esd', 'book2Esd': '2Esd', 'tob': 'Tob', 'jdt': 'Jdt', 'addEsth': 'AddEsth',
         'wis': 'Wis', 'sir': 'Sir', 'bar': 'Bar', 'sgThree': 'SgThree', 'sus': 'Sus', 'bel': 'Bel',
         'prMan': 'PrMan', 'book1Macc': '1Macc', 'book2Macc': '2Macc'}


def read(name: str) -> dict[tuple[str, int], dict[int, str]]:
    chapters: dict[tuple[str, int], dict[int, str]] = defaultdict(dict)
    for line in (DATA / name).read_text().splitlines():
        match = re.match(r'(\w+)\.(\d+):(\d+) (.*)', line)
        if match and match[1] in ORDER:
            chapters[match[1], int(match[2])][int(match[3])] = match[4]
    return chapters


def ranges(numbers) -> str:
    runs: list[list[int]] = []
    for n in sorted(numbers):
        if runs and n == runs[-1][1] + 1:
            runs[-1][1] = n
        else:
            runs.append([n, n])
    return ', '.join(str(a) if a == b else f'{a}–{b}' for a, b in runs) or '–'


def parse_map(text: str, chapter: int) -> dict[int, list[tuple[tuple[int, int], tuple[int, int]]]]:
    """The same grammar as DivergentChapter.parse."""
    def verse(t: str, default: int) -> tuple[int, int]:
        parts = [int(p) for p in t.split(':')]
        return (parts[0], parts[1]) if len(parts) == 2 else (default, parts[0])

    def span(t: str):
        ends = t.split('-')
        start = verse(ends[0], chapter)
        return start, verse(ends[1], start[0]) if len(ends) == 2 else start

    result = {}
    for item in filter(None, (i.strip() for i in text.split(';'))):
        left, right = (s.strip() for s in item.split('='))
        chinese = [int(n) for n in left.split('-')]
        first, last = chinese[0], chinese[-1]
        for offset, v in enumerate(range(first, last + 1)):
            assert v not in result, f'{v} mapped twice'
            if right == '-':
                result[v] = []
            elif first == last:
                result[v] = [span(part) for part in right.split('+')]
            else:
                c, start = verse(right, chapter)
                result[v] = [((c, start + offset), (c, start + offset))]
    return result


def maps() -> dict[tuple[str, int], tuple[str, dict]]:
    source = MAPS.read_text()
    found = {}
    pattern = r'\.init\(\.(\w+), (\d+), \.(\w+)(?:, (?:"""(.*?)"""|"(.*?)"))?\)'
    for case, chapter, reason, long, short in re.findall(pattern, source, re.S):
        text = (long or short).replace('\\\n', '').replace('\n', ' ')
        found[CASES[case], int(chapter)] = (reason, parse_map(text, int(chapter)))
    return found


def kjv_verses(kjv, book: str, span) -> list[tuple[int, int]]:
    (c1, v1), (c2, v2) = span
    keys = sorted((c, v) for (b, c), verses in kjv.items() if b == book for v in verses)
    assert (c1, v1) in keys and (c2, v2) in keys, f'{book} {c1}:{v1}-{c2}:{v2} is not in the KJV'
    return [k for k in keys if (c1, v1) <= k <= (c2, v2)]


def counterpart(kjv, book: str, chapter: int, verse: int, chapter_map: dict) -> list[tuple[int, int]]:
    if verse not in chapter_map:
        assert verse in kjv.get((book, chapter), {}), f'{book} {chapter}:{verse} pairs by number but the KJV lacks it'
        return [(chapter, verse)]
    return [k for s in chapter_map[verse] for k in kjv_verses(kjv, book, s)]


def main() -> None:
    chinese, kjv = read('c1933s.txt'), read('kjv-apocrypha.txt')
    if '--show' in sys.argv:
        i = sys.argv.index('--show')
        book, chapter = sys.argv[i + 1], int(sys.argv[i + 2])
        chapter_map = maps().get((book, chapter), ('', {}))[1]
        for v, text in sorted(chinese[book, chapter].items()):
            refs = counterpart(kjv, book, chapter, v, chapter_map)
            english = ' '.join(f'{c}:{n} {kjv[book, c][n]}' for c, n in refs) or '(unavailable)'
            print(f'{v}. {text}\n   {english}')
        return
    if '--maps' in sys.argv:
        mapped = unmapped = renumbered = 0
        for (book, chapter), (reason, chapter_map) in maps().items():
            for v in chinese[book, chapter]:
                refs = counterpart(kjv, book, chapter, v, chapter_map)
                mapped += bool(refs)
                unmapped += not refs
                renumbered += bool(refs) and refs != [(chapter, v)]
        print(f'{len(maps())} chapters: {mapped} Chinese verses with KJV English '
              f'({renumbered} not by number), {unmapped} with none')
        return
    show_all = '--all' in sys.argv
    print('| Chapter | Chinese | KJV | Only in the Chinese | Only in the KJV |')
    print('| --- | --- | --- | --- | --- |')
    for book, chapter in sorted(set(chinese) | set(kjv), key=lambda k: (ORDER.index(k[0]), k[1])):
        c, k = set(chinese.get((book, chapter), {})), set(kjv.get((book, chapter), {}))
        if c == k and not show_all:
            continue
        same = ' (same numbers)' if c == k else ''
        print(f'| {book} {chapter}{same} | {len(c)} | {len(k)} | {ranges(c - k)} | {ranges(k - c)} |')


if __name__ == '__main__':
    main()
