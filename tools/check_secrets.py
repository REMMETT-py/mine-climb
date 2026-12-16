#!/usr/bin/env python3
"""Fails if anything that looks like a secret is tracked in the repository.
The game may only ever contain the Supabase PUBLISHABLE (anon) key; the service
role key and any other secret must never be committed. Run by CI."""
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SKIP_SUFFIXES = {".png", ".ogg", ".wav", ".ttf", ".otf", ".icns", ".ico", ".zip", ".exe"}
JWT = re.compile(r"eyJ[A-Za-z0-9_-]{10,}\.eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}")
PATTERNS = [
    ("Supabase secret key", re.compile(r"sb_secret_[A-Za-z0-9_-]{8,}")),
    ("private key block", re.compile(r"-----BEGIN [A-Z ]*PRIVATE KEY-----")),
    ("GitHub token", re.compile(r"gh[pousr]_[A-Za-z0-9]{30,}")),
    ("database URL with password", re.compile(r"postgres(?:ql)?://[^\s:@/]+:[^\s@/]{6,}@")),
]


def jwt_role(token: str) -> str:
    import base64
    import json
    try:
        payload = token.split(".")[1]
        payload += "=" * (-len(payload) % 4)
        return str(json.loads(base64.urlsafe_b64decode(payload)).get("role", ""))
    except Exception:
        return ""


def tracked_files() -> list[Path]:
    out = subprocess.run(["git", "ls-files", "-co", "--exclude-standard"], cwd=ROOT,
                         capture_output=True, text=True, check=True).stdout
    return [ROOT / line for line in out.splitlines() if line]


def main() -> int:
    problems = []
    for path in tracked_files():
        if path.suffix.lower() in SKIP_SUFFIXES or not path.is_file():
            continue
        rel = path.relative_to(ROOT).as_posix()
        if path.name == ".env" or (path.name.startswith(".env.") and path.name != ".env.example"):
            problems.append(f"{rel}: .env files must never be committed")
            continue
        try:
            text = path.read_text(encoding="utf-8")
        except (UnicodeDecodeError, OSError):
            continue
        for label, pattern in PATTERNS:
            if pattern.search(text):
                problems.append(f"{rel}: looks like a {label}")
        for token in JWT.findall(text):
            role = jwt_role(token)
            if role != "anon":  # only the publishable/anon JWT may ever appear
                problems.append(f"{rel}: contains a JWT that is not the publishable key (role='{role}')")
    for p in problems:
        print("secrets:", p)
    print(f"secrets: scanned {len(tracked_files())} files, {len(problems)} problem(s)")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
