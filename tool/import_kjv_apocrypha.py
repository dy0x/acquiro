#!/usr/bin/env python3
"""Import the KJV Apocrypha from eBible.org and write assets/data/kjv-apocrypha.txt.

Usage: tool/import_kjv_apocrypha.py CACHE_DIR

Downloads eBible.org's "King James Version + Apocrypha" (eng-kjv) in VPL form once, keeping
the zip in CACHE_DIR so a rerun makes no request, and keeps only the 14 books of the
Deuterocanon. The verse text is copied unchanged. assets/data/kjv.txt (Project Gutenberg #10)
is not touched. See docs/data-sources/kjv-apocrypha.md for the source, the licence and the
edition.
"""
import hashlib
import re
import sys
import urllib.request
import zipfile
from pathlib import Path

URL = 'https://ebible.org/Scriptures/eng-kjv_vpl.zip'
MEMBER = 'eng-kjv_vpl.txt'
OUTPUT = Path(__file__).resolve().parents[1] / 'assets/data/kjv-apocrypha.txt'

# eBible's VPL book code -> BookID raw value, in the KJV 1611 order the file is written in.
# The Letter of Jeremiah is already Baruch 6 in this text. The Song of the Three Children is
# PRA (Prayer of Azariah) and 2 Esdras is 4ES. The Rest of Esther keeps the KJV's chapter
# numbers, 10:4 to 16:24.
BOOKS = {
    '1ES': '1Esd', '4ES': '2Esd', 'TOB': 'Tob', 'JDT': 'Jdt', 'ESG': 'AddEsth', 'WIS': 'Wis',
    'SIR': 'Sir', 'BAR': 'Bar', 'PRA': 'SgThree', 'SUS': 'Sus', 'BEL': 'Bel', 'PRM': 'PrMan',
    '1MA': '1Macc', '2MA': '2Macc',
}
ORDER = list(BOOKS.values())

HEADER = """King James Version, Apocrypha | The Deuterocanon in English

The Authorized Version's Apocrypha, in the standardized text of 1769. Public domain outside
the United Kingdom.

From eBible.org's "King James Version + Apocrypha" (eng-kjv), courtesy of the CrossWire
Bible Society and eBible.org, by tool/import_kjv_apocrypha.py. The Deuterocanon only; verse
text unchanged. See docs/data-sources/kjv-apocrypha.md.
"""


def download(cache: Path) -> Path:
    path = cache / 'eng-kjv_vpl.zip'
    if not path.exists():
        request = urllib.request.Request(URL, headers={'User-Agent': 'curl/8.7.1'})
        path.write_bytes(urllib.request.urlopen(request, timeout=60).read())
    return path


def main() -> None:
    cache = Path(sys.argv[1])
    cache.mkdir(parents=True, exist_ok=True)
    archive = download(cache)
    print(f'{archive.name} sha256 {hashlib.sha256(archive.read_bytes()).hexdigest()}')
    with zipfile.ZipFile(archive) as source:
        text = source.read(MEMBER).decode('utf-8')
    verses: dict[tuple[str, int, int], str] = {}
    for line in text.splitlines():
        match = re.fullmatch(r'(\w+) (\d+):(\d+) (.+)', line.strip())
        if not match or match[1] not in BOOKS:
            continue
        key = (BOOKS[match[1]], int(match[2]), int(match[3]))
        assert key not in verses, f'Duplicate verse {key}'
        verses[key] = match[4].strip()
    assert set(book for book, _, _ in verses) == set(ORDER), 'Missing a book'
    lines = [f'{b}.{c}:{v} {verses[b, c, v]}'
             for b, c, v in sorted(verses, key=lambda k: (ORDER.index(k[0]), k[1], k[2]))]
    OUTPUT.write_text(HEADER + '\n' + '\n'.join(lines) + '\n')
    print(f'Wrote {len(lines)} verses in {len(ORDER)} books to {OUTPUT}')


if __name__ == '__main__':
    main()
