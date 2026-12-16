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
Signature = sorted mechanics + sorted modifiers + layout hash. `tools/check_obstacles.py` fails the build on a duplicate signature, a duplicate layout hash, a missing replay, an untaught mechanic, or a fall cost above the segment's budget.

### `game/data/i18n/en.json`, `fr.json`
Flat objects: `"UPPER_SNAKE_KEY": "text with {placeholders}"`. Same keys and placeholders in both.

### `tools/ci/godot_version.env`
The pinned engine version and the official SHA-512 checksums of the editor and the export templates.

## Planned

### Feel config: `game/data/feel.tres` (Phase 1)
One Godot resource holding every movement value in `GDD.md` section 3: speeds, accelerations, gravities, jump velocity, coyote and buffer times, corner correction, air control, terminal speed, fall bands, ricochet restitution curve, hook pump strength, release momentum, climb speed. Nothing else in the code holds a feel number.

### Materials: `game/data/materials.json` (Phase 1)
```
{ materials: [ { id "moss", friction, grip_wall bool, bounce, absorb bool, ricochet bool,
                 crumble_after_s | null, restore_after_s | null, slide_min_slope_deg,
                 pick_catch bool, footstep_sfx, land_sfx, particle, first_biome } ] }
```

### World chunks: `game/data/world/B07/chunk_NNN.json` (Phase 4 on)
The world is cut into chunks of 54 m of height (four screens) for streaming. A chunk is a list of parametrised prefabs, authored as text:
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

### Replays: `game/data/replays/<obstacle id>.json` (Phase 1 format, Phase 4 content)
```
{ format 1, build "0.4.0", feel_hash, start { x_m, y_m, vx, vy, state }, steps_per_second 120,
  inputs  "run-length encoded steps: held-key bitmask, aim angle 0..1023, click edges",
  expect  { end_x_m, end_y_m, at_step, checksum of every 120th position } }
```
The replay bot replays each file and compares the checksums. Any physics change re-runs all of them in CI.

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
