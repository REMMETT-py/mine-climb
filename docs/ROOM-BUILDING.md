# How a level is built: rooms (Ruben, level 4, D-061)

Ruben played the first level 4 and called it lame: one mechanic introduced,
then the same obstacle again with new numbers, then the next mechanic. Since
then every level is built as ROOMS. This page is the method. Read it before
touching any `tools/world/<level>.py`. `mossbed.py` (level 4) and `fungal.py`
(level 5) are the worked examples.

## 1. What a room is

- One obstacle = one room with its **own layout and its own idea**: a well, a
  balcony, a flue, a slope into a gap, a chimney that breathes. Never the
  previous room again with different numbers.
- From the second room of a level on, **every room mixes** the new thing with
  something older (moss, wet rock, ash crusts, warm air, rising columns, rings,
  ropes, caps, spores...). Old mechanics come back in new combinations all the
  way to the top.
- Difficulty climbs through the level: teach rooms are generous, test and twist
  rooms tighter, the exam the hardest before the next pylon. Rest segments
  breathe (a view, a camp, a codex note).
- Vary the **shape**: shafts, switchbacks to the left, descents with a way back,
  wide gaps, pits, slopes, rides. `tools/check_variety.py` enforces it (see
  CLAUDE.md §6, "No templates with new numbers").

## 2. Hard rules

- No climbing on rock (D-029). Rock is jumped. Moss and stalks are kicked off,
  never held. Only rings, chains and ropes are gripped, with the pickaxe.
- Jump height 2.3 m; a ledge up to about 2.6 m is reachable with the air lip.
  **A pit is at least 2.8 m below everything ahead of it**, so you cannot
  hop out of a failed hole on a corner.
- Nothing floats: `tools/check_supports.py` adds drawn supports automatically
  and fails the build on a floating piece. Do not fight it, but do give big
  pieces a believable anchor in the room's art.
- Fall cost per obstacle within its segment's budget (`tools/plan/beats.py`
  `"fall"` option, capped by `FALL_MAX_M` in `tools/plan/biomes.py`).
- A skill is used only after the segment that teaches it (`beats.py` order).
- **Each level climbs its planned height** (`game/data/biomes.json`
  `height_m`), as height *differences* from wherever the previous level ends.
  Average rise per room = height_m / obstacles_target (about 3 to 4 m). No
  filler slopes to make up height: the rooms themselves must climb.
- Early levels forgive: a missed ring or jump drops you onto a step nearby.
  Later levels get harsher (Ruben). Never random, never blind.

## 3. Every room is proven by the recorder

Commands go in the room with `t.go(keys, condition, value)`;
`tools/dev/author_replay.gd` plays them in the real simulation.

- **Searches** for every timed input: `{"choose": [...]}` tries a range of
  values and keeps the middle of the working window. The window size is
  written to `tools/windows.json` and says how tight the room is.
- **`t.must_fail([...], why)`**: proves the room cannot be passed without its
  skill (no skip). It prints "needs the skill:" or "SKIP in ...".
- **`t.must_work([...], why)`**: proves the way back from a pit works. It
  prints "proven:" or "BROKEN in ...".
- `W.mark("B06", x, y)` at a level's start lets you record only that level.

## 4. Commands

```bash
# Always take the world lock: several builders share one checkout.
flock /tmp/mineclimb-world.lock tools/world/record_route.sh --from=B06            # one level, writes nothing
flock /tmp/mineclimb-world.lock tools/world/record_route.sh --from=B06 --until=B06S05
flock /tmp/mineclimb-world.lock tools/world/record_route.sh --from=B06 --show-fails
TAIL=400 flock /tmp/mineclimb-world.lock tools/world/record_route.sh --from=B06   # longer output
flock /tmp/mineclimb-world.lock python3 tools/check_variety.py
flock /tmp/mineclimb-world.lock python3 tools/check_obstacles.py
```

The full re-record (no arguments) writes the route and the windows, and is
run by whoever commits, once per release.

## 5. When a level is done

1. Every room recorded, all searches with a window, all must_fail and
   must_work proven, `--from=` the level ends "it works".
2. `check_obstacles.py`, `check_variety.py`, `check_supports.py` pass for it.
3. Its art: props, landmarks and set pieces drawn; its colour shows (the look
   is driven by height, so it shows only once the levels below are full height).
4. `docs/PROGRESS.md` ticked, `docs/CHANGELOG.md` entry.
