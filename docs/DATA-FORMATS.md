# Data formats

Every data file, what it holds, and who writes it. Heights are metres above the landing site, y up. Times are expected minutes for an average first-time player. Formats marked *planned* are fixed here so later phases build to them; their files do not exist yet.

## Exists now

### `game/data/biomes.json` (generated; read by the game)
```
{ version, unit: {px_per_m, view_w_m, view_h_m}, total_height_m, total_expected_min,
  total_obstacles_target, total_segments, rim_y_m,
  language: {hook_ring, hook_ring_highlight, hazard_accent, hazard_motif, solid_rule, background_rule},
  biomes: [ { id "B07", index, key, name_en, name_fr, title_card_en, title_card_fr,
              y0_m, y1_m, height_m, time_target_min, obstacles_target, segments, first_segment, last_segment,
              difficulty_base, fall_cost_max_m, big_drop_max_m, checkpoint_y_m,
              blend_in_m, blend_out_m, blend_zone_above [y0, y1] | null, aim_assist_ring_radii,
              detail_min {far, mid, near}, palette {far, mid, near, solid, rim, glow, fog, stone},
              materials [{name, behaviour}], weather [states], meaning, mood, look, story, signature,
              lighting, sky, weather_note, particles, life, animation, dressing {far, mid, near},
              postfx, ambience, music, blend_to_next } ] }
```

### `tools/segments.json` (generated)
```
{ version, total_segments,
  segments: [ { id "B07-S14", biome, index, name, purpose teach|test|twist|exam|set|rest, role,
                family, uses [item ids, primary first], teaches [item id], modifiers [ids], signature,
                y0_m, y1_m, height_m, expected_min, t0_min, difficulty 1..100, fall_cost_m, big_drop,
                obstacles, checkpoint, set_piece "SP-0701" | null, bible_seed 1..30 | null,
                shortcut | null, secret | null, landmark | null, novelty [strings], idea } ] }
```

### `tools/curriculum.json` (generated)
```
{ version, families {id: label}, modifiers {id: label}, full_chain_kinds [kinds],
  items: [ { id, kind move|concept|optional|technique|mechanic|hook|physics, family, biome,
             name, description, taught_in, tests [], twists [], exams [], other_uses [], callbacks [] } ] }
```

### `tools/obstacles.json` (hand-maintained registry; grows as biomes are built)
```
{ version, built_biomes ["B01", ...],
  obstacles: [ { id "B07-S14-O02", biome, segment, name?, mechanics [item ids], modifiers [ids],
                 difficulty, fall_cost_m, layout_hash (12+ hex, from the obstacle's layout data),
                 replay "game/data/replays/B07-S14-O02.json" } ] }
```
Signature = sorted mechanics + sorted modifiers + layout hash. `tools/check_obstacles.py` fails the build on a duplicate signature, a duplicate layout hash, a missing replay, an untaught mechanic, or a fall cost above the segment's budget. The first listed mechanic is the obstacle's primary one, and `area` [x0, y0, x1, y1] is where it sits.

### Variety check and its fixtures (`tools/check_variety.py`, `tools/tests/fixtures/*.json`)
`tools/check_variety.py` reads the registry, the route (`tools/dev/world.commands.json`: each obstacle's commands run from its `labels` index to the next), the chunks, `tools/windows.json` and `tools/segments.json`, and gives each obstacle a structural signature that ignores numbers: `route verbs | rings n | vents n | movers n | kicks n | shape | materials`, for example `R RJ R@wall LJ L@wall RJ R@land R | rings 0 | vents 0 | movers 0 | kicks 2+ | shaft | moss`. Route verbs are keys + condition kind, waits dropped, repeated blocks collapsed; proofs (`must_fail`, `must_work`) are skipped and searches (`choose`) read as their `do`. Its rules and thresholds are the constants at the top of the script. A fixture is one level frozen with `python3 tools/check_variety.py --root <checkout> --bundle B04 <file>`:
```
{ registry {built_biomes, obstacles [...]}, commands {labels, commands}, geometry {boxes, ramps, hooks, vents, movers},
  windows {obstacle id: [{n, ...}]}, segments [...], biomes [{id, obstacles_target, ...}] }
```
`old_level4_50b892b.json` is the repetitive level 4 from commit 50b892b; its test must keep failing.

### `game/data/i18n/en.json`, `fr.json`
Flat objects: `"UPPER_SNAKE_KEY": "text with {placeholders}"`. Same keys and placeholders in both.

### `tools/ci/godot_version.env`
The pinned engine version and the official SHA-512 checksums of the editor and the export templates.

### Feel config: `game/data/feel.tres` (since 0.1.0)
One Godot resource (`Feel`, `game/src/sim/feel.gd`) holding every movement value in `GDD.md` section 3. The file lists only values that differ from the defaults in the script; nothing else in the code holds a feel number. Later milestones add fall bands, ricochets and hook values to the same resource.

### Collision level: `game/data/playground.json` (since 0.1.0; the test shaft only)
```
{ version 1, name, bounds [x0, y0, x1, y1], spawn [x, y], finish [x0, y0, x1, y1],
  boxes [[x0, y0, x1, y1]...],      axis-aligned rock, metres, y up
  ramps [[x0, y0, x1, y1]...],      sloped floors: the walkable line from (x0, y0) to (x1, y1), x0 < x1
  veins [{ at [x, y], r 0.35, hits 2, value 1 }],   mineable, never solid; value = minerals for the bucket
  hooks [{ at [x, y], r 0.45, chain 2.0 }],          red rings: ring radius, length of the chain below it
  stones [[x, y]...],                                rest points for R in the test shaft
  signs [{ at [x, y], key "PG_SIGN_..." }] }   hint text, bottom centre of the text, translation key
```
A ramp is only a surface seen from above. Its tall end must be closed by boxes, so nobody can get inside it (tested). The real world chunks (below) will carry the same two primitives plus materials and prefabs.

### Replays: `game/data/replays/<name>.json` (since 0.1.0)
```
{ version 1, hz 120, spawn [x, y], runs [[count, keys, aim]...] }
```
One input record per simulation step, run-length encoded. `keys` is a bit field (1 left, 2 right, 4 up, 8 down, 16 jump, 32 swing, 64 context action); `aim` is the mouse angle from the miner's shoulder in 1/1024 of a turn, 0 = right, counter-clockwise. `<name>.sha256` beside it is the fingerprint of every position the replay produces; a test fails if movement changes without the fingerprint being updated in the same commit. Replays are authored with `tools/dev/author_replay.gd` from a short "hold these keys until..." script (`tools/dev/*.commands.json`). Per-obstacle replays (Phase 4) add the obstacle id and an expected end position.

## Planned

### Materials: `game/data/materials.json` (Phase 1)
```
{ materials: [ { id "moss", friction, grip_wall bool, bounce, absorb bool, ricochet bool,
                 crumble_after_s | null, restore_after_s | null, slide_min_slope_deg,
                 pick_catch bool, footstep_sfx, land_sfx, particle, first_biome } ] }
```

### World index and chunks (since milestone 1.8)
A world is `index.json` `{version, name, biome, bounds [x0, y0, x1, y1], spawn [x, y], chunks ["chunk_000.json", ...]}` plus one file per 32 m chunk: `{y0, y1, biome, boxes [[x0, y0, x1, y1, material?]], ramps [[x0, y0, x1, y1]], hooks [{at, r, chain}], veins [{at, r, hits, value}], beacons [{at, biome}], signs [{at, key}], vents [{at, w, h, lift, cap, period, on, phase}]}`. A vent is warm air rising from `at` (the middle of its foot), `w` wide and `h` high: while the miner's middle is inside it and jump is held, it pushes up with `lift` (m/s²) up to `cap` (m/s) of rising speed; without jump only a share (`vent_idle_share` in the feel file). `period`, `on`, `phase` are simulation steps: it breathes out while `(step + phase) % period < on` (period 0: always). Loaded by `game/src/world/world_map.gd`; a single level file (the test course) loads as a world of one chunk. The 4,050 m test shaft (`game/data/worlds/test_shaft/`) is generated by `tools/build_test_shaft.py`, with a `route.json` that only the tests read.

### World chunks, full form: `game/data/world/B07/chunk_NNN.json` (Phase 4 on)
The world is cut into chunks of 32 m of height for streaming (D-036). A chunk is a list of parametrised prefabs, authored as text:
```
{ id, y0_m, y1_m,
  solids:    [ { shape "poly"|"box", points [[x, y]...], material, tags [] } ],
  prefabs:   [ { type "hook_ring"|"crumble_ledge"|"bounce_cap"|..., at [x, y], params {...},
                 obstacle "B07-S14-O02" | null, phase_steps 0 } ],
  dressing:  [ { type, at [x, y], depth "far"|"mid"|"near", seed } ],
  codex:     [ { id "C-0703", at [x, y] } ],
  checkpoint { at [x, y] } | null }
```
Moving prefabs are pure functions of the simulation step count plus `phase_steps`, never of when the player arrived. The layout hash of an obstacle is the SHA-256 of its solids and prefabs after rounding coordinates to the centimetre and sorting.

### Flags: stored in the database and rendered identically on every client (Phase 2)
```
{ v 1, shape 0..11+, pattern 0..23+, colours ["#RRGGBB" x up to 3],
  emblem  { id, colour, x -3..3, y -3..3, size 0..4, rot 0..7 },
  emblem2 { ... } | null, border { style, colour }, topper 0..9+, wave 0..n }
```
Canonical form: keys in this order, integers only, colours upper-case. The design hash is the SHA-256 of the canonical form; the database holds a UNIQUE constraint on it and a server function rejects near-duplicates (same shape, pattern and emblems with every colour within a small distance).

### Save data (Phase 2)
`player_state` row: user id, x_m, y_m, checkpoint biome, highest_y_m, online, updated_at. `stats` row: play time, falls, longest fall, hooks, minerals, codex ids, per-segment personal bests. Everything is written through one choke point, `SaveGate`, which refuses all writes while Admin Mode is on.

### Codex text (Phase 4 on)
Translation keys `CODEX_C0703_TITLE` and `CODEX_C0703_BODY` in both languages; a tool checks every id in `LORE.md` has both, at 60 words or fewer.

## game/data/looks.json (D-033)

`{version, default, order: [ids], looks: {id: {...}}}`. Each look: `name_key` (i18n key), sky `sky_top`/`sky_bottom`, lava `glow` + `glow_strength`, `layers` (4 background colours, far to near), haze `veil` + `veil_strength`, back wall `wall`/`wall_edge`, rock `rock_top`/`rock_deep`/`cap`, rim `rim` + `rim_width` + `rim_glow`, `under` (underside edge colour, alpha 0 for none), `detail` (`cracks`, `strata` or `facets`) + `detail_color` + `detail_strength`, `ambient` (CanvasModulate), lamp `lamp`/`lamp_energy`/`lamp_scale`, light shafts `shaft` + `shaft_strength`, particles `ember`, background threads `thread` + `thread_strength`, drop `shadow` (0 to 1). Visual only.

## game/data/beacons.json (D-032)

`{version, beacons: {biome_key: {ornament, core_shape}}}`. Colours come from that biome's `palette` in `biomes.json` (`solid`, `rim`, `stone`, `glow`). `ornament` picks what the monument is built from; `core_shape` is one of `spire`, `hex`, `seed`, `drop`, `lantern`, `gear`. Visual only.

## game/data/materials.json (D-034)

`{version, order: [names], materials: {name: {grip, slip, speed, soft, hard, scrape, crumble, regrow, tint}}}`. The order gives each material its index; index 0 (`basalt`) is the default. In level data a box may carry a fifth element, the material name: `[x0, y0, x1, y1, "ash"]`. `tint` is visual only.

## Props (chunk files, `"props"`)

Visual dressing only; the simulation never reads it. Each entry is `{"type", "at": [x, y], ...}`:

| type | extra fields | drawn as |
|---|---|---|
| `bucket` | | the miner's lost bucket; touching it gives the pickaxe (a world with a bucket starts without one) |
| `cable_end` | | the frayed safety cable |
| `thread` | `len` | a heartglass thread in the wall that warms as you pass |
| `ash_bed` | `w` | the warm ash mound where the miner landed |
| `speck` | | a faint shaft of daylight from far above |
| `crust_glow` | `w` | glow under a crumbling crust |
| `lava` | `w` | a lava lake surface (unreachable) |
| `cooling` | `w` | drifting grey ash |
| `vista` | `w`, `zoom`, `lean` | not drawn: a camera zone that opens the view (`zoom` < 1) and leans it (`lean` metres) |
| `vent` | `w`, `h`, `period`, `on`, `phase` | written with every vent: its glowing mouth, a column of heat as wide and high as the air, embers riding to the top; follows the same breathing schedule |
| `fumarole` | `w` | the great vent's crater of slag |
| `glass` | `to` [x, y] | a black glass slope from `at` to `to` |
| `mirror` | `w`, `h` | the obsidian mirror, a wall of black glass behind the path with the miner's reflection in it (`at` is its foot) |
| `ash_stair`, `ashfall_start` | `w` | ash sifting down from above |
| `slag` | `w` | a heap of slag clinker |
| `cooling_columns` | `w` | six-sided basalt columns behind the path |

`index.json` also lists `"obstacles"`: `[id, x0, y0, x1, y1]` per obstacle, the area the recorded run must pass through.

## Materials: `hits`

`data/materials.json` materials carry `hits`: pickaxe strikes that break the box away for good (0 = never). Only `rubble` has it (2).

## Local save and settings (until online accounts, D-044)

Written by `game/src/core/progress.gd` into the player's user folder, never into the repo.
- `user://progress.json`: `{"recall": beacon index or -1, "lit": [beacon indices], "has_bucket": bool, "ore": int}` (older saves say `has_pick`; both are read).
- `user://settings.json`: `{"language": "en" or "fr", "sound": 0..1, "fullscreen": bool}`.
Development runs (any `--start=`, `--shot` or `--pg-` argument) never read or write them.

## Sounds

`game/assets/audio/*.wav`: 22,050 Hz mono, generated by `tools/audio/make_sounds.py`. Files named `loop_*` are seamless loops. Played only through the `Sfx` autoload.

## Water (chunk files, `"waters"`, since 0.6.1, D-059)

Each entry: `{at [x0, surface], w, depth, flow [x, y]}` in metres. The simulation reads it as a rectangle from `x0` to `x0 + w` and from `surface - depth` up to `surface`; `flow` is a current in m/s pushed onto a swimmer. Loaded by `world_map.gd` through `SimWorld.add_water_entry`. The picture of it is a `"water"` prop at the same place with the same `w` and `depth`, plus `shape` (the basin's outline, a list of [x, y]) and, where a stream lands in it, `fall` (x). The builder writes both with one call: `World.water(...)` in `tools/world/build_world.py`.

## Supports (chunk files, `"supports"`, final brief §6: nothing floats)

Drawn only: the simulation never reads them and collision never changes (the build's support pass adds this list and nothing else). Written by the support pass at the end of `World.files()` in `tools/world/build_world.py`, after carving: every group of rock (boxes and ramps; touching counts as connected) that does not reach the main mass (the outer walls, the deep rock, the drawn mountain) gets one. Moving columns are left out. `tools/check_supports.py` fails the build on a free group with no support, or a support that reaches no rock.

Each entry, in metres (y up), lives in the chunk that holds the middle of the rock it carries:
`{kind, style, holds: [x0, y0, x1, y1], parts: [...]}`
- `holds`: the bounding box of the rock it carries.
- `style` (what it is made of, chosen from that rock's main material): `rock` (basalt and the rest), `glass` (obsidian), `stone` (colonnade `column`), `timber` (`ash`, `crumble_ash`), `iron`, `root` (`moss`). Never a chain or a rope: those mean "grab me".
- `kind`: `pillar` (a stem that narrows and flares onto the floor below), `corbel` (a wedge growing out of the wall beside), `boss` (a lump of the back wall the ledge grows from, fading downward), `stem` (a straight stone stem with a cap and a foot), `strut` (timber posts to the floor with a cap beam and a brace), `bracket` (a timber beam and knee brace bolted into the wall beside), `plate` (an iron bracket bolted into the back wall), `roots` (a tangle of roots to the floor), `tangle` (roots spreading into the back wall).
- `parts`, drawn in order: `{"poly": [x, y, ...]}` a filled shape; `{"line": [x, y, ...], "w": width}` a beam, brace or root; `{"bolt": [x, y]}` a bolt head. Any part may carry `"shade"` (-1 darker .. +1 lighter) and `"fade": [y_full, y_gone]` (fades out downward, into the back wall).

Drawn by `game/src/art/support_view.gd` (one per chunk, a child of the chunk's back wall, so behind the rock, the props, the hooks and the miner) in the back wall's colours from the biome look: darker and flatter than anything you can stand on, never rim-lit. `world_map.gd` passes the list through as `chunk["supports"]`.

## Flags (`game/data/online/flags.json`, `mc_flags.design`, D-090)

`flags.json` holds the banner maker's choices: `palette` (24 `#rrggbb` colours, two shades per entry of `families`, so a colour's family is its index / 2), `patterns` (name -> pattern family), `emblems` (names, `none` first), `motto_max` (24). The server's functions in `supabase/migrations/*_mc_flag_rules.sql` carry the same lists (`tools/check_online.py`).

A flag's design, stored in `mc_flags.design` and drawn by `FlagArt`: `{"v": 1, "pattern": "chevron", "field": 11, "second": 2, "mark": 4, "emblem": "sun_peak", "motto": ""}`. Every key is required, no other is allowed; colours are whole numbers. `mc_flags.similar_key` (server-written, unique) is `pattern family:emblem:field family:second family or -:mark family or -`.

`user://flags.json`: the client's cache of other players' designs, `{user id: design}`, at most 5,000.
