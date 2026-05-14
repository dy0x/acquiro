import json
import re
import sys
import unicodedata
from pathlib import Path


WORD_RE = re.compile(r"[a-zA-Z\u0370-\u03ff\u1f00-\u1fff]+")


def normalize_form(text: str) -> str:
    decomposed = unicodedata.normalize("NFD", text.strip().lower())
    stripped = "".join(ch for ch in decomposed if not unicodedata.combining(ch))
    return stripped.replace("ς", "σ")


def extract_nt_forms(vpl_path: Path) -> set[str]:
    forms: set[str] = set()
    with vpl_path.open("r", encoding="utf-8") as handle:
      for line in handle:
        line = line.strip()
        if not line:
          continue
        parts = line.split(" ", 2)
        if len(parts) < 3:
          continue
        text = parts[2]
        for token in WORD_RE.findall(text):
          normalized = normalize_form(token)
          if normalized:
            forms.add(normalized)
    return forms


def extract_glosses(entry: dict) -> list[str]:
    glosses: list[str] = []
    for sense in entry.get("senses", []):
      for key in ("glosses", "raw_glosses", "tags"):
        values = sense.get(key, [])
        if not isinstance(values, list):
          continue
        for value in values:
          if not isinstance(value, str):
            continue
          cleaned = value.strip()
          if cleaned and cleaned not in glosses:
            glosses.append(cleaned)
      if len(glosses) >= 6:
        break
    return glosses[:6]


def extract_reading(entry: dict) -> str:
    for form in entry.get("forms", []):
      if not isinstance(form, dict):
        continue
      roman = form.get("roman")
      if isinstance(roman, str) and roman.strip():
        return roman.strip()
      form_value = form.get("form")
      if isinstance(form_value, str) and "romanization" in form.get("tags", []):
        return form_value.strip()
    return ""


def collect_forms(entry: dict) -> set[str]:
    forms: set[str] = set()
    word = entry.get("word")
    if isinstance(word, str):
      normalized = normalize_form(word)
      if normalized:
        forms.add(normalized)
    for form in entry.get("forms", []):
      if not isinstance(form, dict):
        continue
      form_value = form.get("form")
      if not isinstance(form_value, str):
        continue
      normalized = normalize_form(form_value)
      if normalized:
        forms.add(normalized)
    for sense in entry.get("senses", []):
      if not isinstance(sense, dict):
        continue
      for form_of in sense.get("form_of", []):
        if not isinstance(form_of, dict):
          continue
        form_word = form_of.get("word")
        if isinstance(form_word, str):
          normalized = normalize_form(form_word)
          if normalized:
            forms.add(normalized)
    return forms


def build_dictionary(jsonl_path: Path, nt_forms: set[str]) -> dict[str, dict]:
    out: dict[str, dict] = {}
    with jsonl_path.open("r", encoding="utf-8") as handle:
        for line in handle:
            line = line.strip()
            if not line:
                continue
            try:
                entry = json.loads(line)
            except json.JSONDecodeError:
                continue
            if entry.get("lang_code") != "grc":
                continue

            forms = collect_forms(entry)
            matching_forms = sorted(forms & nt_forms)
            if not matching_forms:
                continue

            word = entry.get("word")
            if not isinstance(word, str) or not word.strip():
                continue
            glosses = extract_glosses(entry)
            if not glosses:
                continue
            reading = extract_reading(entry)
            payload = {
                "term": word.strip(),
                "reading": reading,
                "glosses": glosses,
            }
            for form in matching_forms:
                out.setdefault(form, payload)
    return out


def main(argv: list[str]) -> int:
    if len(argv) != 4:
        print(
            "usage: build_greek_nt_dictionary.py <grcmt_vpl.txt> <kaikki.jsonl> <output.json>",
            file=sys.stderr,
        )
        return 1
    vpl_path = Path(argv[1])
    jsonl_path = Path(argv[2])
    output_path = Path(argv[3])

    nt_forms = extract_nt_forms(vpl_path)
    dictionary = build_dictionary(jsonl_path, nt_forms)
    output_path.write_text(
        json.dumps(dictionary, ensure_ascii=False, separators=(",", ":")),
        encoding="utf-8",
    )
    print(f"wrote {len(dictionary)} entries to {output_path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
