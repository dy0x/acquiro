import hashlib
import html
import json
import re
import sys
import unicodedata
from pathlib import Path


def normalize(text):
    return ''.join(c for c in unicodedata.normalize('NFD', text.lower()) if not unicodedata.combining(c)).replace('ς', 'σ').strip()


def build(source):
    entries = {}
    for line in source.splitlines():
        fields = line.split('\t')
        if len(fields) < 8 or not re.fullmatch(r'G\d+[a-zA-Z]*', fields[0]):
            continue
        term, reading, gloss, meaning = fields[3], fields[4], fields[6], fields[7]
        meaning = re.sub(r'<br\s*/?>', '\n', meaning, flags=re.I)
        meaning = html.unescape(re.sub(r'<[^>]*>', '', meaning))
        meaning = '\n'.join(re.sub(r'\s+', ' ', part).strip() for part in meaning.splitlines() if part.strip())
        payload = {'term': term, 'reading': reading, 'glosses': [gloss, meaning] if meaning else [gloss]}
        for variant in re.split(r'[,;]', term):
            key = normalize(variant)
            if key:
                entries.setdefault(key, []).append(payload)
    return {key: values[0] for key, values in entries.items() if len(values) == 1}


if __name__ == '__main__':
    source_path, output_path = map(Path, sys.argv[1:])
    source = source_path.read_text(encoding='utf-8-sig')
    entries = build(source)
    output_path.write_text(json.dumps(entries, ensure_ascii=False, separators=(',', ':')))
    print(f'{len(entries)} unambiguous STEP headwords; source SHA256 {hashlib.sha256(source_path.read_bytes()).hexdigest()}')
