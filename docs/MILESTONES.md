# Milestones and acceptance tests

Phases come from the design bible, section 13. Each milestone has acceptance tests; "auto" means a test or validator proves it on every change, "Ruben" means only he can judge it. A milestone is done when every line is true and the changelog says so.

**Current position (17 Dec 2026): Phase 4. Biomes 1 to 3 are playable with the full opening (build 0.5.1: speed, pylons at each entrance, hold R, hold S to slide, a colour per level). Next: the 5 km stretch of levels 1 to 3 and biome 4 (Mossbed Hollows), build 0.6.0. Online and accounts stay at the very end (D-040).**

**Order change (Ruben, 16 Dec 2026, D-040):** Phase 2 (online and accounts) moves to the very end, after all content. Until then the game saves the last checkpoint on the player's computer. Build 0.3.0 is a quality rebuild of the opening and Biome 1 (look, motion, sound, interface); no new content is added until Ruben says that standard is right.

## Phase 0: setup and plan

| Milestone | Acceptance | Status |
|---|---|---|
| 0.1 Workspace reach tested and recorded | `DECISIONS.md` D-001 | done |
| 0.2 Repository, Godot skeleton, CI | auto: validators and 8 engine tests pass; Windows, Mac and Linux builds export | done; GitHub's own run is green since the repository became public |
| 0.3 Brief split | auto: rulebook under 250 lines, bible byte-identical | done |
| 0.4 Plan documents and data formats | auto: `check_plan.py` passes with 0 problems | done |
| 0.5 Story bible | Ruben approves `LORE.md` | waiting for Ruben |
| 0.6 Music plan | Ruben chooses A, B or C in `MUSIC.md` (needed before Phase 1 ends) | waiting for Ruben |
| 0.7 First download | Ruben runs the build check on his PC and reports the frame rate | waiting for Ruben |

## Phase 1: feel first (no content)

Risks: movement feel can only be judged by a human; determinism must hold across machines; the lighting must look good on the Compatibility renderer.

**1.1 plan (done 16 Dec 2026).** A pure simulation layer (`game/src/sim/`) that knows nothing about the engine's nodes: feel values, collision world (boxes and ramps), the miner's step function, a frame clock and a replay format. On top of it a test shaft with one station per move, drawn in code, with hints in both languages. Proof: 27 feel tests, a scripted run that climbs the whole shaft, bit-identical 100 times and at 17, 30, 60, 144 and 240 rendered frames per second, including stuttering frames. Open risk: cross-machine identity is by construction (IEEE doubles, fixed order, no trigonometry in a step) and is proven on Linux here and on GitHub's machines; the Windows build's first real proof is the same test suite run inside a Windows export, planned for 1.9 with the dev tools.

| Milestone | Acceptance |
|---|---|
| 1.1 Deterministic controller in a test playground: run, momentum, jump, short hop, coyote time, buffer, corner correction, slide (the mantle was built, then removed at Ruben's request, D-029) | auto: unit tests for every feel value; a recorded replay reproduces bit-identical positions 100 times; results identical at 30, 60 and 144 rendered frames per second. **First build Ruben can play.** Status: auto tests all pass (49); build 0.1.0 with Ruben, feel verdict pending |
| 1.2 Mouse-aimed arms and pickaxe, swing, mining a vein | auto: aim is part of the replay; Ruben: the arms feel alive. Status: auto tests pass (12 pickaxe tests); build 0.1.1 with Ruben |
| 1.3 Hook: red ring, throw, pendulum, pump, chain climb, release, trajectory hint | auto: energy never increases without pumping; release arcs match the predicted arc; replays deterministic. Ruben: "did the hook feel fair?" Status: auto tests pass (13 hook tests); build 0.1.2 with Ruben |
| 1.4 Materials system and fall physics: grip, slide, bounce, crumble; speed bands, ricochets, scrape, pick-catch | auto: ricochet rules (max 3 bounces, never above the start, none from short drops) hold over a sweep of thousands of simulated falls. Status: done, 2,000-fall sweep passes; pick-catch became pick-scrape (D-034) |
| 1.5 Camera: spring follow, look-ahead, scout look, fall effects as render-only offsets | auto: no frame-to-frame camera jump above threshold in any replay; simulation identical with effects on and off. Status: done (D-035) |
| 1.6 Hand lamp and lighting, three art-direction options | Ruben picks one from screenshots |
| 1.7 Day and night, weather prototype | auto: every replay gives identical results under every weather and time state |
| 1.8 Floating origin over a 4,000 m test shaft | auto: a replay through the full height matches one run without shifting, to the last bit; no visible hitch. Status: done (D-036). The origin is render-only, so the simulation never sees it; a scripted climber goes all 4,046.7 m through 18 beacon rooms (880,000 steps) and the top stretch replays bit for bit; drawn rock matches the simulation to 0.01 px at every height; at most 5 chunks drawn at once |
| 1.9 Dev tools: free camera, teleport, hitboxes, slow motion; excluded from release builds | auto: release export contains none of them |
| 1.10 Son's theme sound sample, movement SFX | Ruben decides the music route |

**Phase acceptance:** Ruben plays a build and says it feels great; replays are deterministic.

## Phase 2: online foundation

Supabase schema with RLS on every table; sign-up, login, reset, unique profanity-filtered username, account deletion; the flag editor with permanence and uniqueness; cloud save with local cache; presence with flags; the admin account and Admin Mode.

**Acceptance:** two test accounts see each other's flags; a flag cannot be edited by any means (auto: database tests try and fail); a normal account cannot grant itself admin or fly; the admin can toggle Admin Mode, fly, and on turning it off is returned to the exact prior state with saves and leaderboards unchanged, including after a crash during Admin Mode (auto + Ruben).

## Phase 3: opening and the fall

The cinematic to the beat sheet in `LORE.md` section 6, the mining and swing tutorial inside it, the snap, the 30 to 60 second fall, the landing.

**Acceptance:** follows the beat sheet; skippable at any moment; no loading hitch; Ruben has watched it and signed off.

**Status (17 Dec 2026):** rebuilt in 0.3.0, extended in 0.3.1 and 0.3.2 (the cab, lot K-7, the cable close-ups, the water chute arrival, the heartbeat wake-up). Recorded as a video for Ruben. Sound effects and mumbled voices are in; music is not.

## Phase 4: vertical slice, biomes 1 to 3

Full biomes with blending, checkpoints, recall, 50+ obstacles each, day and night and weather, original music, audio and art pass, codex entries in both languages.

**Acceptance:** auto: every obstacle registered, unique, with a passing replay; fall-cost simulations within budget; no-empty-screens scan; night-readability check; biome duration targets met from replays. Human: a stranger can play an hour and want more.

**Status (16 Dec 2026):** Biome 1 layout built and proven: 50 obstacles, one replay through all of them, checkpoint, three set pieces (build 0.2.0). Still to do for biome 1: blending into biome 2, day and night and weather, music and sound, codex entries, a denser art pass. Biome 2 (Cinder Terraces) built in 0.4.0: 52 obstacles, one replay through both biomes with every landing checked, checkpoint at the Cinder Stone, set pieces the Ash Stair, Ember Breath and the Obsidian Mirror, and the height blend from biome 1. Biome 3 (Basalt Colonnades) built in 0.5.0. Build 0.5.2 stretched the climb to 5 km and filled biomes 1 to 3 (195 obstacles).

## Phases 5 to 9: biome batches

5: biomes 4 to 5. 6: biomes 6 to 8. 7: biomes 9 to 11. 8: biomes 12 to 14. 9: biomes 15 to 18 and the Rim ending.

**Status (17 Dec 2026):** Biome 4 (Mossbed Hollows) built in 0.6.0: 67 obstacles, wall kicks off moss, wet rock, scrape on moss, long chains and ropes bitten anywhere, release timing, the Moss pylon at the entrance, eight new scenes, new sounds; one replay climbs biomes 1 to 4 (262 obstacles). Biome 5 is next. Still open for biome 4: codex entries, music, day and night. Build 0.6.1 (same day): real water in the simulation and the rebuilt start (final brief section 6, items 2 and 3).

**Each ends with:** validators and replays passing, the difficulty chart updated, a build, and a playtest checkpoint with Ruben.

## Phase 10: polish and release

Balance pass, performance (stable 60 fps on a mid-range PC), accessibility, credits, exports, GitHub Release, a simple download page, migration history, launch notes (name check, privacy policy and terms reviewed by a qualified person, distribution, Supabase limits).

## Release gate (nothing ships until every line is true)

- [ ] Every obstacle's recorded replay passes on the final build; the replay bot completes the whole route start to finish.
- [ ] No placeholder art, audio or text; no stubbed or TODO code.
- [ ] The no-empty-screens scan passes; every biome meets its duration target; the fall-cost budgets pass.
- [ ] Zero known crashes and zero known progress-loss bugs; sign-up, flag creation, saving, recall and offline handling all tested.
- [ ] Ruben has played the full route at least once on a release candidate and signed off, with his notes resolved.
- [ ] Security review done: RLS on every table, no secrets in the repo, admin cannot be self-granted.
