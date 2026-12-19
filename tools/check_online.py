#!/usr/bin/env python3
"""The online layer's rules that a test of the game cannot see (D-075):
- every mc_ table created in supabase/migrations has row level security on;
- the username lists the game checks (game/data/online/names.json) are the
  same as the server's (mc_name_problem in the accounts migration);
- the banner maker's lists (game/data/online/flags.json: patterns and their
  families, emblems, palette size, motto length) are the server's
  (mc_flag_problem and mc_flag_pattern_family, D-090), and the motto's rude
  words are the username lists;
- the game's server address and key are the publishable ones only.
Run by tools/check_all.py and CI."""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MIGRATIONS = ROOT / "supabase" / "migrations"
NAMES = ROOT / "game" / "data" / "online" / "names.json"
FLAGS = ROOT / "game" / "data" / "online" / "flags.json"
SUPA = ROOT / "game" / "src" / "online" / "supa.gd"


def sql_array_after(text: str, marker: str) -> list[str]:
    at = text.find(marker)
    if at < 0:
        return []
    m = re.search(r"array\[(.*?)\]", text[at:], re.S)
    return re.findall(r"'([^']*)'", m.group(1)) if m else []


def check_flags(names: dict) -> list[str]:
    problems = []
    flags = json.loads(FLAGS.read_text(encoding="utf-8"))
    rules = next((p.read_text(encoding="utf-8") for p in MIGRATIONS.glob("*_mc_flag_rules.sql")), "")
    if not rules:
        return ["no *_mc_flag_rules.sql migration"]
    m = re.search(r"select '(\{.*?\})'::jsonb ->> p_pattern", rules, re.S)
    if not m or json.loads(m.group(1)) != flags["patterns"]:
        problems.append("flags.json 'patterns' differs from mc_flag_pattern_family")
    if sql_array_after(rules, "emblems constant text[] := array[") != flags["emblems"]:
        problems.append("flags.json 'emblems' differs from mc_flag_problem")
    if f"::int > {len(flags['palette']) - 1} then" not in rules:
        problems.append("flags.json palette size differs from mc_flag_problem's colour check")
    if len(flags["palette"]) != 2 * len(flags["families"]):
        problems.append("flags.json: two shades per colour family")
    if f"char_length(v_motto) > {flags['motto_max']}" not in rules:
        problems.append("flags.json motto_max differs from mc_flag_problem")
    rude = rules[rules.find("function public.mc_text_rude"):]
    if sorted(sql_array_after(rude, "unnest(")) != sorted(names["contains"]):
        problems.append("mc_text_rude's 'contains' list differs from names.json")
    if sorted(sql_array_after(rude, "x = any(")) != sorted(names["exact"]):
        problems.append("mc_text_rude's 'exact' list differs from names.json")
    return problems


def main() -> int:
    problems = []
    sql = "\n".join(p.read_text(encoding="utf-8") for p in sorted(MIGRATIONS.glob("*.sql")))
    tables = set(re.findall(r"create table (?:if not exists )?public\.(mc_\w+)", sql))
    for t in sorted(tables):
        if not re.search(rf"alter table public\.{t}\s+enable row level security", sql):
            problems.append(f"table {t} has no 'enable row level security'")
    names = json.loads(NAMES.read_text(encoding="utf-8"))
    accounts = next((p.read_text(encoding="utf-8") for p in MIGRATIONS.glob("*_mc_accounts.sql")), "")
    if not accounts:
        problems.append("no *_mc_accounts.sql migration")
    else:
        for key, marker in (("reserved", "lower(p_name) = any("), ("exact", "folded = any("), ("contains", "unnest(")):
            if sorted(sql_array_after(accounts, marker)) != sorted(names[key]):
                problems.append(f"names.json '{key}' differs from the server's list in mc_name_problem")
        for key in ("min", "max"):
            if f"{{{names['min']},{names['max']}}}" not in accounts:
                problems.append("username length in names.json differs from the server's check")
                break
        if names["email_domain"] not in accounts:
            problems.append("email_domain in names.json differs from the sign-up trigger")
    problems += check_flags(names)
    supa = SUPA.read_text(encoding="utf-8")
    key = re.search(r'const KEY := "([^"]*)"', supa)
    if not key or not key.group(1).startswith("sb_publishable_"):
        problems.append("supa.gd: the game may only carry a publishable key (sb_publishable_...)")
    for p in problems:
        print("online:", p)
    print(f"online: {len(tables)} mc_ tables, {len(problems)} problem(s)")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
