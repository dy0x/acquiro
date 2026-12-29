#!/usr/bin/env python3
"""Import the 1933 《次經全書》 from FHL and write assets/data/c1933s.txt.

Usage: tool/import_c1933.py CACHE_DIR

Walks FHL's qsub.php (version c1933) chapter by chapter through each record's `next` and
`prev` links, keeping every response in CACHE_DIR so a rerun makes no requests. Converts the
text to simplified script with OpenCC t2s (`pip install opencc==1.4.2`). See
docs/data-sources/c1933-text.md for what it changes and why.
"""
import json
import re
import sys
import time
import urllib.parse
import urllib.request
from pathlib import Path

import opencc

API = 'https://bible.fhl.net/json/qsub.php'
OUTPUT = Path(__file__).resolve().parents[1] / 'assets/data/c1933s.txt'

# FHL's English code -> (BookID raw value, chapter offset). The Letter of Jeremiah is
# Baruch 6, as in the KJV. The order here is the KJV 1611 order the file is written in.
BOOKS = {
    '1Es': ('1Esd', 0), '2Es': ('2Esd', 0), 'Tb': ('Tob', 0), 'Jth': ('Jdt', 0),
    'Re': ('AddEsth', 0), 'Ws': ('Wis', 0), 'Sir': ('Sir', 0), 'Bar': ('Bar', 0),
    'EpJer': ('Bar', 5), 'STHC': ('SgThree', 0), 'Sus': ('Sus', 0), 'Bel': ('Bel', 0),
    'PrM': ('PrMan', 0), '1Mc': ('1Macc', 0), '2Mc': ('2Macc', 0),
}
ORDER = list(dict.fromkeys(book for book, _ in BOOKS.values()))

# FHL's text for a verse the print merges into the verse before it.
MERGED = 'a'

# FHL adds readings from other manuscripts to Sirach, in a modern translation, as
# "（有古卷加：…）": a verse of its own, a span of two verses, or the end of a verse. The 1933
# print has none of them (Sirach 1 goes from verse 4 to 6 to 8), so they are removed.
ADDITION = '（有古卷加：'

# Typing errors in FHL's text, each checked against the archive.org scan of the print:
# (book, chapter, verse) -> (FHL's text, the print's text).
CORRECTIONS = {
    ('Jdt', 1, 2): ('亞法撒把尼克', '亞法撒在尼克'),
    ('1Esd', 5, 5): ('約撒達', '約撒答'),
}

# Variant forms OpenCC t2s keeps, each with the standard simplified character that replaces it
# everywhere it occurs. Only unambiguous one-to-one variants are listed; 祇 (used for 只 but
# also a word of its own) and the rare 𫠐, 𪿫 and 𠡠 are kept as printed.
VARIANTS = dict(zip(
    '拏呌紥郤牠欵燄刼鬬賸愼窰蔴踋揜畧朶躱菓讐倣隣媬悮稭粃栢餽躭櫈塡姪脇凖簒繙牕効袴騐搥盌覩粧疎簷迺煖斲甯𤏸𤏲',
    '拿叫扎却它款焰劫斗剩慎窑麻脚掩略朵躲果雠仿邻保误秸秕柏馈耽凳填侄胁准篡翻窗效裤验捶碗睹妆疏檐乃暖斫宁着着',
))

HEADER = """次经全书 (1933) | The Deuterocanon, Chinese Anglican edition of 1933 - Simplified

Translated by Throop (都孟高) and 黃葉秋, revised into Mandarin by 雷海峰. Published by
中华圣公会书籍委员会, Shanghai, 1933. Public domain.

Typed text from FHL (bible.fhl.net, version c1933), converted to simplified script with
OpenCC t2s by tool/import_c1933.py. See docs/data-sources/c1933-text.md.
"""


def fetch(cache: Path, book: str, chapter: int) -> dict:
    path = cache / f'{book}_{chapter}.json'
    if not path.exists():
        query = urllib.parse.urlencode({'chineses': book, 'chap': chapter, 'version': 'c1933'})
        request = urllib.request.Request(f'{API}?{query}', headers={'User-Agent': 'curl/8.7.1'})
        path.write_bytes(urllib.request.urlopen(request, timeout=30).read())
        time.sleep(0.3)
    return json.loads(path.read_text())


def chapters(cache: Path) -> list[dict]:
    found: dict[tuple[str, int], dict] = {}
    for direction in ('next', 'prev'):
        book, chapter = '拉上', 1
        while True:
            response = found.setdefault((book, chapter), fetch(cache, book, chapter))
            link = response.get(direction)
            if not link or (link['chineses'], link['chap']) in found:
                break
            book, chapter = link['chineses'], link['chap']
    return list(found.values())


def clean(text: str, converter: opencc.OpenCC) -> str:
    text = re.sub(r'\s+', '', text).replace('(', '（').replace(')', '）')
    return ''.join(VARIANTS.get(ch, ch) for ch in converter.convert(text))


def main() -> None:
    cache = Path(sys.argv[1])
    cache.mkdir(parents=True, exist_ok=True)
    converter = opencc.OpenCC('t2s')
    verses: dict[tuple[str, int, int], str] = {}
    for response in chapters(cache):
        in_addition = False
        for record in sorted(response['record'], key=lambda r: r['sec']):
            book, offset = BOOKS[record['engs']]
            key = (book, record['chap'] + offset, record['sec'])
            assert key not in verses, f'Duplicate verse {key}'
            raw = record['bible_text']
            if key in CORRECTIONS:
                wrong, right = CORRECTIONS[key]
                assert wrong in raw, f'Correction for {key} no longer applies'
                raw = raw.replace(wrong, right)
            text = clean(raw, converter)
            if text.startswith(ADDITION) or in_addition:
                in_addition = not text.endswith('）')
                continue
            text = re.sub(ADDITION + '[^）]*）', '', text)
            assert ADDITION not in text, f'Unclosed addition in {key}'
            if text != MERGED:
                verses[key] = text
        assert not in_addition, 'An addition runs past the end of its chapter'
    assert set(book for book, _, _ in verses) == set(ORDER), 'Missing a book'
    lines = [f'{b}.{c}:{v} {verses[b, c, v]}'
             for b, c, v in sorted(verses, key=lambda k: (ORDER.index(k[0]), k[1], k[2]))]
    OUTPUT.write_text(HEADER + '\n' + '\n'.join(lines) + '\n')
    print(f'Wrote {len(lines)} verses in {len(ORDER)} books to {OUTPUT}')


if __name__ == '__main__':
    main()
