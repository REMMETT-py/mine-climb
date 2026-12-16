#!/usr/bin/env python3
"""Adds or replaces translation keys in en.json and fr.json, keeping file order.
Usage: python3 tools/dev/add_strings.py strings.json
strings.json: {"KEY": {"en": "...", "fr": "..."}, ...}"""
import json
import sys
from pathlib import Path

I18N = Path(__file__).resolve().parents[2] / "game" / "data" / "i18n"


def main() -> int:
    new = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
    for code in ("en", "fr"):
        path = I18N / f"{code}.json"
        table = json.loads(path.read_text(encoding="utf-8"))
        for key, texts in new.items():
            table[key] = texts[code]
        path.write_text(json.dumps(table, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"{len(new)} key(s) written to en and fr")
    return 0


if __name__ == "__main__":
    sys.exit(main())
