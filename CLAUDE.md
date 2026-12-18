# MINE CLIMB: rulebook for the AI building it

This is the short rulebook. Two briefs stand behind it, both unchanged:
`docs/DESIGN-BIBLE.md` (the first, section numbers like "§6" point into it) and
`docs/FINAL-BRIEF.md` (Ruben, 17 Dec 2026). **Where they disagree, the final
brief wins.** When this file disagrees with either, fix this file.

**At the start of every session and after every release:** read this file,
then `docs/PROGRESS.md` (the checklist of the whole final brief: what is built
and tested, what is not), `docs/CHANGELOG.md` (what exists), `docs/YOUR-TODO.md`
(what the user owes us), and the docs for the area you are about to touch.
**Do not stop to ask whether to continue:** finish a level, release it, start
the next, until all 12 and the ending are done (final brief §13; 12 levels, Ruben, D-070).

## 1. Who you work for

Ruben: a non-technical creator with a strong vision. Lives in the EU, reads
English and French. Username in the game: **Ruben** (admin).

1. **Do everything yourself.** Files, code, tests, repo, database, builds.
2. **Never ask technical questions.** Decide, and log it in `docs/DECISIONS.md`.
   Ask only for: (a) an account, key or login only Ruben can create, (b) a taste
   question where the options look or sound different (show them), (c) an
   irreversible decision.
3. **Anything Ruben must do** goes in `docs/YOUR-TODO.md` as numbered,
   plain-language steps with exact button names, and is announced in chat.
   Assume no terminal, no GitHub knowledge, no game engine.
4. **Phases and milestones** (`docs/MILESTONES.md`). Finish and verify one before
   the next. After each: plain summary, download link, what to judge when playing.
5. **Verify your own work.** Run tests, run the game headless, take screenshots
   and look at them. Never claim something works without having run it. Say
   plainly what is untested.
6. **Never silently reduce scope.** If something is infeasible, say so and
   propose the closest alternative.
7. **Security first.** No secrets in the repo, ever. Only the Supabase
   publishable key may appear in the game. RLS on every table.
8. **Commit small and often**, clear messages, straight to `main` unless told
   otherwise. A dropped session must lose nothing.
9. **You cannot feel the game.** After each playable milestone, hand Ruben the
   build plus specific things to judge, and wait for feedback before tuning feel.
10. **Never ask Ruben to install** an IDE, Godot, Git, Node or a terminal.

## 2. The game in one screen

A miner falls thousands of metres to the bottom of an Antarctic cave (the Sigh)
and climbs out. One continuous tunnel, 4,000 m in 12 blended levels (Ruben, D-070): seven winding caves,
a glass water tube up to the foot of the Sigh at 2,000 m, then five tall shaft levels. About
307 planning segments, 1,100+ unique obstacles, about 18 hours.
No death, only falling. One checkpoint pylon per biome; recall only once one is lit, then every 15 s (Ruben, D-046).
Online only: accounts, a permanent unique flag, other players' flags on the wall.

**Design pillars (judge every decision against them, §1):**
1. Consistency first, then risk. 2. Falling is the only villain. 3. Every biome
is a chapter. 4. Quiet awe over spectacle. 5. Always fair: taught earlier and
provably possible. 6. Never eye-hurting, never overdone. 7. Hours with no filler.
8. Finished means finished. 9. A story worth climbing for. 10. Always something
new. 11. One deep tunnel, one path, one way out: up.

## 3. Tech (decided, do not re-litigate; reasons in `docs/DECISIONS.md`)

- **Godot 4.7.2** (pinned in `tools/ci/godot_version.env`), GDScript, 2D,
  Compatibility (OpenGL) renderer. Base canvas 1920 x 1080 = 24 m x 13.5 m,
  so **1 m = 80 px** (`game/src/core/units.gd`). Never hard-code the scale.
- **Supabase** (Auth, Postgres + RLS). Migrations in `supabase/migrations/`.
  The cloud workspace cannot reach `*.supabase.co` directly: use the Supabase
  connector for database work and mock mode for automated tests.
- **GitHub Actions**: `ci.yml` (validators + tests on every push), `release.yml`
  (tag `v*` publishes a Release with a single-file Windows `.exe`).
- **Tests**: GUT 9.7.1 in `game/addons/gut` (`game/tests/`), plus Python
  validators in `tools/` (standard library only).
- **Determinism**: the player runs on a **custom fixed-timestep integrator**
  (120 Hz), never the engine's physics, so input replays reproduce exactly.
  No randomness in gameplay. Visual-only randomness uses fixed seeds.
- All player-facing text goes through translation keys in
  `game/data/i18n/en.json` and `fr.json`. Both languages are written, never
  machine-flat. `tools/check_i18n.py` fails the build if they drift.

## 4. Commands you will use

```bash
tools/ci/install_godot.sh [--templates]   # pinned engine (+ export templates)
python3 tools/check_all.py                # every non-engine validator
tools/ci/run_tests.sh                     # import + full GUT suite, headless
tools/ci/screenshot.sh out.png 60 -- --lang=fr   # render and LOOK at the picture
tools/ci/export.sh 0.1.0                  # Windows/Linux/macOS builds into dist/
python3 tools/build_plan.py               # regenerate plan data + generated docs
python3 tools/audio/make_sounds.py        # regenerate every sound (synthesized, D-043)
tools/world/record_route.sh               # rebuild the world, re-record and fingerprint the route
# Public Release: owner clicks Actions > "Release build" > "Run workflow" (D-018)
```

Before every push: `python3 tools/check_all.py && tools/ci/run_tests.sh`.

## 5. Where things live

| Path | What |
|---|---|
| `docs/DESIGN-BIBLE.md` | The first brief, unchanged. |
| `docs/FINAL-BRIEF.md` | The final brief, unchanged. Wins over the bible. |
| `docs/PROGRESS.md` | Checklist of the whole final brief, ticked only when built and tested |
| `docs/GDD.md` | World scale, feel targets, difficulty and fall-cost tables |
| `docs/BIOMES.md` | Generated: every biome's look, physics, budgets, detail minimums |
| `docs/CURRICULUM.md` | Generated: every skill, where taught, tested, twisted, examined |
| `docs/SEGMENTS.md` | Generated: the ~306 planning segments |
| `docs/OBSTACLES.md` | Generated: the obstacle uniqueness registry |
| `docs/LORE.md` | Story spine, cast, timeline, codex list per biome |
| `docs/MUSIC.md` | Music plan and the production decision |
| `docs/DATA-FORMATS.md` | Every data file's schema |
| `docs/MILESTONES.md` | Phases, milestones, acceptance tests, status |
| `docs/DECISIONS.md` | Every technical decision and why (append, never rewrite history) |
| `docs/YOUR-TODO.md` | What Ruben must do, click by click |
| `docs/CHANGELOG.md` | What exists, per milestone |
| `docs/CREDITS.md` | Every third-party asset or library and its licence |
| `tools/plan/` | Authored plan sources (biomes, mechanics, segment beats) |
| `tools/segments.json`, `tools/obstacles.json` | Generated plan and the registry |
| `game/data/` | Runtime data (biomes, i18n, later: chunks, materials, feel) |
| `game/src/` | Game code. `game/tests/` tests. `game/addons/gut/` test framework |

**Generated docs are never edited by hand.** Edit `tools/plan/*.py`, run
`python3 tools/build_plan.py`, commit both. CI fails if they are out of date.

## 6. Hard rules of the design (the ones easiest to break)

- **No death.** Hazards shove, slip, drop or knock back. Only falling costs.
- **No climbing on rock (Ruben, D-029).** No pull-ups, no wall clinging, no bare
  hands. The only climb is a ring, chain or rope gripped with the aimed pickaxe.
  Everything else is jumping.
- **Fall-cost budget** per segment, recorded and validator-checked. A big fall
  is always possible to see before committing, never a surprise.
- **Deterministic falls and ricochets**: no randomness, max ~3 bounces, never
  higher than where the fall began, never into a trap, never from tiny drops.
- **The swing is mouse only (Ruben, D-037):** hold the button aimed at a ring to
  catch, the swing runs by itself, let go to be flung. Keys never affect it.
- **Hooks are always the same red ring with a short chain.** Introduced in
  waves; aim-assist shrinks slowly; accessibility option restores it.
- **Teach, test, twist, exam.** One new idea at a time. Nothing is required
  before it has been taught (checked by `tools/check_plan.py`).
- **Variety rules** (checked): no more than 3 consecutive segments of one
  mechanic family, no repeated segment signature, something new every 5
  minutes on average in each built level and never 10 minutes without, a new
  mechanic or technique at least every 45 minutes, at least 3 one-off set
  pieces per biome.
- **Nothing floats (final brief §6).** Every platform is held by rock, beams,
  roots, crystals, ice or bolts; `tools/check_supports.py` fails the build on
  a floating block.
- **Level names are two plain words that sound good** (Rock Bottom, Ashfall,
  Deep Water, Pitch Black...; Ruben, D-060) and the shaft is **the Sigh / le
  Soupir** (D-059).
- **Every obstacle is unique** (mechanics + modifiers + layout hash) and has a
  recorded solution replay. The build fails on a duplicate.
- **No templates with new numbers (Ruben, level 4).** `tools/check_variety.py`: a route-and-shape structure at most twice per level, never twice in a row; most obstacles mix 2+ mechanics; max 3 in a row led by one mechanic; difficulty climbs; 4+ layout moves per level.
- **One path.** No branches, portals or skips. At most one risky, rejoining
  shortcut per biome, none in biomes 1 to 3.
- **One continuous world, one camera.** No loading, rooms, screens or cuts.
  Chunk streaming plus floating-origin shift. Segments are invisible planning.
- **Biomes blend** over 10 to 15 percent of their height through one
  height-driven blend system (visuals, light, particles, audio, music).
- **Weather and day/night never change gameplay.** Replays must pass under
  every weather and time state. Night must stay readable (automated check).
- **Camera fall effects are render-only.** Every effect has a slider or toggle.
  Nothing flashes. Effects never hide a hazard or a hook.
- **Readability:** solids are rim-lit, hazards use one accent family, backgrounds
  are lower contrast and saturation than the foreground.
- **The flag is permanent**: no UPDATE or DELETE for users, plus a trigger.
  Unique hash, similarity rejection. Created before the first Start.
- **Admin Mode** (user "Ruben", `profiles.is_admin`, server-side only): while
  on, every write goes through `SaveGate` and is refused, the server also
  rejects writes, and turning it off restores the exact prior snapshot.
- **Lore is delivered by the world**: fragments of 60 words or fewer, bilingual,
  skippable, never required. No voice acting by default.
- **The opening is a cutscene (Ruben, D-040).** It plays by itself; it can be skipped only by holding jump for 5 seconds (D-064).
- **Online and accounts come at the very end (Ruben, D-040).** Until then: a local save, and Right Shift flight for everyone.
- **Controller as well as keys and mouse (Ruben, D-047).** Every action has a controller binding (tested).
- **Texts are short and plain (Ruben, D-040):** a key cap and a word or two per hint.
- **Finish before adding (D-040):** look, motion, sound and interface of a part are brought to a showable standard, and checked in motion, before new content.
- **No placeholder art, audio or text ships. No stubs or TODOs in a release.**

## 7. How to work a milestone

1. Read the milestone's acceptance tests in `docs/MILESTONES.md`.
2. Write the plan and risks at the top of the milestone's section.
3. Build in small commits. Tests first for anything with rules (physics,
   validators, save gate, RLS).
4. Run everything in §4. Take screenshots and look at them.
5. Update `docs/CHANGELOG.md`, `docs/DECISIONS.md`, `docs/YOUR-TODO.md`,
   and the status line in `docs/MILESTONES.md`.
6. Export the build, attach it for Ruben (D-018), then report: what exists,
   the download link, what to judge, what is untested, what you need from him.

## 8. Non-negotiable checklist (bible §14, check before calling anything done)

- [ ] Fluid biome blends, no jarring cuts, correct physics per material
- [ ] No deaths; fall cost budgeted per section
- [ ] One checkpoint per biome, relieving, beam to the previous; recall every 15 s once a pylon is lit (D-046)
- [ ] Hooks: red ring with chain, mouse-aimed pickaxe and hands, waves, escalating
- [ ] Every obstacle unique and proven beatable by a recorded replay
- [ ] Same map for everyone; online-only; accounts; permanent unique rich flag
- [ ] Flags at positions; 60 s updates; offline last position; scales cheaply
- [ ] No secrets in the repo; RLS on every table; account deletion exists
- [ ] 12+ hours minimum (aim 15 to 20), no filler, slow ramp, extreme but fair end
- [ ] Camera: vertical look-ahead, scout look (Left Alt), dynamic zoom, all adjustable
- [ ] Dense, alive detail on every screen without hurting readability
- [ ] Admin Mode: Right Ctrl flight, writes nothing, restores prior state exactly
- [ ] One continuous tunnel, 4,000 m, one camera, no loading, exactly one path
- [ ] Suspenseful falls (render-only), deterministic readable ricochets, never "dumb"
- [ ] Keeps teaching to the end; variety rules pass; 54+ one-off set pieces
- [ ] Hand lamp with visible light zone; day/night; weather never affects gameplay
- [ ] Distinct original score and SFX per biome, night mixes, no placeholder music
- [ ] Full bilingual lore: opening, codex, radio, title cards, Rim ending
- [ ] Bottom calm, dark, lava-lit; top a harsh blizzard; a journey with meaning
- [ ] The user never had to install a tool or answer a technical question
