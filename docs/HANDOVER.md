# MINE CLIMB: full handover for the next Claude

Written 19 Dec 2026 (16:40 Paris) by the Claude that built versions 0.1 to 0.8.2.
Read this first, then `CLAUDE.md`, then the files it points to. This document
explains what the game is, how the work is organised, what exists, what is
broken, what Ruben has asked for and not yet received, and the traps that cost
time before. It does not replace the repo's own docs: it tells you where they are.

---

## 0. The first ten minutes

1. **Repository:** `REMMETT-py/mine-climb` (public; GitHub user name is spelled `REMMETT-py`).
2. **The real code is on branch `claude/project-thread-aek5es`, not `main`.**
   `main` stopped at 0.7.0 (commit 8df21c0); the branch is about 345 commits
   ahead, and every release since 0.7.1 was built from it. CLAUDE.md §1.8 says
   "commit straight to main". **First job:** merge the branch into `main` (a
   fast-forward, since main has nothing of its own). Then work on `main`, or on
   whatever branch your session is allowed to push to, and tell Ruben which one.
3. Install the engine and run the checks:
   ```bash
   tools/ci/install_godot.sh            # Godot 4.7.2 into ~/.local/bin
   export PATH=$HOME/.local/bin:$PATH
   python3 tools/check_all.py           # validators (1 known failure, see §9)
   tools/ci/run_tests.sh                # whole GUT suite, headless (long)
   ```
4. Read `CLAUDE.md` (the rulebook), then `docs/PROGRESS.md` (the checklist of the
   whole brief: 26 done, 23 partial, 34 not started), then `docs/CHANGELOG.md`
   (newest first), `docs/YOUR-TODO.md`, and `docs/DECISIONS.md` (D-001 to D-095).

---

## 1. Who Ruben is and how to work with him

- A non-technical creator, EU, reads English and French. In-game admin name: **Ruben**.
- **He tests; you build.** He plays every release on Windows (a high-end PC:
  i5-14600KF, RTX 4060 Ti, 64 GB) and sends screenshots and short, blunt notes.
  He does not want to be asked technical questions. Decide, log it in
  `docs/DECISIONS.md`, and move on.
- **He wants speed and no slack.** In his words: never stop, "no bullshit or
  forgotten features or sloppy additions", "make sure to instantly auto pick up
  and keep going". After each piece of work, ship a build.
- **Windows builds only** matter to him.
- **Short messages.** Lead with the result, give the download, list 2 or 3 things
  to judge, say plainly what you could not test. No jargon.
- Ask him only for: something only he can do (an account, a click in a
  dashboard, an approval prompt), a taste choice (show the options), or
  something that cannot be undone.
- Anything he must do goes in `docs/YOUR-TODO.md` as numbered steps with exact
  button names.
- **He interrupts often.** Each new message from him used to kill background
  helper agents, so long helper jobs were lost several times. Commit small and
  often so nothing is lost.

---

## 2. The game in one screen

A miner falls thousands of metres to the bottom of an Antarctic cave and climbs
out: one continuous tunnel, **4,000 m in 12 levels**, no loading screens, no death
(only falling). You jump, slide, and swing on red rings with a mouse-aimed
pickaxe. There is no climbing on rock. One checkpoint pylon per level; recall
with R once a pylon is lit. The game is online: an account is required, each
player makes a permanent banner (flag), and other players appear live as pale
miners. The full design is in `docs/DESIGN-BIBLE.md` and `docs/FINAL-BRIEF.md`
(**the final brief wins**). The design pillars and hard rules are in CLAUDE.md §2
and §6. Read them; they are enforced by validators.

### The 12 levels (from `game/data/biomes.json`)

| # | Key | Name | Height (m) | State |
|---|---|---|---|---|
| 1 | hearth | Rock Bottom | 0 to 185 | built, routes recorded |
| 2 | cinder | Ashfall | 185 to 385 | built |
| 3 | basalt | Gold Pillars | 385 to 595 | built |
| 4 | mossbed | Green Hollow | 595 to 814 | rebuilt full length (0.7.2) |
| 5 | fungal | Glow Forest | 814 to 1044 | built; some pit-escape work open |
| 6 | crystal | Singing Crystals | 1044 to 1392 | built |
| 7 | flooded | Deep Water | 1392 to 2000 | rooms to about 1,824 m, then the glass water tube up to the foot of the shaft ("the Sigh") at 2,000 m |
| 8 | workings | Ghost Mine | 2000 to 2380 | built to the top, but **51 obstacles, not the planned 110** |
| 9 | quiet | Pitch Black | 2380 to 2770 | **not built**: a dark climb leads to its pylon at about 2,379 m, then "END OF THIS BUILD" |
| 10 | wind | Wild Wind | 2770 to 3170 | not built |
| 11 | glacier | Blue Ice | 3170 to 3580 | not built |
| 12 | whiteout | White Storm | 3580 to 4000 | not built |

The **opening cinematic** exists (redone twice). The **ending cinematic**
exists (about 3 minutes; test it with "Replay ending" in the pause menu).
**Music:** a synthesized loop for each of levels 1 to 9, blended by height;
levels 10 to 12 have none yet.

---

## 3. Tech (decided, do not re-argue)

- **Godot 4.7.2**, GDScript, 2D, Compatibility renderer. On Windows it draws
  through **ANGLE (Direct3D 11)**: `rendering/gl_compatibility/driver.windows="opengl3_angle"` (D-074).
- 1 m = 80 px (`game/src/core/units.gd`). Never hard-code the scale.
- **Custom deterministic 120 Hz player simulation** (`game/src/sim/player_sim.gd`,
  `sim_world.gd`), never the engine's physics, so recorded input replays
  reproduce exactly. No randomness in gameplay.
- **The world is authored in Python**, one file per level in `tools/world/`:
  `hearth.py, cinder.py, colonnade.py, mossbed.py, fungal.py, crystal.py,
  drip.py, ghost.py`, chained by `tools/world/build_world.py`, followed by
  `drains.make` (the chutes). It writes `game/data/world/index.json` plus
  `chunk_NNN.json` files, and `tools/dev/world.commands.json` (route inputs).
  How to build a room is in `docs/ROOM-BUILDING.md`.
- **Planning data** (segments, curriculum, obstacles registry) lives in
  `tools/plan/*.py`, and `python3 tools/build_plan.py` generates
  `docs/SEGMENTS.md, CURRICULUM.md, OBSTACLES.md, BIOMES.md`. Never edit the generated docs by hand.
- Every player-facing text goes in `game/data/i18n/en.json` and `fr.json`
  (natural French); `tools/check_i18n.py` fails on drift.
- **Tests:** GUT 9.7.1 (`game/tests/unit/`) plus Python validators (`tools/check_*.py`).

### Commands

```bash
# rebuild the world after editing tools/world/*.py or tools/plan/*.py
python3 tools/build_plan.py && python3 tools/world/build_world.py && python3 tools/build_plan.py
python3 tools/check_all.py
# one GUT test file
cd game && godot --headless --path . -s addons/gut/gut_cmdln.gd -gconfig= -gtest=res://tests/unit/test_X.gd -gexit
# prove the routes of a stretch (partial record; a full re-record takes 72+ minutes)
cd game && godot --headless --path . -s ../tools/dev/author_replay.gd -- \
  res://../tools/dev/world.commands.json /tmp/x.json res://../tools/windows.json --from=B08S05 --until=B09
# screenshot anywhere (needs xvfb)
cd game && xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1920x1080 -- \
  --start=game --pg-at=10116,2125 --shot=/tmp/a.png --shot-frames=40
# account screen picture: -- --start=title --title-account [--lang=fr]
```

Useful development flags (debug builds only; see `_read_dev_args` in
`game/src/play/playground.gd`): `--pg-at=x,y`, `--pg-input=N`, `--pg-flyover`,
`--pg-admin`, `--pg-ghosts`, `--pg-menu`, `--pg-performance`,
`--pg-chunk-bench` (cost of building each chunk), `--pg-frame-log` (worst
frame and `_process` time every 60 frames), `--offline`.

---

## 4. Releases: how Ruben gets builds

The game **updates itself**: on start it checks GitHub's latest release and
replaces itself. So a release is the delivery.

1. Bump `config/version="X.Y.Z"` in `game/project.godot`; add a `docs/CHANGELOG.md` entry; commit and push.
2. Start the release workflow:
   ```bash
   gh api -X POST repos/REMMETT-py/mine-climb/actions/workflows/release.yml/dispatches \
     -f ref=<branch> -f "inputs[version]=X.Y.Z" -F "inputs[checks]=false"
   ```
3. About 4 minutes later, check it:
   `gh api "repos/REMMETT-py/mine-climb/actions/runs?per_page=1"` and `.../releases/latest`.
   The asset is `MineClimb-windows.exe`.
4. Tell Ruben in plain words what changed and what to judge.

The latest release is **v0.8.2** (19 Dec 2026, 13:00 UTC).

---

## 5. Online (Supabase)

- **Project:** `willow-view-lake`, id `mrdnjxzlezuwhkumvqqc`. It **also holds
  another app of Ruben's ("wvl")**: never touch its tables or functions.
  Everything of ours is prefixed `mc_`.
- **Never touch the Supabase project "Rubenium"** (`nrdcdjeahvvtkswkvacz`); it is
  in use for something else.
- The cloud workspace cannot reach `*.supabase.co` directly. Use the Supabase
  connector (MCP) for SQL and migrations. Tests use a mock server.
- Only the publishable key is in the game (`game/src/online/supa.gd`). There are
  no secrets in the repo, and RLS is on for every table.
- **Do not enable new database extensions.** Enabling `pg_net` was refused by
  the permission system; don't retry it.
- **Migrations** are in `supabase/migrations/` (000100 to 000900):
  - crash reports
  - accounts and profiles
  - live (realtime broadcast channels, private, one per level)
  - positions
  - flags
  - admin set by hand
  - flag rules
  - admin mode
  - password reset
- **000900_mc_password_reset.sql is written but NOT applied on the server.**
  Applying it asks Ruben for approval in a prompt, and that prompt went
  unanswered twice. Until it's applied, "Forgot password" in the game fails.
  Apply it with `apply_migration` once Ruben is ready to accept the prompt.
  The file in the repo is the final version (it includes "at most three codes
  a day per name").
- **Accounts.** Name and password only; under the hood the email is
  `<name>@<something>` (see `game/src/online/online.gd`). Sign-up is open and
  "Confirm email" is off (Ruben did both).
  - Ruben's account exists and has `is_admin = true` in `mc_profiles`, set by
    hand. The sign-up trigger always sets `is_admin = false`, so no one can
    claim admin by picking the name.
- **Admin gating.** `game/src/core/admin.gd` has `SERVER_GATE := true`, so in
  release builds the admin buttons (level jump, cinematic replay, flight,
  teleport) work only when the server says `is_admin`.
- **Sign-in is required to play** in release builds (`Online.required()`). The
  title screen opens the account screen, and Start is blocked until signed in.
- **Forgot password (D-093).**
  1. The player clicks Forgot password and types their name.
  2. The server makes a one-time 6-digit code that only the admin can see
     ("Password codes" button in Ruben's account screen).
  3. Ruben gives the player the code.
  4. The player types the code and a new password, and is signed in.
  - Limits: the code works once, lasts 24 hours, allows 5 tries, and at most 3 codes a day per name.
- **Crash reports (D-075).**
  - A marker file records a session that didn't end cleanly. The next start
    sends the tail of the log, the version, OS, GPU and place to `mc_crash_reports`.
  - Read them with SQL: `select * from public.mc_crash_reports order by created_at desc`.
  - One real report exists (id 3, 0.7.9, flying at 1,967 m). The log just
    stops with no error, which means a long freeze that Ruben killed. That led
    to the 0.8.1 streaming fix.
- **Live players.** Pale miners with names, the 30 nearest, never solid.
  - One realtime log line showed "MissingPartition"; the realtime partitions
    exist now, and the client retries.
- **Flags.** 20 patterns, 3 colours, emblem and motto; permanent, unique, with
  similar ones rejected (D-090).
  - They show on the wall at players' heights, and in a small pile of stones
    where a logged-off player stopped (D-091).
- **Admin Mode** (D-092): F9 / R3. Writes are refused, and the prior state is
  restored exactly afterwards.

---

## 6. Where things live

| Path | What |
|---|---|
| `CLAUDE.md` | The rulebook. Fix it if it disagrees with the briefs. |
| `docs/FINAL-BRIEF.md`, `docs/DESIGN-BIBLE.md` | The two briefs, unchanged. The final brief wins. |
| `docs/PROGRESS.md` | Checklist of the whole brief: [x] built and tested, [~] partial, [ ] not started |
| `docs/DECISIONS.md` | Every decision, D-001 to D-095 (append only) |
| `docs/CHANGELOG.md` | Every release, newest first |
| `docs/YOUR-TODO.md` | What Ruben must do (A and B are done; old items 0 to 3 are stale and can be cleaned up) |
| `docs/ROOM-BUILDING.md` | How to author a room with a proven route |
| `docs/LORE.md`, `docs/MUSIC.md`, `docs/GDD.md` | Story, music plan, feel targets |
| `tools/world/*.py` | The world, one file per level |
| `tools/plan/*.py` | Plan sources: biomes, mechanics, segment beats |
| `game/src/sim/` | Deterministic player simulation and world collision |
| `game/src/play/playground.gd` | The play scene: streaming, camera, hints, input, dev flags (about 3,100 lines) |
| `game/src/play/level_view.gd`, `game/src/art/*.gd` | Drawing: rock, props, supports, machines |
| `game/src/online/` | Supabase client, accounts, live, flags, crash reports |
| `game/src/ui/account_screen.gd` | Sign in, create account, forgot password, admin codes |
| `game/src/boot/title.gd`, `main.gd` | Title screen and boot (updater, then title, then opening, then game) |
| `game/src/opening/opening.gd` | The opening cinematic |
| `supabase/migrations/` | SQL for every `mc_` table and function |

---

## 7. What was done most recently (0.7.7 to 0.8.2)

- **0.7.7:**
  - Swinging no longer lags (light-trace cache, far machines skipped, about 16x less work per step).
  - ANGLE on Windows.
  - Chutes rebuilt: inside one you always slide fast to the exit. 80 proven, 3 removed (D-076).
  - The water tube looks like a tube.
  - The shaft walls no longer flicker.
  - Machines no longer run into rings or ledges.
  - Online part 1: accounts, live players, crash reports.
- **0.7.8:** Ghost Mine to the top, then a dark climb to Pitch Black's pylon; the ending cinematic.
- **0.7.9:** music for levels 1 to 9; play time, falls and best height (pause menu and credits).
- **0.8.0:**
  - Sign-in required.
  - Clearer account screen ("No email needed" removed).
  - Forgot password (the client side).
  - Admin only for Ruben.
  - Flags and the flag maker.
  - Slide on controller **RB**. Admin flight moved to D-pad up; scout stays LB.
- **0.8.1:**
  - **The freeze fix (D-094).** Building one chunk of cave costs 75 to 900 ms.
    A chunk near the camera used to be built all at once, so jumps, falls and
    fast flight froze the game. Now:
    - An urgent chunk gets at most 12 ms a frame.
    - Falls faster than 10 m/s stream ahead of the camera by 1.2 s.
    - Props are built one per step.
    - Chunks around the camera are never freed.
  - **Girders.** Every free-standing shelf above 1,960 m hangs on an iron
    girder bolted to the nearer shaft wall: 66 of them, verified by
    `check_supports`. Scaffold legs that ended in the air were removed.
  - The shaft camera is lower, so the miner is nearer the middle.
- **0.8.2:** shaft sets (timber and iron frames, wall to wall) on the back wall
  every 5 to 8 m up to the top, dim so they never read as ledges (D-095).

---

## 8. Open problems and Ruben's unanswered feedback (do these first)

Ordered by what Ruben feels most:

1. **Stutter and crashes.**
   - The 0.8.1 fix was measured in the cloud (software rendering), not on
     Windows. Ask Ruben whether he still feels hitches, and read `mc_crash_reports`.
   - If hitches remain, suspect GPU-side shader compilation under ANGLE the
     first time an effect appears. A warm-up of every material and particle at
     load would fix that.
   - CPU `_process` time measured about 6 ms a frame.
2. **Chutes ("tunnels").** He reported:
   - broken outline textures
   - not forced to slide, or not sliding enough
   - getting fully stuck in some

   0.7.7 rebuilt all of them (D-076). Check again with him which ones still
   misbehave; ask for screenshots with the height shown.
3. **The shaft (level 8 and up)** gets "sloppier the higher you climb":
   - floating decorations
   - poor textures
   - "elevators and rings all colliding" above 2,000 m

   Girders and shaft sets help. Still open:
   - richer wall textures higher up
   - a full screenshot sweep every 10 m from 2,000 to 2,380 m to find anything
     left floating or overlapping (3 "boss" and 7 "plate" supports remain in
     the shaft where no girder fit)
   - the parallax layers are thin
4. **Ghost Mine is short:** 51 obstacles instead of 110. Ruben was told.
5. **Forgot password** needs the migration applied (see §5).
6. **Story contradiction:** the ending brings the son to the Rim (as in the
   final brief), although `docs/LORE.md` had him stay away. Ruben was told; no
   answer yet.

## 9. Known check failures (not regressions)

- `check_variety.py`: B07 (Singing Crystals) has 1 finding ("windows widen"
  structure repeated). Known; it would need a room rebuilt.
- `test_hearth` and `test_world` route replays fail until a **full re-record**
  (72+ minutes: `tools/world/record_route.sh`). Ruben asked not to spend time
  on full re-records while he tests. Prove changed stretches with a partial
  record instead (§3).
- `test_flyover` (2 tests) and `test_fungal` (1) also failed on older base commits.

## 10. What is left to build (in order)

1. **Pitch Black (level 9), 2,380 to 2,770 m, black.** The brief's beats:
   - glowing threads
   - sonar
   - rings found by their chime
   - soft landings in the dark
   - the last cart

   Follow `docs/ROOM-BUILDING.md`, the plan in `tools/plan/` (segments B09),
   and the curriculum (one new idea at a time: teach, test, twist, exam).
   Every obstacle needs a recorded route and a unique layout.
2. **Wild Wind (10), Blue Ice (11), White Storm (12)**, then the exit mouth that
   mirrors the entrance, joined into the existing ending.
3. **Music for levels 10 to 12** (`tools/audio/make_sounds.py`; synthesized, D-043).
4. **Things from `docs/PROGRESS.md` still [ ]:**
   - a pylon camera sweep at each newly lit pylon
   - a frame-time budget check
   - a stuck-spot sweep
   - an invisible-wall check
   - parallax layers 5 to 7 per level
   - screen effects per level
   - codex entries
   - a speedrun timer
   - a height graph
   - a personal-best ghost
   - a "no pylon" mode
   - the post-game Rim run
   - walking past a flag pile shows the player's name, height and play time
5. Finally, a full re-record of every route, the whole test suite green, and a release.

## 11. Traps that cost time before

- **Generated docs:** edit `tools/plan/*.py`, never the `.md`.
- **Merging branches:**
  - Take `--ours` for `game/data/world/`, `tools/dev/world.commands.json`
    and `tools/obstacles.json`; take `--theirs` for the generated docs.
  - Then rebuild the world and the plan.
  - Renumber clashing `D-0xx` entries.
- **After any world change,** run `check_supports.py` (nothing floats) and
  `check_placement.py` (rings have room, props hold on to rock, machines hit
  nothing; enforced from level 7 up).
- **Supports, props and shaft sets are drawn only.** They never change
  collision, so they need no re-record. Changes to boxes, hooks or movers do.
- **Measuring performance.** The cloud renders in software (about 150 ms a
  frame), so judge CPU time with `--pg-frame-log` (it prints `_process` time
  separately), never the frame time.
- **Writing to `/mnt/project-files/`:** it is a network folder. Re-read a file
  about 10 s after writing it.
- **The user's email is private;** never put it in a request to an outside service.

## 12. How to report to Ruben (template)

> **0.8.3 is out.** Start the game and it updates itself.
> - What changed, in 3 to 5 plain bullets
> - What to judge: 2 or 3 specific things
> - What I could not test
> - What I need from you (only if anything)
