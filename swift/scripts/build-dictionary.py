#!/usr/bin/env python3
"""Build deterministic SQLite v1 from the platform-independent Flutter assets."""
import hashlib
import json
from pathlib import Path
import re
import sqlite3
import sys
import time

ROOT = Path(__file__).resolve().parents[2]

def text(node):
    if isinstance(node, str): return node
    if isinstance(node, list): return ''.join(map(text, node))
    if isinstance(node, dict): return text(node.get('content'))
    return ''

def definitions(node):
    if isinstance(node, list):
        for child in node:
            found = definitions(child)
            if found: return found
    if isinstance(node, dict):
        if node.get('data', {}).get('cccedict') == 'definition':
            return [text(li.get('content')) for li in node.get('content', [])
                    if isinstance(li, dict) and li.get('tag') == 'li' and text(li.get('content'))]
        return definitions(node.get('content'))
    return []

def glosses(raw):
    for item in raw:
        if isinstance(item, dict) and item.get('type') == 'structured-content':
            found = definitions(item.get('content'))
            if found: return found
    return [s for s in raw if isinstance(s, str) and s]

SECONDARY = ('surname ', 'abbr. for ', 'abbreviation for ', 'old variant of ', 'variant of ', 'archaic variant of ')
def secondary(sense):
    return all(g.strip().lower().startswith(SECONDARY) for g in sense['glosses'])

def rank(raw):
    if isinstance(raw, (int, float)): return int(raw + 0.5)
    if isinstance(raw, str):
        found = re.search(r'\d+', raw)
        return int(found[0]) if found else None
    if isinstance(raw, dict): return rank(raw.get('value', raw.get('rank', raw.get('frequency'))))
    if isinstance(raw, list): return next((r for v in raw if (r := rank(v)) is not None), None)

def display(raw):
    if raw is None: return ''
    if isinstance(raw, str): return raw.strip()
    if isinstance(raw, (int, float)): return str(raw)
    if isinstance(raw, dict): return str(raw['displayValue']).strip() if str(raw.get('displayValue', '')).strip() else display(raw.get('value'))
    if isinstance(raw, list): return ' • '.join(filter(None, map(display, raw)))
    return str(raw).strip()

def build(output):
    start = time.perf_counter()
    assets = ROOT / 'assets/data'
    terms = sorted((assets / 'cedict_yomitan').glob('term_bank_*.json'))
    metas = sorted(p for name in ('chinese_blcu_frequency_yomitan', 'chinese_cuv_frequency_yomitan')
                   for p in (assets / name).glob('term_meta_bank_*.json'))
    if not terms: sys.exit(f'No CC-CEDICT term banks found under {assets / "cedict_yomitan"}')
    for name in ('chinese_blcu_frequency_yomitan', 'chinese_cuv_frequency_yomitan'):
        if not list((assets / name).glob('term_meta_bank_*.json')):
            sys.exit(f'No frequency banks found under {assets / name}')
    overrides = ROOT / 'lib/data/chinese_dictionary_overrides.dart'
    inputs = sorted(set(terms + metas + [p.parent / 'index.json' for p in metas] + [overrides, Path(__file__).resolve()]))
    digest = hashlib.sha256()
    for path in inputs:
        digest.update(str(path.relative_to(ROOT)).encode()); digest.update(path.read_bytes())
    fingerprint = digest.hexdigest()
    stamp = output.with_suffix('.sha256')
    if output.exists() and stamp.exists() and stamp.read_text() == fingerprint:
        print('Dictionary index is current'); return
    entries = {}
    for path in terms:
        for row in json.loads(path.read_text()):
            gs = glosses(row[5])
            if not gs: continue
            sense = dict(reading=row[1], glosses=gs)
            entry = entries.setdefault(row[0], dict(term=row[0], senses=[], frequencies=[]))
            senses = entry['senses']
            if sense in senses: continue
            if senses and secondary(senses[0]) and not secondary(sense): senses.insert(0, sense)
            else: senses.append(sense)
    # The reference overrides are const string literals. Fail if the source shape changes.
    source = overrides.read_text()
    matches = re.findall(r"'([^']+)': DictionaryEntry\((.*?)\),", source, re.S)
    if len(matches) != source.count('DictionaryEntry('): raise ValueError('Unsupported override syntax')
    for term, body in matches:
        reading = re.search(r"reading: '([^']+)'", body)[1]
        gs = re.findall(r"'([^']*)'", re.search(r'glosses: \[(.*?)\]', body, re.S)[1])
        entry = entries.setdefault(term, dict(term=term, senses=[], frequencies=[]))
        entry['senses'].insert(0, dict(reading=reading, glosses=gs))
    for path in metas:
        title = json.loads((path.parent / 'index.json').read_text())['title'].strip()
        for term, mode, raw, *rest in json.loads(path.read_text()):
            if mode != 'freq' or term not in entries: continue
            r, d = rank(raw), display(raw)
            if r is None and not d: continue
            size = re.search(r'\b\d+\s*/\s*(\d+)\b', d)
            freq = dict(source=title, rank=r, listSize=int(size[1]) if size else None, displayValue=d or f'#{r}')
            fs = entries[term]['frequencies']
            old = next((f for f in fs if f['source'] == title), None)
            if old is None: fs.append(freq)
            elif r is not None and (old['rank'] is None or r < old['rank']): fs[fs.index(old)] = freq
    output.parent.mkdir(parents=True, exist_ok=True)
    temporary = output.with_suffix('.tmp')
    temporary.unlink(missing_ok=True)
    with sqlite3.connect(temporary) as db:
        db.execute('PRAGMA page_size=4096')
        db.execute('PRAGMA user_version=1')
        db.execute('CREATE TABLE entries(term TEXT PRIMARY KEY, payload TEXT NOT NULL) WITHOUT ROWID')
        for term, entry in sorted(entries.items()):
            entry['frequencies'].sort(key=lambda f: (0 if 'cuv' in f['source'].lower() else 1 if 'blcu' in f['source'].lower() else 2, f['rank'] if f['rank'] is not None else float('inf'), f['source']))
            db.execute('INSERT INTO entries VALUES (?,?)', (term, json.dumps(entry, ensure_ascii=False, separators=(',', ':'))))
    temporary.replace(output)
    stamp.write_text(fingerprint)
    print(f'Dictionary: {len(entries)} terms, {output.stat().st_size} bytes, {time.perf_counter()-start:.3f}s')

if __name__ == '__main__':
    build(Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / 'swift/build/dictionary.sqlite')
