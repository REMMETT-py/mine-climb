#!/usr/bin/env python3
"""Documentation discipline (bible section 0, rule 7): the rulebook stays
short, the full brief stays byte-for-byte unchanged, and every required
document exists and is not empty."""
import hashlib
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BIBLE_SHA256 = "4197c5a6cc53829877c0bf57b8d6a1bf73ded7c9299f19697213ba18f805583d"
RULEBOOK_MAX_LINES = 250
REQUIRED = ["CLAUDE.md", "README.md", "docs/DESIGN-BIBLE.md", "docs/GDD.md", "docs/DECISIONS.md", "docs/BIOMES.md",
            "docs/LORE.md", "docs/CURRICULUM.md", "docs/MUSIC.md", "docs/SEGMENTS.md", "docs/OBSTACLES.md",
            "docs/YOUR-TODO.md", "docs/CHANGELOG.md", "docs/CREDITS.md", "docs/DATA-FORMATS.md", "docs/MILESTONES.md"]


def main() -> int:
    errors = []
    for rel in REQUIRED:
        path = ROOT / rel
        if not path.is_file() or len(path.read_text(encoding="utf-8").strip()) < 200:
            errors.append(f"{rel}: missing or nearly empty")
    rulebook = (ROOT / "CLAUDE.md").read_text(encoding="utf-8").splitlines()
    if len(rulebook) > RULEBOOK_MAX_LINES:
        errors.append(f"CLAUDE.md: {len(rulebook)} lines, must stay under {RULEBOOK_MAX_LINES} (move detail into docs/)")
    bible = ROOT / "docs" / "DESIGN-BIBLE.md"
    if bible.is_file() and hashlib.sha256(bible.read_bytes()).hexdigest() != BIBLE_SHA256:
        errors.append("docs/DESIGN-BIBLE.md: the brief has been modified; it must stay unchanged")
    for e in errors:
        print("docs:", e)
    print(f"docs: {len(REQUIRED)} required documents, rulebook {len(rulebook)} lines, {len(errors)} problem(s)")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
