# MINE CLIMB: game design document (working summary)

The full intent is in `DESIGN-BIBLE.md`. This file fixes the numbers everything else is built on. Per-biome and per-segment numbers are generated into `BIOMES.md` and `SEGMENTS.md` from `tools/plan/`.

## 1. World scale

| Thing | Value | Where it lives |
|---|---|---|
| Scale unit | **1 metre = 80 pixels** on the base canvas | `game/src/core/units.gd` |
| Base canvas | 1920 x 1080, stretched to the window, aspect kept (everyone sees the same area) | `game/project.godot` |
| Default view | **24 m wide x 13.5 m tall** | same |
| Zoom | Changes slowly and rarely: out to 1.6x area at vistas and in long falls, in to 0.85x at checkpoints and precision sections | camera config (Phase 1) |
| The miner | 1.7 m tall, 0.6 m wide; collision box 0.56 x 1.6 m | feel config (Phase 1) |
| Tunnel width | 12 m chimneys to 80 m caverns, walls always framing play | level data |
| Total climb | **4,050 m**, landing site at 0 m, the Rim at 4,050 m. Extend toward 5,000 m only if measured play time falls short | `game/data/biomes.json` |
| Biomes | 18, heights 150 m rising to 300 m | same |
| Planning segments | 306 (invisible to the player) | `tools/segments.json` |
| Obstacles | 1,073 planned, 50 to 70 per biome | `tools/obstacles.json` as built |
| Expected first climb | **15.75 hours** before falls (30 min for biome 1 rising to 75 min for biome 18); with falls and retries 15 to 20 hours. Hard floor 12 hours | validator, from replays x 2 to 3 |
| Climb rate | about 4.3 m per minute for an average first-time player | derived |

**Height coordinates.** Everything in data is in metres above the landing site, y up. The engine's y axis points down; conversion happens in one place (`Units`). A floating-origin shift re-centres the world every few hundred metres so numbers near the player stay small; data and saves always use absolute metres.

## 2. Simulation and determinism

- The player runs on a **custom fixed-timestep integrator at 120 steps per second**, independent of frame rate and of the engine's physics. Rendering interpolates between steps.
- Inputs are sampled once per step into a compact record (held keys, aim angle quantised to 1/1024 turn, click and right-click edges). A replay is the list of those records. The same replay on the same build gives bit-identical positions.
- No randomness in gameplay. Moving objects are pure functions of the simulation step count, so they do not depend on when the player arrived.
- Weather, time of day, particles, camera effects and audio never feed back into the simulation.
- The integrator uses only add, subtract, multiply, divide and comparisons on 64-bit floats in a fixed order: no trigonometry inside the step except through precomputed tables, so results match across machines.

## 3. Movement feel: starting targets

These are the first values to build and test, not final numbers. All live in one tuning resource. Ruben judges feel from builds; I change numbers, not him.

| Quantity | Starting value | Why |
|---|---|---|
| Top run speed | 6.5 m/s | A 24 m screen crossed in about 3.7 s: brisk, readable |
| Ground acceleration / deceleration | 0.22 s to top speed / 0.16 s to stop | Momentum matters, but stopping is honest |
| Air control | 65 % of ground acceleration | Steerable, yet the take-off speed still decides the arc |
| Full jump height | 2.3 m, apex reached in 0.36 s | Clears a 2 m step with margin |
| Short hop | 0.9 m (release Space early) | Variable height |
| Rising / falling gravity | 35.5 / 56.8 m/s² (falls 1.6x faster than rises) | Tightened after Ruben found 0.1.1 "a bit floaty" (D-030) |
| Standing jump length | about 3.2 m (measured in 0.1.3) | |
| Running jump length | about 4.2 m on the flat | The reference gap of the whole game |
| Coyote time / jump buffer | 0.10 s / 0.12 s | Forgiving edges without mushiness |
| Corner correction | up to 0.25 m | Head-bumps slide round a corner instead of killing the jump |
| Terminal fall speed | 26 m/s | A 100 m fall takes about 5 s: long enough to feel, to steer and to see below |
| Climbing | None on rock. The only climb is a ring, chain or rope gripped with the aimed pickaxe (D-029). A step taller than the 2.3 m jump is a wall | Ruben's rule after 0.1.1 |
| Pickaxe | Swing 0.28 s, lands halfway; reach 1.3 m from the shoulder along the mouse aim; veins take 2 or 3 hits | |
| Slide | Hold S on a slope: 22 m/s² along the slope, top speed 15 m/s, keeps going on the flat while S is held. Slopes steeper than about 50° always slide | A slide jump flies well past the 4.2 m of a running jump |

**Fall bands (deterministic, tunable):** under 6 m/s at contact: land, scrape or slide, no bounce. 6 to 14 m/s: a soft deflection that keeps at most 20 % of the speed. Over 14 m/s on a hard surface: a mirrored ricochet with restitution rising from 0.25 to a cap of 0.45. At most 3 significant bounces per fall, each with net downward energy, never above the fall's start. Soft surfaces absorb at any speed. As built (D-034): ricochets only after a 2.5 m fall, landings from about 5.5 m stagger for 0.3 s unless S is pressed just before or the ground is soft, the pickaxe scrapes soft walls down to 4 m/s.

**Hooks (D-037, Ruben's direction; replaces D-026 and D-031 for the swing):** mouse only. In the air, hold the left button with the pickaxe aimed at a red ring (within 2 m, inside about 57 degrees of the aim) or right by a chain (0.75 m) and the pick bites. The swing then runs by itself: every sway reaches half the chain's length above its lowest point (60 degrees each side), never dies down, never grows; keys do nothing while hanging. Rock in the arc turns the swing round early, never stops it. Let go of the button and you are flung the way the swing is going at 7 m/s, upward 6.5 m/s at the back of the sway up to 12.5 m/s at the front (about a full jump). The same ring can be caught again only after landing. In the air a ledge lip up to 30 cm above the feet is stepped onto, so a fling never snags on a corner.

## 4. Difficulty

- Every obstacle and segment has a difficulty from 1 to 100.
- **Biome base difficulty rises slowly from 5 (biome 1) to 95 (biome 18)**, about 5.3 points per biome.
- **Sawtooth inside each biome:** teach segments sit 4 below base, tests at base, twists 3 above, exams 7 above, rests 8 below, plus a slow rise of 4 across the biome. Each half of a biome runs introduce, build, climax; the first half ends in a breather at the checkpoint stone.
- Tiers: biomes 1 to 6 gentle (learning and consistency); 7 to 12 risk and combinations; 13 to 15 demanding; 16 to 18 expert, "borderline impossible" yet always proven beatable by a recorded replay.
- "Hard but possible" margins the validator will enforce on every jump and hook: the required input window must be at least 10 steps (83 ms) in tiers 1 to 2, 6 steps (50 ms) in tier 3, 3 steps (25 ms) in the expert tier. Nothing in the game needs a 1-step input.

## 5. Fall-cost budgets

Fall cost = height lost by the worst outcome of a mistake. Budgets per biome (full table in `BIOMES.md`, per segment in `SEGMENTS.md`):

| Biomes | Normal mistake costs at most | Roughly | Marked big drops |
|---|---|---|---|
| 1 to 3 | 4, 6, 8 m | seconds | none |
| 4 to 6 | 10, 12, 15 m | under a minute to a few | none |
| 7 to 12 | 20 to 40 m | a few minutes | one each in 7, 9, 12 (35, 50, 70 m) |
| 13 to 15 | 50 to 70 m | 5 to 12 minutes | 90 m in 14, 100 m in 15 |
| 16 to 18 | 80 to 100 m | 10 to 20 minutes | 120, 140, 150 m |

Rules: a big drop is always visible before the player commits. Every landing area has a way up (no traps). Recall to the last checkpoint pylon is allowed every 15 seconds once a pylon is lit (Ruben, D-046), so no fall costs more than the climb since that pylon. The validator simulates falls from every ledge with a spread of inputs and checks best and worst landings against these budgets.

## 6. Checkpoints and recall

One stone per biome, near the middle (positions in `BIOMES.md`), in the biome's colour. Touching it: swelling chord on the son's theme, gentle camera ease and slight zoom, particles lifting, the stone igniting, a soft transparent beam down to the previous stone. A badge in the top corner shows the current stone; clicking it recalls the player there with a short warp animation inside the same world. A 15 second wait between two recalls (Ruben, D-046).

## 7. Camera (summary of bible 8A)

Critically damped spring follow with a small dead zone and capped speed and acceleration. Vertical look-ahead: up while climbing, down while falling (more with speed). Small horizontal lead and a small pull toward the cursor. Left Alt: free scout pan, eases back. Fall effects (lead, ease-out, rumble, vignette, heartbeat, ricochet kicks) are render-only offsets with capped size. Every effect has a slider or toggle. A validator checks every replay for frame-to-frame camera jumps.

## 8. The hand lamp, day and night, weather (summary of bible 8C)

Lamp: warm radial light with a clearly readable edge, held at shoulder height, hung from the belt while hooked or climbing; real 2D shadows; never runs out. World clock: 36-minute cycle by default, or synced to real local time, or fixed; per-player and cosmetic. Deep biomes follow "the cave's breath" instead of the sun. Weather states per biome in `BIOMES.md`; purely visual. A determinism test replays every recorded solution under every weather and time state.

## 9. Online layer (summary of bible 7; built in Phase 2)

Accounts (email and password), a permanent unique flag designed before the first Start, presence by 60-second heartbeat with flags planted at players' positions, cloud saves with a local cache, leaderboards with server-side sanity checks and replay validation, Admin Mode for the user Ruben. Table design and cost numbers go in `DECISIONS.md` when Phase 2 starts.

## 10. Controls

A/D run. Space jump (hold for height; hold in updrafts to glide). W/S climb a chain or rope the pickaxe is gripping (rock is never climbed, D-029); S on a slope to slide; S just before landing to absorb. Mouse aims; left click swings the pickaxe; right click is the biome's context action (sonar, polarity). Left Alt scouts. Esc opens the menu. Right Ctrl flies in Admin Mode. Everything is remappable. Controller: D-047.
