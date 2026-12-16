#!/usr/bin/env python3
"""English and French string tables must carry the same keys, no blanks, and
the same {placeholders}. Run by tools/check_all.py and CI."""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
I18N = ROOT / "game" / "data" / "i18n"
LOCALES = ["en", "fr"]
PLACEHOLDER = re.compile(r"\{([a-z_]+)\}")


def main() -> int:
    tables = {code: json.loads((I18N / f"{code}.json").read_text(encoding="utf-8")) for code in LOCALES}
    errors = []
    base = tables["en"]
    for code, table in tables.items():
        for key, value in table.items():
            if not re.fullmatch(r"[A-Z0-9_]+", key):
                errors.append(f"{code}: key '{key}' must be UPPER_SNAKE_CASE")
            if not isinstance(value, str) or not value.strip():
                errors.append(f"{code}: '{key}' is blank")
        for key in base.keys() - table.keys():
            errors.append(f"{code}: missing key '{key}'")
        for key in table.keys() - base.keys():
            errors.append(f"en: missing key '{key}' (present in {code})")
        for key in base.keys() & table.keys():
            if sorted(PLACEHOLDER.findall(base[key])) != sorted(PLACEHOLDER.findall(str(table[key]))):
                errors.append(f"{code}: '{key}' placeholders differ from English")
    for e in errors:
        print("i18n:", e)
    print(f"i18n: {len(base)} keys x {len(LOCALES)} languages, {len(errors)} problem(s)")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
