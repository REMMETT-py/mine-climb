# Decisions

Every technical decision and its reason, newest at the bottom. Entries are never rewritten; a changed decision gets a new entry that says which one it replaces. Ruben is never asked these questions.

## D-001 What the cloud workspace can reach (16 Dec 2026)

Tested from the cloud workspace at the start of Phase 0.

| Target | Result | Consequence |
|---|---|---|
| GitHub: the `mine-climb` repository (read, push) | works | Code, docs and tags are pushed from here |
| GitHub: creating Releases, changing repository settings | refused for this kind of session | Only GitHub Actions can publish a Release; only Ruben can change settings (see D-002, D-016) |
| GitHub: official Godot release downloads | works | Engine and export templates come from `github.com/godotengine/godot/releases`, verified against the published SHA-512 sums |
| GitHub: public repositories (git read) | works | GUT was fetched this way |
| Package registries (npm, PyPI, Ubuntu apt) | work | Not needed by the game; available for tools |
| `godotengine.org`, `downloads.godotengine.org` | blocked | Not needed: GitHub serves the same files |
| `supabase.com`, `api.supabase.com`, `*.supabase.co` | blocked | See D-014: database work goes through the Supabase connector, automated tests use mock mode |
| `itch.io` | blocked | Only matters at release time |
| Godot headless (`--headless`) | works | Tests and exports run here |
| Godot with real rendering (virtual display + software OpenGL) | works, about 28 fps at 1080p | Screenshots can be taken and looked at here; frame rate here says nothing about a real PC |
| Windows, Linux and macOS export | works | Builds can be made here as well as in GitHub Actions |

Godot could be obtained, so no alternative engine route was needed.

## D-002 Repository visibility and GitHub Actions (16 Dec 2026)

The repository was created private. GitHub then refused to start any Actions job: "recent account payments have failed or your spending limit needs to be increased". That is an account-level billing state only the owner can see or fix. Ruben chose to make the repository public instead, where Actions is free and unlimited. Consequences: the code, the design and the full story are readable by anyone; the security rules (no secrets in the repo, D-015) matter even more. Changing visibility cannot be done from the workspace; Ruben did it himself on 16 December 2026.

## D-003 Engine version: Godot 4.7.2, not 4.8.0 (16 Dec 2026)

The brief says "latest stable 4.x". On this date that is 4.8.0, released six days ago. I pinned **4.7.2** (August 2026) because: the test framework (GUT 9.7.1) is published for 4.7 and has no 4.8 release yet; a first ".0" release usually gets a fix release within weeks; and a project can always move forward to a newer engine but never back. Re-check at the start of every phase and move to 4.8.x once GUT supports it and a patch release exists. The version is pinned in one file: `tools/ci/godot_version.env`.

## D-004 Renderer: Compatibility (OpenGL) (16 Dec 2026)

Godot offers three renderers. Compatibility was chosen because it runs on the widest range of PCs (the brief: "any PC", "stable 60 fps on a mid-range PC"), supports everything the art direction needs (2D lights, real 2D shadows, custom shaders, particles), keeps a browser build possible later, and can be rendered in software in the cloud so I can take screenshots and look at them. Trade-off: no built-in HDR glow in 2D, so bloom and glow are done with our own shaders. To be re-confirmed at the Phase 1 art-direction checkpoint, when the real lighting exists.

## D-005 World scale and window (16 Dec 2026)

1 m = 80 px on a 1920 x 1080 canvas, giving the brief's 24 x 13.5 m view exactly. The canvas stretches to any window with the aspect ratio kept, so every player sees the same amount of world (fairness, and the validator's assumptions hold). Defined once in `game/src/core/units.gd` and covered by a test.

## D-006 Simulation: 120 Hz fixed step, custom integrator (16 Dec 2026)

Required by the brief for exact replays. 120 steps per second rather than 60 because input windows in the expert tier are a few steps wide and hook releases need fine timing; rendering interpolates, so it looks smooth at any frame rate. Details in `GDD.md` section 2.

## D-007 Tests and tools: GUT in the engine, plain Python outside it (16 Dec 2026)

Anything that touches physics or rendering is tested inside Godot with GUT, so it runs the game's real code. Plan, data and text validators are plain Python 3 using only the standard library: they need no engine, run in seconds, and Python is already on every GitHub runner. `tools/check_all.py` runs them all; the validators have their own self-tests (`tools/tests/`) that prove each rule fires when broken.

## D-008 The plan is data, and the docs are generated from it (16 Dec 2026)

Biomes, skills and segments are authored in `tools/plan/*.py`. `tools/build_plan.py` turns them into `game/data/biomes.json`, `tools/segments.json`, `tools/curriculum.json` and the four generated docs. CI fails if generated files are out of date or if `tools/check_plan.py` finds a broken rule. This is what "variety is enforced by tooling, not left to taste" means in practice, and it stops the documents from drifting away from the game.

## D-009 Builds: one file, unsigned for now (16 Dec 2026)

The Windows build is a single `.exe` with the game data embedded: nothing to install, delete it to remove it. It is not code-signed, so Windows shows "Windows protected your PC" on first run (click More info, then Run anyway). A signing certificate costs money every year and is a release-time decision for Ruben. The macOS build is ad-hoc signed and not notarised; it has not been tested on a real Mac. The Linux build runs in the cloud workspace.

## D-010 Text: translation keys in JSON, loaded at start (16 Dec 2026)

`game/data/i18n/en.json` and `fr.json`, loaded by the `Loc` autoload. JSON rather than Godot's CSV import so that a tool can compare the two languages without the engine, and so exports never depend on an import step. First-launch language follows the system language (French if the system is French, otherwise English) and is switchable.

## D-011 Mechanic families (16 Dec 2026)

The variety rule ("no more than 3 consecutive segments from the same mechanic family") needs families that mean something. Two first-draft families were too broad and were split by what the player actually does: "air" became *gust* (winds that push) and *lift* (air that carries); "light" became *light* (lamp and beams), *sound* (sonar) and *guide* (threads, poles, whiteout). 19 families in total, listed in `CURRICULUM.md`.

## D-012 The world's numbers (16 Dec 2026)

4,050 m, 18 biomes (150 m rising to 300 m), 945 expected minutes, 1,073 obstacles (50 rising to 70 per biome, so every biome meets the brief's 50 minimum and the total passes 1,000 with margin), 306 segments averaging 3.5 obstacles. Chosen so that every hard number in the brief is met at once. If measured play time from replays falls short, height is added, never content padding.

## D-013 Hazard accent colour: signal yellow (proposal) (16 Dec 2026)

Hooks are always the red ring. Hazards need one accent family that reads in all 18 palettes and for colour-blind players: signal yellow `#FFD23F` with a dashed edge-light and chevron motif, so the cue also works by shape and brightness alone. A proposal until Ruben picks the look at the Phase 1 art-direction checkpoint.

## D-014 Supabase: how the cloud workspace talks to it (16 Dec 2026)

The workspace cannot open connections to `*.supabase.co`, but a Supabase connector is linked to Ruben's account, and it can create tables, apply migrations, run SQL and read logs. So: all database work goes through the connector and is also saved as versioned SQL in `supabase/migrations/`; the game's networking code is tested against a mock server in automated tests; and real end-to-end checks (sign-up, flags, presence) are done from an exported build on Ruben's PC, with me reading the results through the connector. Ruben's organisation is on the free plan, which allows two active projects; one existing project is in use for something else and is never to be touched. Which project Mine Climb uses is Ruben's choice (`YOUR-TODO.md`). Region: EU, for latency and GDPR.

First cost estimate, to be re-checked against current Supabase limits when Phase 2 starts: with a 60-second heartbeat each online player makes about 1 write and 1 range read per minute. A read of the visible height band is a few kilobytes if flag designs are cached on the client and only positions travel. That is roughly 0.5 MB per player-hour, so the free plan's monthly data allowance covers on the order of ten thousand player-hours. Thousands of simultaneous players will need the paid plan; the design (indexed range query, no realtime channel per player, clustering, client-side flag cache) stays the same.

## D-015 Secrets (16 Dec 2026)

No secret is ever committed. `.env` is gitignored; `.env.example` shows the two values the game needs, both public by design (project URL and publishable key). The service role key never enters the repository or the game. `tools/check_secrets.py` scans every tracked file on every push for secret keys, private keys, tokens, database URLs with passwords, and any JWT whose role is not the publishable one, and fails the build.

## D-016 Releases come only from GitHub Actions (16 Dec 2026)

The workspace is not allowed to create GitHub Releases. Pushing a tag `v*` runs `release.yml`, which tests, exports and publishes. Until Actions can run (D-002), test builds made in the workspace are sent to Ruben directly in the project thread.

## D-017 Commits go straight to `main` (16 Dec 2026)

One developer, one branch, small commits, CI on every push. No pull requests unless Ruben asks for them.

## D-018 How builds reach Ruben (16 Dec 2026)

The repository is public and GitHub Actions now runs (first green run: commit 8924433). Two things remain closed to the cloud workspace by its own safety rules: pushing tags and creating Releases. They are not worked around. So:

- **Test builds** are exported in the workspace from the exact commit on `main` and attached in the project thread. This is the normal way Ruben gets a build during development.
- **Every push to `main`** also exports all three platforms on GitHub's machines (proof the pipeline works there) and keeps the Windows file for 14 days on the run page.
- **Public Releases** (the permanent link for other players) are started by the owner: on github.com, Actions, "Release build", "Run workflow", type the version. The workflow tests, exports, creates the tag and publishes. Steps are in `YOUR-TODO.md` when a build is worth publishing. This supersedes the "push a tag" route in D-016 for anything started from the workspace.

## D-019 Collision model: boxes and ramps, miner as a box (16 Dec 2026)

The simulation's world is made of two primitives in metres: axis-aligned boxes and ramps (a sloped floor line). The miner is a 0.56 x 1.6 m box. Movement is swept one axis at a time against the boxes, so nothing can be skipped through at any speed; a ramp supports the box at its uphill bottom corner, which is geometrically exact and gives smooth joins at both ends of a slope. Why not the engine's physics or arbitrary polygons: the brief requires exact replays, and this model needs only add, subtract, multiply, divide and compare on 64-bit numbers in a fixed order. Organic cave shapes are a drawing matter: art is laid over this simple collision, as in most precision platformers. Ceiling slopes and one-way ledges will be added as new primitives when a biome needs them.

## D-020 Jump shape and variable height (16 Dec 2026)

Jump speed and rising gravity are derived from two readable targets (height 2.3 m, time to the top 0.38 s) instead of being tuned directly; falling gravity is 1.5 times the rising one. Releasing Space early caps the upward speed, so the shortest tap rises 0.9 m and any hold in between gives a height in between. Positions are integrated with the average of old and new speed, which makes the height exact at any step rate.

## D-021 Mantle and slide rules (16 Dec 2026)

Mantle: hold W beside an edge whose top is 0.9 to 1.9 m above the feet and within 0.3 m sideways, with room to stand on top; a fixed 0.42 s move, from the ground or mid-air. Jump plus mantle therefore climbs about 3.6 m, which becomes a basic unit of level design. Slide: hold S on a slope; gravity along the slope with light friction, capped at 15 m/s; the speed carries onto flat ground while S is held and into a jump (about 6.5 m against 4.5 m for a running jump). Slopes steeper than about 50 degrees always slide. All values live in `feel.tres` and are first guesses until Ruben has played.

## D-022 Keys are bound by position on the keyboard (16 Dec 2026)

Actions are registered in code (`game/src/core/controls.gd`) with physical key positions, so the W A S D cluster is in the same place on a French AZERTY keyboard (where those keys are printed Z Q S D). On-screen hints ask the system what is printed on the player's keys and show that. Arrow keys work as well. Remapping and gamepad come with the settings menu.

## D-023 Hints in the test shaft fade in near their station (16 Dec 2026)

Text hints are shown only within a few metres of the place they describe, wrapped to a narrow column, so two hints are never readable at once and long French lines cannot collide. The real game teaches with level design first and short prompts second; this is the prompt mechanism.

## D-024 Aimed actions: quantised aim and an arithmetic direction table (16 Dec 2026)

The mouse angle from the miner's shoulder is stored per step as an integer, 1024 units per turn (about a third of a degree). Inside the simulation the direction for an aim comes from a table built once with a fixed polynomial using only + - * /, never the system's sin and cos, whose last bit can differ between operating systems. The pickaxe strike (and from 1.3 the hook throw) therefore replays identically everywhere. The table agrees with real sin and cos to better than 1e-14 and is exactly symmetric (tested).

## D-025 Pickaxe strike rules (16 Dec 2026)

A swing lasts 0.28 s and lands halfway through. At that moment a line 1.3 m long is cast from the shoulder along the aim fixed when the swing began; rock stops it (the tip bites 0.15 m in). The nearest live vein whose centre lies within its radius plus 0.2 m of that line is struck. Veins take 2 or 3 hits, are never solid and never required. A swing cannot be restarted until it ends, and holding the button does not repeat it. Recall keeps the bucket. All numbers are in `feel.tres`.

## D-026 Hook model (16 Dec 2026)

A hook is a fixed red ring with a chain hanging below it. The miner catches it with the same aimed pickaxe line used for mining (1.3 m from the shoulder); the ring's hit area is its radius times an assist factor (1.6 now; it will shrink per biome as the brief asks, with an accessibility option to restore it). From the click until the pick would land (0.14 s) the ring is caught the moment it comes into reach, so a slightly early click is forgiven; aim during that window follows the mouse.

While hooked, the miner is a free body under a single gravity (32 m/s²) held by a chain that can pull but never push: if the grip is further from the ring than the chain's current length, it is brought back and the speed that was stretching the chain is cancelled. This one rule gives a pendulum, slack chains and later moving hooks without special cases, using only arithmetic and square roots. A small loss (6 percent of speed per second) guarantees that energy never grows by itself.

At the catch the miner's speed is turned along the arc, same speed, on the side they were already heading. Without this, catching a ring ahead of you throws most of your speed away in a jerk; with it the hook rewards momentum, which is the foundation of the game.

A and D push sideways (5 m/s²) only while hanging well below the ring, and pushing with the swing stops helping once the swing would reach about 78 degrees, so pumping alone can never carry the miner over the ring; pushing against the swing always brakes. W and S change the chain length at 2.2 m/s between 0.9 m and the chain's full length. Space lets go with all speed kept; it is not a jump and gives no second jump.

## D-027 The release hint is the simulation itself (16 Dec 2026)

The faint dots are produced by copying the miner's full state and stepping the copy as if Space were pressed now with the same keys held. The hint therefore can never disagree with what happens, including where the arc meets rock. It is shown in early biomes only, as the brief asks; the test shaft counts as early.

## D-028 Rest stones in the test shaft (16 Dec 2026)

A failed hook or slide jump could drop the tester to the floor of the shaft. Two small stones light when walked past and R returns to the last one lit. This is a stand-in for the real checkpoint stone (one per biome, Phase 3), kept deliberately plain.

## D-029 No climbing on rock: the pickaxe on a chain is the only climb (16 Dec 2026, Ruben's call)

Ruben played 0.1.1 and said: no wall climbing; the only climbing is on the hooks and chains, and only by gripping them with the pickaxe; otherwise only jumping. This overrides the brief wherever it mentions pulling up at an edge or clinging to a wall. `DESIGN-BIBLE.md` stays unchanged as the record of the original brief; this entry is the amendment.

What changed in the game:
- The ledge pull-up (mantle) is removed from the simulation, the feel file, the miner's drawing and the tests. A test now proves that holding W against a wall or under an edge does nothing.
- A hanging chain can be gripped anywhere along its length: the aimed pickaxe line must pass within 0.3 m of the chain (checked every 0.25 m). The ring keeps its larger catch area. Gripping low on a chain gives a long rope; W climbs it at 2.2 m/s.
- Bare hands grip nothing. W and S do nothing unless the pickaxe holds a ring, a chain or a rope.

What changed in the plan:
- The skill "Ledge mantle" became "Shelf jumping": every shelf is lower than the jump (2.3 m), and biome 1 teaches that a taller step needs another way up.
- "Wall-cling and wall-jump" (biome 4) became "Wall-jump": kick off at once, no hanging on. Ropes and chains are climbed only with the pickaxe. Ice-pick climbing in biome 16 stays, since it is the pickaxe gripping.

## D-030 Jump made less floaty (16 Dec 2026, Ruben's verdict "a bit floaty")

Time to the top of a jump 0.38 s to 0.36 s, and falling gravity 1.5x to 1.6x rising gravity. Jump height stays 2.3 m. Measured result: a full jump lasts 0.65 s, a running jump covers 4.2 m (was 4.5 m), a standing jump 3.2 m. Running was judged "decent" and is unchanged. The world plan's reference gap is now 4.2 m.

## D-031 The pickaxe hooks chains and rings by itself; a calmer swing (16 Dec 2026, Ruben's verdict on 0.1.3)

Ruben found the swing "rough" and clicking to get onto a chain "off". Changes:
- **No click.** In the air, when the hands come within 0.75 m of a hanging chain (1.2 m of a ring), the pickaxe hooks the nearest one by itself. Rock in between blocks it. Standing on the ground never grabs. Holding S lets you fall past. After letting go, the same hook can only be caught again after landing, so dropping off a chain never re-grabs it by surprise; another hook can be caught after 0.2 s. The click now only mines. This amends the brief's "mouse-aimed" hook throw; the aim-assist that shrinks across the game becomes the grab reach (`hook_assist`), which shrinks the same way.
- **A soft catch.** Speed already along the swing carries over; speed straight into the chain is only half turned into swing, and only as far as you were already swinging that way. A straight drop onto a chain is a still catch. A catch can never carry the swing above 60 % of the chain's height (about 66 degrees), so it never whips over the top.
- **A calmer pendulum.** Gravity while hanging 32 to 24 m/s², so the sway is slower and rounder. Damping 6 to 12 % per second, so a swing left alone settles. Pump 5 to 8 m/s², capped at about 72 degrees. Climb 2.2 to 3 m/s.
- **Letting go pushes off.** Space adds 4 m/s upward to the swing's speed. The dots still show the exact landing.
- **The body eases** into the chain's angle and back upright, pivoting at the hands, instead of snapping.

## D-032 Checkpoint beacons, one design per biome (16 Dec 2026, Ruben's request)

Ruben asked for checkpoints that are large, impressive monuments themed to each biome (he named Terraria's pylons as the spirit, not a design to copy), not a small stone. The design is our own: a stepped plinth, two horns curving toward each other about 4 m high, and a heartglass core floating between them (heartglass is the story's mineral). Dark and dull until reached; then the core ignites, a ring of light opens, carved marks on the horns burn, a faint wide beam rises and motes drift up. It casts real light on the miner and the rock.

Every biome builds it from its own materials (`game/data/beacons.json`, colours from the biome palette): basalt drums and glowing fissure in the Hearth, obsidian shards in Cinder, hexagonal columns in the Colonnades, moss and hanging roots, glowing caps, flowstone, a still pool, geode crystals, timber and rope with a lantern, riveted iron with a cog, a sonar outline in the Quiet Dark, wind-cut flutes and holes, iron filings and orbiting shards, salt crust, hoar-frost feathers, icicles, cracked ice plates under snow, and rime on the windward side in the Whiteout. The core's shape also changes (spire, prism, seed, drop, lantern, gear). The beam is kept faint (pillar 6: never eye-hurting).

## D-033 Three looks for Ruben to choose from (16 Dec 2026)

Bible §3 asks for 2 or 3 looks before scaling up the art. All three share the same structure (four depth layers, a lamp-lit back wall, a lava glow far below, rim-lit solids, quiet low-contrast background) and differ in palette and light treatment: **Ember** (warm dark reds, glowing cracks, strong lamp), **Dusk** (deep blue and violet, rose rock tops, a cool teal under-edge, cyan threads), **Cut stone** (light warm stone, flat planes and drop shadows, soft lamp). Data in `game/data/looks.json`; keys 1, 2 and 3 switch live in the test build.

## D-034 Materials and fall physics (16 Dec 2026, milestone 1.4)

- **Materials** live in `game/data/materials.json` and each box carries one. Ground material scales running grip, stopping and top speed (ice takes several times longer to stop, ash slows running). Soft materials absorb any fall and never throw you; hard ones ricochet fast falls; some can be scraped; crumbling ledges give way 0.6 s after first touch and grow back after 3 s, never through the miner. Crumble timers are part of the miner's simulation state, so replays and the release hint stay exact.
- **Walls and falls.** Bands by speed at contact (GDD §3): under 6 m/s you stop; up to 14 m/s a soft deflection keeps 20 % of sideways speed; above that, hard rock ricochets with restitution 0.25 rising 0.02 per m/s to 0.45. Only after a fall of at least 2.5 m, so a jump into a wall never bounces. At most 3 ricochets per fall; a ricochet only mirrors sideways speed, so no fall can ever end higher than it began. A sweep of 2,000 seeded random falls checks all of this on every test run.
- **Landing.** Falls of about 5.5 m or more (landing faster than 25 m/s) on hard ground stagger you for 0.3 s: no jumping, weak steering. Pressing S just before touching down (0.15 s) or landing on soft ground absorbs it. Jumping down a step never staggers.
- **Pick-scrape instead of pick-catch.** The brief's pick-catch stuck the pickaxe in a wall to stop a fall. After Ruben's rule that rock is never climbed (D-029), the pickaxe can only drag along a soft or icy wall while the swing button is held: it slows a fall to 4 m/s and never holds or lifts you. Hard basalt cannot be scraped.
- Floors do not bounce you: a landing is a landing (falls already cost height; bouncing off floors would read as "dumb", pillar 2).

## D-035 The camera rig (16 Dec 2026, milestone 1.5)

One render-only camera (`game/src/play/camera_rig.gd`) that reads the miner and never writes to the simulation:
- A critically damped spring (2.6 Hz) that leads the target by the miner's smoothed speed, so it neither overshoots nor trails a long fall.
- Look-ahead: 1.6 m up when standing or climbing (this is a climbing game), easing to 4.5 m down at full fall speed, up to 2.2 m ahead while running or swinging.
- Scout look: hold Left Alt and the view eases up to 7 m toward the mouse and widens a little.
- Dynamic zoom: widens to 0.84 at full speed, back to 1.0 when calm.
- Kicks on ricochets and big landings: a short smooth wobble under a quarter metre that dies in well under two seconds. Never a flash, never a jitter.
- The level's edges bound the camera's target, not the camera itself, so it eases up to an edge instead of hitting it. The miner never leaves the middle 75 % of the view except while gliding after a recall (the camera glides there instead of cutting: one continuous camera).
- Every effect has a setting from 0 to 1 (look-ahead, zoom effects, shake) for the options menu. Tests replay the run at 30, 60 and 144 frames per second and fail on any lurch; the simulation is identical with every effect on or off.

## D-036 The continuous world: chunk streaming and a floating origin (16 Dec 2026, milestone 1.8)

- **The simulation holds the whole world** (about 2,200 boxes for 4,050 m in the test shaft; the real climb will be a few times that). Collision looks only at an 8 m band index around the miner, so cost does not grow with height. The simulation works in metres as 64-bit floats and never sees the origin, so streaming and origin shifts cannot change a replay.
- **Only drawing streams.** The world is cut into 32 m chunks (`game/src/world/world_map.gd`). Chunks within 20 m of the camera are drawn, one new chunk per frame at most, and freed beyond 34 m, so nothing flickers at a boundary. A beam to a far beacon cuts straight there and draws its chunks at once.
- **Floating origin.** Everything drawn is placed relative to a height that follows the camera in 100 m steps once it is 200 m away. The shift happens at the start of a frame, before anything is placed, so it never shows. Screen coordinates stay under about 18,000 px at any height.
- **Far backdrop layers live in screen space** and repeat every 2,400 px, so they work at any height and ignore the origin. The lamp-lit back wall is built per chunk.
- **Chunk files** are 32 m, not the 54 m first planned, so a beam draws less at once. The real world's chunk format (prefabs, dressing, codex) extends this one (DATA-FORMATS).
- **The test shaft** (`tools/build_test_shaft.py`, generated, checked by `check_all.py`) is the full height with one beacon per biome at its checkpoint height. It is a dev world: `-- --world=res://data/worlds/test_shaft/index.json`.

## D-037 The swing, mouse only (16 Dec 2026, Ruben's direction)

Ruben, after playing 0.1.4: he got stuck, did not want to stop the swing or steer it, and about half his releases dropped straight down or clipped a corner. He asked for a swing that needs the pickaxe and uses only the mouse, or no swing at all. What changed:
- **Catch:** hold the left mouse button in the air. The pick bites a ring it is aimed at (2 m reach, about 57 degree cone, shrinking across the game with the aim-assist waves) or a chain right by the hands. No button, no catch: keys never hook. The old automatic catch (D-031) and S-to-drop-past are gone.
- **Swing:** runs by itself at a fixed height (60 degrees each side, up to 66 if caught higher), with no pumping, no braking, no climbing the chain. Keys are ignored while hanging. Built without trigonometry (fixed energy, chain constraint), so it stays deterministic.
- **Never stuck:** rock in the arc turns the swing round where it touches; the swing cannot stop.
- **Release:** let go of the button. You are always flung in the swing's direction and upward; the timing only chooses between a high fling (front of the sway) and a lower, longer one (back). Never a drop straight down. The dotted hint shows the exact path.
- **No snagging:** in the air, a ledge lip up to 30 cm above the feet is stepped onto instead of bumped. This is forgiveness on landing, not climbing (a lip 60 cm up is still a wall, tested).
- **Plan:** "chain climbing" became "chain grip" (where the pick bites sets the swing's length) and "pump-swing" became "swing timing". Beat texts were rewritten to match.

## D-038 How a biome is authored and proven (16 Dec 2026, Biome 1)

- Each biome is a Python source in `tools/world/` that lays the tunnel out as columns of floor, each with solid rock under it and a ceiling over it. Free boxes cover rooms (the Kiln), lips and rubble.
- Every obstacle is wrapped in begin/end with its mechanics, modifiers and the most height a slip there can cost.
- Beside the rock it solves, the source writes the route command that the recorded run follows.
- `tools/world/build_world.py` turns this into 32 m chunks, merges the obstacles into `tools/obstacles.json` and writes the route.
- `tools/world/record_route.sh` re-records the run with the real simulation and fingerprints it.
- The authoring tool refuses a route that misses any obstacle's area. A GUT test replays the run, checks that it passes every obstacle and reaches the top, and checks the fingerprint.
- Climbs between sections (steep ash slopes, and shelves once jumping is taught) bring each section to its planned height. They never hold a fall.
- Order of work: Phase 2 (online) waits for a free Supabase project slot (Ruben's choice of which project to pause), so the opening (Phase 3) and Biome 1 (Phase 4) came first, as Ruben asked.

## D-039 Loose rubble (16 Dec 2026, Biome 1)

Ruben did not see the point of breaking veins, and the aimed pickaxe needed a job before the hooks. Rubble is a material with a strike count (`hits` in `data/materials.json`). It is solid until the pickaxe has struck it that many times, then it is gone. It stays gone through a recall, and only a full restart rebuilds it. Bedrock never breaks. It is drawn as a heap of lighter, warmer stones so it reads as "this can come out". Veins stay optional; the bucket count is shown, and per the bible it later feeds stats, codex and cosmetic unlocks for the miner.

## D-040 Ruben's review of build 0.2.0: quality first (16 Dec 2026, Ruben's direction)

Ruben played build 0.2.0 and judged it far below what he expects: cheap textures, a jumpy cutscene, no sound, a weak interface, blocks that sealed him in. He is right. The work so far went into rules and proofs, and the look was a first draft. From now on a part of the game is finished to a showable standard (look, motion, sound, interface) before more content is added, and it is checked in motion, not only in still pictures.

His standing instructions from this review, which win over the design bible where they differ:
- **The opening cannot be skipped.** It is a true cutscene: it plays by itself from start to finish and asks nothing of the player. (The bible made it skippable and partly interactive.)
- **Online and accounts come at the very end.** Phase 2 moves behind all content. Until then the game remembers the last checkpoint in a small file on the player's own computer (`user://progress.json`, see D-044).
- **Anyone can fly with Right Shift, for now.** It replaces the admin-only Right Ctrl flight until accounts exist. When they do, flight goes back behind Admin Mode as the bible describes.
- **Names and texts are short and plain.** Hints are a key cap and a word or two. The glowing mineral is "ore" on screen. Speakers are "Radio", "Boss" and "You".

## D-041 The opening, rebuilt as a cutscene (16 Dec 2026)

Five scenes, about 80 seconds: the hut (wake, helmet, Lou's drawing, pickaxe, the door), the ice (the snow truck and the Maw), the rim (the boss, the cable, the lowering), the shaft (the descent, the big ore right beside the cable, three strikes, the cable snaps), the fall. Waking at the bottom is played in the real world by the game itself, so there is no cut between the story and the climb. Every scene is built before the first frame is shown, so no cut stalls. Eight spoken lines, each a short sentence, with a mumbled voice per speaker. The sets are painted in code (gradients, soft light, moving parts); the people are the same jointed figure as the miner, in other colours, at the right size against the furniture.

## D-042 How rock is drawn (16 Dec 2026)

Rock was a pile of separate decorated boxes: caps, rims and textures that spilled past their shapes and cut off at every seam. Now every solid is a plain shape drawn with one shared material. A quarter-size mask of all solids is drawn each frame, and the material reads it to know how deep a pixel is inside the rock and which way the open air lies. That gives lit top edges, dark undersides and smooth depth shading across any number of boxes, with a grain anchored to the world. The back wall has its own grain material. Small decor (stalactites only where there is 4 m of open air below, pebbles, ash drifts) is generated per chunk with fixed seeds. Things that vanish break into pieces that fall and fade; a ledge that grows back fades in, and never grows back over or above the miner.

## D-043 Sound without a library (16 Dec 2026)

Every sound effect and ambience loop is synthesized by `tools/audio/make_sounds.py` (standard library, fixed seeds) into `game/assets/audio/`. They are original, so there is nothing to license. Voices are a mumble: one syllable sample, pitched per speaker, played as the subtitle types. Music is still the decision in `MUSIC.md`; there is none yet, only ambience. I cannot hear, so levels and character are judged by Ruben.

## D-044 Interface, menus and the local save (16 Dec 2026)

One typeface family (Barlow and Barlow Condensed, SIL Open Font License) and one kit (`game/src/ui/ui.gd`) for panels, buttons and key caps. A title menu and a pause menu (Esc pauses; it no longer quits the game). Hints are panels on the screen anchored to their place in the world. Recall (R) is a short beam of light out and in, with no cooldown. Language, sound level and full screen are remembered in `user://settings.json`; the last checkpoint, the pickaxe and the ore count in `user://progress.json`. Development runs never read or write these files. Neither file holds a secret.

## D-045 Ruben's review of build 0.3.0: the landing, the opening, the carried pickaxe (16 Dec 2026, Ruben's direction)

Ruben liked 0.3.0 and listed what to fix. Decided from his words:

- **The landing is water.** A stream from far above falls into a pool at the bottom; the miner drops out of it, limp. The ash bed is gone. The opening no longer plays an impact: it cuts to black and the real cave shows the landing.
- **Waking is a few heartbeats.** The screen pulses red inside a black vignette (slowly, never a flash) until the player has clicked on three heartbeats. The timing window is wide (0.2 s either side) and widens after each miss, so nobody is stuck. Click, Space or a controller button all count.
- **The fall takes the helmet, the pickaxe and the boots**, at three points of the fall, and the miner walks to each and picks it up when standing for the first time. The pickaxe therefore comes from this scene; the lost bucket further on now gives only the bucket (the ore counter).
- **Dizziness** (the view drifting, the dark edge, a faint heartbeat) wears off over the first 45 seconds of play. Render only. A slider for it comes with the settings screen (bible: every camera effect has one); until then it is short and mild.
- **The opening** gains a scene inside the snow truck (two lines), a look down the hole with its depth, a slower descent with a winch slip, creaks and a flickering lamp, longer silences between the strikes, and a held breath after the cable snaps.
- **A carried pickaxe** is always in front of the body and never tips back over the head; a strike turns the body toward it.
- **The back wall** is one set of columns for the whole world on a fixed grid, so chunks join without seams. Pebbles and drifts keep clear of ledge edges.
- **The first rubble can no longer be jumped over**: a rock lintel closes the gap above each rubble plug that must be broken.
- **The world has a real left wall** behind the landing, and the camera shows it, instead of an unseen limit.
- **Sound** starts at 50% and has a slider in the menu.

## D-046 Returning to a pylon: only after the first one, and every 15 seconds (16 Dec 2026, Ruben's direction)

The bible says recall has no cooldown. Ruben, after playing: "add a 15 second cooldown on each respawn back at pylons" and "dont allow respawning until at the first pylon". So R does nothing until a pylon is lit, and after a return it waits 15 seconds. A small chip under the height shows the key, or the seconds left. `GDD.md` and the rulebook are updated. Fall-cost budgets are unchanged: they never assumed a recall.

## D-047 Controller support (16 Dec 2026, Ruben's direction)

Left stick or d-pad runs, A (Cross) jumps, B (Circle), X (Square) or the right trigger swings the pickaxe, the right stick aims (the left stick if the right is at rest), Y (Triangle) returns to the pylon, LB looks around, Start opens the menu, and the menus work with the stick and A/B. Hints switch to controller names when a controller is touched. The swing rule (D-037) is kept in spirit: the hold-to-catch is the pickaxe button, never a movement key. Aim is read into the same 1,024 aim units as the mouse, so replays and determinism are untouched. Not tested with a real controller: the workspace has none.


## D-048 Controls: one screen, one job per button, every binding changeable (17 Dec 2026, Ruben's direction)

Ruben: menus did not work on a controller, and "8 buttons do the same thing". The engine's own menu actions had no controller button at all, so A and B now confirm and go back in every menu. Each controller button has exactly one job: A jump, B pickaxe, Y back to the pylon, LB look around, Back (View) fly, Start menu. The left stick moves and the right stick aims; the d-pad is free. On a keyboard: A/D/W/S or the arrows, Space, the mouse buttons for the pickaxe (D-037: the swing is never a key), R, Left Alt, Right Shift, Esc. A new Controls screen (title and pause menus) shows keyboard and controller side by side; choose any cell and press the new key or button. A key already in use swaps places, so no two actions ever share one. The choice is saved with the other settings. Hints always show the current binding. Tests: every controller button has one job, a menu can be used with a controller alone, rebinding swaps, the pickaxe accepts only mouse buttons, bindings survive a restart. The engine now also refuses a GDScript mistake (a lambda changing a captured variable, which silently does nothing) that had frozen the snow truck.

## D-049 Arriving down a water chute (17 Dec 2026, Ruben's direction)

Ruben: the miner should slide in from off screen down a stream that cannot be seen, and the stream must not be fully visible even when looking around. The landing cave now has a steep water chute coming down from the left, out of a shaft that leaves the screen and fades into the dark. The miner slides down it (limp, arms trailing), is thrown off its lip and drops into the pool. The chute's lip is 3.8 m up, out of jump reach (2.6 m), so it is never a way. The world builder can now leave a gap in its outer side wall (`side_gaps`) where a shaft opens beyond the world's edge. The roof over the pool is level with the cave ahead.

## D-050 Why the cable breaks: lot K-7 (17 Dec 2026, Ruben's direction)

Ruben: the work site was "dead and boring" and the cable should break "for a real reason". The new cable drum is lot K-7. One strand is the wrong colour. The miner points it out; the boss says it is dye from a new batch and the papers are fine, because the company wants the ore today. At the ore, the first strike snaps that red strand (shown up close), the boss on the radio says to get the ore anyway, the second strike shakes the cable, the miner tries once more, and the rest of the strands part. The story stays the same: greed and a bad batch, never the miner's skill. The child at home is now "son" (unnamed), as Ruben asked; `LORE.md` is updated.

## D-051 Biome 2, the Cinder Terraces: vents, black glass, one blend, measured layouts (17 Dec 2026)

- **Warm air vents** are part of the simulation (`SimWorld.add_vent`, chunk `vents`). Inside the column, holding jump replaces gravity with an upward push up to a capped rising speed; a rising jump is never slowed. Without jump you get 30% of the push: a fall is softened, never stopped. Vents can breathe on a fixed schedule of simulation steps, so they are deterministic and replays pass. Lift 90 m/s² (the fumarole 110) so the air catches a fall within about two metres; first tried at 46 and 60, which let the miner sink to the floor of the pit.
- **Black glass (obsidian) grips** (slip 1.2): the skill on a narrow ledge is to land on it, not to fight sliding. Glass slopes are the slide mechanic; the rock under them is ordinary rock and the glass is drawn along the slope.
- **One height-driven look blend** (`LookBlend`): every rock, wall, light and backdrop takes its colours from the height, mixing two biome looks across the blend zone (140 to 160 m). Backdrops cross-fade, ash replaces embers.
- **Layouts from measured jumps.** `tools/world/cinder.py` reads a table of where each kind of jump lands (running full, middle, tapped hop, standing; measured from the movement code) and puts every shelf, ledge and far side there. Pits deeper than 2 m get steps out. The route author gained a `land` command that fails the build when a landing is at the wrong height, so a jump that overshoots a shelf can no longer pass by luck.
- **A name card** shows the first time you climb into a new biome in a session ("Cinder Terraces / where the fire forgot itself").
- **Back props have their own layer** above every chunk's wall, so a tall prop (the mirror) is never cut where two chunks meet.
- **Sounds:** a vent roar near warm air, a breath when a vent starts, a glassy tick when landing on black glass (all synthesized, D-043).

## D-052 Ruben's notes on 0.4.0: slippery glass, clear vents, a way back (17 Dec 2026, Ruben's direction)

- **Black glass is slippery now** (grip 0.7, slip 0.3), replacing the gripping glass of D-051. Ruben: "flat slippy blocks arent slippy enough". On flat glass you slide more than three times as far as on basalt before stopping; glass ledges are laid 1.8 m longer to leave room for that (`GLASS_REST` in `tools/world/cinder.py`).
- **Ramps carry a material.** A glass slope is slippery itself: standing on it slides you down, and walking up it runs at 35% to 100% of normal speed depending on how slippery it is ("climbing up slippy blocks should be a bit harder"). A rock slope still holds you. Tests: `test_glass.gd`.
- **Slides go less far** ("some of the slide and jumps you go a bit further than you think"): the top slide speed is 12 m/s instead of 15. The slide jump still flies further than a running jump, as taught.
- **Vents have three states that read at a glance:** on is a tall bright column rising out of the mouth with sparks; about to start (the last second of a pause) flickers, spits sparks and gives a short hiss; off is no column and a dark mouth. The simulation decides; the picture only follows it.
- **A tunnel back at 274 m.** The ditch below the Obsidian Mirror now has a low tunnel walking back up to the vent before it, so a fall there costs a walk, not a pylon return. The world builder gained `carve()` to cut a passage through rock.
- **The invisible wall after pressing R** was a 32-bit rounding: pylon heights were stored in single precision and the miner was placed a hair under the floor, inside the top slab. A return to a pylon now settles the miner exactly on the floor (`PlayerSim.settle`, 3 tests).
- **Arms:** elbows always fold down and back, never the wrong way. **Cable close-up:** the loose wires come out of the broken strand ends. **Work site:** new lines ("No one has the courage to bring up those crystals." / "Haha. I do."), no talk of pay, and three workers in the background (one digging, one carrying, one watching from the gangway).

## D-053 Biome 3, the Basalt Colonnades: moving columns, rings in the world (17 Dec 2026)

- **Moving columns** are part of the simulation: each rises and sinks on a fixed schedule counted in steps (wait, rise with a smooth start and stop, wait, sink), so a replay always meets them in the same place. Standing on one carries you; one rising under you lifts you, never passes through you. Columns that sink into a pit go all the way down to its floor, so nobody is ever shut in.
- **Rings in the world** hang from rock 1.5 to 2 m above them. Where a release lands is measured from the movement code and written into the layout (tools/world/colonnade.py, RING_LAND); every landing is then proven by the recorded run.
- **A catch above the usual swing height** used to hold the miner still for a second or more. Now the swing starts from the catch like a pendulum and settles to the usual height within two sways (test added).
- **Second Ring (mirror):** a tall hall where the rings are taken leftward along a gallery, every gallery deck no more than 4 m over the hall floor.

## D-054 The difficulty promise (17 Dec 2026, Ruben's direction)

Ruben: every level brings its own gimmicks, they come back in later levels and build up, difficulty rises steadily, and the last levels, the last above all, are among the hardest in 2D games, by pure skill, never luck or bugs. How this is held: teach, test, twist, exam for every new idea (check_plan.py); later biomes reuse earlier ideas in combination (the curriculum's callbacks); difficulty never drops between biomes; no randomness in gameplay; every obstacle has a recorded solution replay and the build fails without one.

## D-055 Ruben's notes on 0.5.0: speed, pylons at the entrance, hold R, hold S (17 Dec 2026, Ruben's direction)

- **Speed, no visual change.** The freezes on older PCs came from building the next stretch of cave in one frame (up to 475 ms), rebuilding the far background at level borders, and the release-dots preview. Chunks are now built in stages, at most 3 ms per frame, finished at once only when the miner is within 10 m; nearby box lookups use a cached index; backgrounds are built a layer per frame ahead of time, with a margin so they are not dropped and rebuilt at a border; the dots are worked out over two frames. Measured over the recorded climb: worst frame 475 ms to 14.5 ms, 99th percentile 10.6 ms to 5.5 ms. Nothing drawn changed.
- **One pylon at the entrance of each level**, not in the middle (check_plan.py requires the checkpoint in the first segment). The old middle stones are now plain rests.
- **Hold R to recall.** A ring fills around the miner in 0.9 s; letting go early cancels. Taught by a short hint when the first pylon lights, and repeated (at most every 150 s) when the miner has been 5 m below their best height for 90 s.
- **Sliding only while S is held.** Flat ground: a crawl. Ordinary slope: a short slide that slows. Glass: a real slide, and the slide jump. A chute too steep to stand on still always slides, and glass still slips you back if you stand still on it (that is the glass, not a slide). The playground slope became glass so its slide-jump lesson still holds.
- **Early ring misses are cheap.** In ring courses before the exam, a step pillar stands beside each landing pad, so a missed throw is one short climb back. The biome 3 exam keeps its full cost. Ruben: it gets much harsher later.
- **A new kind of ring catch, the drop-in:** run off a high edge without jumping and catch the ring on the way down (B03-S12-O01, catalogue modifier `drop_in`). More kinds follow in later levels.
- **Fewer tips.** 15 signs that repeated something already taught were removed.

## D-056 A colour per level (17 Dec 2026, Ruben's direction)

Every level has its own colour grade, through the spectrum from red at the bottom to white at the Rim: red, orange, gold, green, turquoise, cyan, deep blue, indigo, violet, magenta, almost black, pink, lavender, pearl grey, glacier blue, very pale blue, bluish white, white. The plan palettes are generated from this order (`tools/plan/biomes.py`, shown in BIOMES.md). In game the Cinder Terraces became orange and the Basalt Colonnades gold, since they read as snow. The gold is kept cream and muted at the rims so the yellow hazard accent stays the only strong yellow.

## D-057 Stretching the climb to 5 km (17 Dec 2026, Ruben's direction)

Ruben asked for 5,000 m instead of 4,050 m, with the empty space filled with content, not stretched. Plan: every level grows by about 23 % (heights, time, obstacles scale together, about 20 hours and about 1,320 obstacles). Levels 1 to 3 get new obstacles to reach their new heights. This lands with build 0.6.0, together with level 4, because the plan and the built world must change together or the validators fail.

Done: heights 185 to 370 m per level (5,000 m), time 37 to 93 min (about 19.5 h), obstacles 62 to 86 per level (1,324). Levels 1 to 3 got 40 new obstacles (14, 13, 13), each with its recorded solution; four of them sit in the longest stretches of plain steps between obstacles so the extra height is climbed, not walked. The test shaft, the opening's depth line and the texts now say 5,000 m. Biome heights are read from the plan by the world builders and the tests, never typed in twice.

## D-058 Level 4: moss wall kicks and long chains (17 Dec 2026)

The plan (bible §6, beats) teaches moss walls in level 4. Under D-029 (no climbing on rock) a moss wall is never climbed or clung to: you jump into it and kick off it in the air. Rules: the kick needs moss (material flag `kick`), it needs a fresh wall (never the same side twice before landing), it gives a fixed push up (1.55 m) and away (5.2 m/s), and for 0.13 s the air control is locked so the kick reads. That keeps a single wall from being climbed and makes a chimney of two walls the shape to climb. Wet rock bands in a wall are built as separate boxes so no moss hides behind them.

Long chains and old ropes are the second wave of hooks (still the same red ring at the top, D-037): the pickaxe bites anywhere along them, the bite sets the rope length, and the swing still runs by itself. A hemp rope creaks instead of clanking. Every swing ledge is checked against the measured running jump so the rope is the only way across, and against the swing arc so the sway never brushes it.

Fall budgets for Soft Wall, Patchwork, the Warm Spring Wall, Lean In, Overgrown Columns and the Hanging Garden were raised (5 to 8 m): a missed kick costs the height of the chimney, and the plan's first numbers were set before the kick existed. The Throat keeps its 10 m.

Built heights drift above the plan in the middle of the level (up to about 28 m in the Throat, because chimneys climb fast) and come back to the plan by the Hanging Garden; the level ends at 810 m as planned.

## D-059 The final brief: names, the Sigh, no mantle, real water, the new start (17 Dec 2026)

Ruben sent a final brief (`docs/FINAL-BRIEF.md`). It wins over the design bible wherever they differ. `docs/PROGRESS.md` is its checklist, ticked only when a thing is built and tested.

- **Names.** Every level has a short name in both languages (The Hearth / Le Foyer, Ash / Cendre, Columns / Colonnes, Moss / Mousse, Mushrooms / Champignons, The Drip / Les Gouttes, The Flood / La Crue, Crystal / Cristal, The Old Mine / La Vieille Mine, Machines, The Dark / Le Noir, Wind / Vent, Magnet / Aimant, The Pale / La Pâleur, Frost / Givre, Glacier, Fractures / Failles, Whiteout / Le Blanc). The shaft is **the Sigh / le Soupir**: short, and it is what Tomas already says of it in the lore ("I said it sighs"). Internal keys (hearth, cinder, basalt ...) are unchanged so no data moves.
- **No mantle.** The brief lists "mantle" in two places, but its own rules (section 5 and 13) and D-029 forbid pull-ups and climbing on rock. The explicit rule wins: there is no mantle. Ledges are reached by jumping.
- **Variety.** Something new every 5 minutes is enforced on every built level by `tools/check_plan.py`; planned levels are tightened to that rate as each one is built.
- **Releases.** The Release workflow is started through the GitHub API from the workspace, so each milestone gets a GitHub Release without Ruben clicking anything (replaces the owner step of D-018).
- **Music and lore** go ahead as proposed (synthesized score, route A; `docs/LORE.md` as written) unless Ruben objects: the brief says not to stop and ask.
- **Real water.** Water is a rectangle in the simulation (`waters` in each chunk: `at` [x0, surface], `w`, `depth`, `flow`). The body knows what share of it is under (`wet`). Under water: buoyancy toward a float line (72 percent under), quadratic drag that stops any fall without a stagger, left and right swimming, S to dive, Space for a stroke, Space at the surface to jump out (a rising body jumps higher, so dive, rise, jump is a technique). Shallow water is waded and slows the run. There is no air meter: water never harms (no death, pillar 2). It is deterministic like everything else, and the replay snapshot includes it. Currents (`flow`) are stored and applied but first used in level 7.
- **The start.** The steep visible chute read as a "goofy slope". Now the stream runs out of a low mouth in the wall, dark inside, and falls into a real pool 1.6 m deep with a bank you wade out on. The mouth is 3.9 m over the water: no jump from the water or the bank reaches it. The arrival scene slides the miner out of the dark, drops him in, floats him to the shallows and wakes him there. From x = 17 m on the level is exactly as before, so the recorded route past the start did not move. The camera may now look 2.7 m under the first floor so the pool's bottom shows.

## D-060 Level names in two plain words, the pylon flyover, banners side by side, Windows only (17 Dec 2026, Ruben's direction)

- **Level names.** Ruben asked for names that are "cooler" but in simpler words. Every level is now two plain words that sound good: Rock Bottom / Le Fond du Trou, Ashfall / Sous la Cendre, Gold Pillars / Piliers d'Or, Green Hollow / Le Creux Vert, Glow Forest / La Forêt Lumineuse, Endless Rain / Pluie sans Fin, Deep Water / Eaux Profondes, Singing Crystals / Cristaux Chantants, Ghost Mine / La Mine Fantôme, Iron Heart / Cœur de Fer, Pitch Black / Nuit Noire, Wild Wind / Vent Fou, Strange Pull / Force Étrange, Salt and Bone / Sel et Os, Frostbite / Grand Froid, Blue Ice / Glace Bleue, Breaking Point / Point de Rupture, White Storm / Tempête Blanche. This replaces the names of D-059. Internal keys are unchanged.
- **The pylon flyover** (`game/src/play/flyover.gd`). The first time a pylon is lit the miner comes to rest, black bars close, and the level's number and name arrive low on the left, where they stay until the end. The camera leaves the miner, widens to twice the usual view and runs the level along the middles of its obstacles from this pylon toward the next, carrying its own light. It is fast (about 80 m/s, 7.5 to 14 s a level) and stops at 93 percent of the way, so it promises the place without teaching a jump: no spoilers. At the end it noses down as the picture goes dark; in the dark it moves to a point 11 m above the pylon and comes down onto the miner while the picture returns, ending exactly on the framing the camera would rest at anyway, so the handover is not seen. Then the bars open and the name lets go last.
  - Render only: the simulation keeps stepping with no input, so replays and tests do not know it exists. It is off in recorded runs and tests, on in the real game.
  - It never shows unbuilt cave and never hitches: the camera's clock is held back until the stretch ahead of it is built, and cave building is given a little more time per frame while it flies. The miner's own stretch stays built, so the return costs nothing.
  - The whole HUD is put away during it; the scene has its own fade and a soft vignette.
  - It cannot be skipped. It plays once per pylon per save. When the speedrun timer is built, the timer will stop during it.
  - The level-name card that used to appear on crossing into a level is not shown when the flyover has the job.
- **Banners** (online part, built after the 18 levels as Ruben asked): banners at the same place stand side by side along the ledge, never on top of each other; a crowded place gathers into one pile of stones with a count that opens when you stand by it. Walking past shows the player's name, height and play time for a moment. Everyone who finishes has their banner planted at the Rim.
- **Windows only.** "you only need to build these for windows and its a personal project so dont worry about fancy things on github". The export and the Release workflow now build the Windows file only. `BOOT_CHECK=1 tools/ci/export.sh` also exports a Linux binary into `dist/check/` so the workspace can start an exported game once; it is never shipped.
- **Pace.** At 14:15 Ruben asked for no more photos, previews or builds for a while: build levels and mechanics, keep to the brief. Builds and photos resume when he asks, or when a large block of levels is done. Everything is still committed and pushed as it is finished.
- **Tooling.** The screenshot helper saves several frames in one run (`--shot-frames=100,300,480` writes `out_100.png` ...), so a whole scene is checked with one start of the game.


## D-062 No ore veins, fewer help steps under the rings, and no ring skipped by a jump (17 Dec 2026, Ruben's direction)

- **No ore veins.** Ruben: the glowing minerals at the start were useless. The Hearth's "Warm Veins" segment is now **Loose Stone** (B01-S05, a test of the pickaxe with gaps and shelves: a plug before a gap, stones on shelf lips, a plug on an island). The "mining" item is gone from the curriculum and the "Ore n" chip from the screen; veins still exist in the simulation (the test shaft uses them) but no level places one.
- **Help steps fade out (level 3).** Ruben: "make the help pillars slowly have less and less so the player gets more and more independent". The step beside a column top that climbs straight back onto it after a missed ring is now counted per obstacle (`help=` in `ring_course`): every pad in B03-S12-O01 to O03 and B03-S13-O01, then two of three, then one, then none (B03-S13-O05 and all of B03-S14). A pad without a step is a slab held by a stone stem drawn behind it, so you walk under it: a miss there walks back to the last pad with a step, or out of the pit by the steps on its near side. In the Second Ring hall only the first deck keeps its shelf: the hall floor runs under every deck, so a shelf onto a later deck let a miss of an earlier ring walk under and climb onto it (a skip). Later misses there walk back to the step at the right wall. The recorder proves every such way back (`must_work`).
- **No ring skipped by jumping.** `tools/dev/probe_skips.sh` records the route to a mark (in /tmp: the real route is untouched) and, for every ring crossing on it, searches with the real simulation and no mouse: standing jumps, running jumps from a grid of take-off points, taps, short hops, jumps pulled back at the top, late jumps in coyote time, walking off, and a second jump the moment one lands, from the edge and from everything reachable from it (pit floors, steps, pillars, moving columns at eight moments of their cycle). On the old level 3 it found 27 of 50 ring crossings passable without the ring: a running jump from the very lip reaches farther than the old reach table (the body overhangs the edge, and coyote time adds a step), the hall decks were a jump apart, pads stood within a jump of the pit floor or of the steps out of the pit, and the hall shelves above. The rule now (`colonnade.py`): whatever comes after a ring stands at least `NO_JUMP` = 2.8 m over anything you can stand on below it (no jump rises 2.6 m), and starts beyond `JUMP_MAX` (measured: 5.48 m on the level, 5.0 m one metre up) plus 0.3 m from every place to stand before it, the pit's steps included. Short throws hang their ring further out to keep that; some throws are longer than before, the drop-in ring hangs 1.8 m under its edge instead of 3 (so the deeper pit stays in the segment's fall budget). Every ring gap carries a `must_fail` that tries every take-off, coyote included, and must not land beyond the ring, and each course without help proves that no jump from its pit floor reaches the next pad.

## D-063 Fifteen levels, a colour each, timing that tightens all the way up (17 Dec 2026, Ruben's direction)

- **Fifteen levels.** Ruben: "make the goal 15 levels now instead, this means levels will have to get a bit longer from now on but i need you to pack the mechanics and content in more." Still 5,000 m and more than 15 hours. Three pairs of planned levels become one each, keeping every mechanic: Endless Rain and Deep Water are **Deep Water** (rain caverns, then the drowned galleries), Ghost Mine and Iron Heart are **Ghost Mine** (the old workings, then the iron engines), Frostbite and Blue Ice are **Blue Ice** (first frost, then the glacier). Levels 1 to 5 keep their heights; levels 6 to 15 are 340 to 440 m each, growing. Their beats are the old ones joined, and levels that were not merged are filled out with more rooms as each is built. Plan checks moved with it: up to 120 obstacles per level, 280 to 400 segments, callbacks required up to level 12.
- **A colour and a theme for each level, blending up to the blizzard.** Ruben: "make sure from level 6 - 15 each level represents a unique colour and theme that transitions well from the last level up to the blizzard at the top." From level 6: ocean blue (Deep Water: rain, then the old sea), violet (Singing Crystals), magenta (Ghost Mine: lanterns, then furnaces), almost black (Pitch Black), rose (Wild Wind: the first daylight), lavender (Strange Pull: iron and aurora), pearl grey (Salt and Bone), ice blue (Blue Ice), silver (Breaking Point), white (White Storm). Each blends into the next through the height blend (D-056). Palettes in `tools/plan/biomes.py`.
- **Tighter and tighter, with rhythm and pauses.** Ruben: "going up and up the jumps and timing need to get tighter and tigher with more rythem and pauses and extreme difficulty." Each level now has a tightest-timing target (`TIGHTEST_WINDOW_MS`, shown in `docs/BIOMES.md`): 500 ms at Rock Bottom, 170 ms in Green Hollow, 100 ms in Singing Crystals, 50 ms in Salt and Bone, 25 ms (three frames) at the Rim. The recorded route measures every window, and `tools/check_variety.py` already fails a level whose windows widen as it goes. Timed rooms come in rhythm: a timed run, then a ledge to pause on and read the next beat. The first is the **breathing stair** in Green Hollow: cracks in a wet stair breathe warm air on a shared beat; jump in as a breath starts (a 150 ms window), ride it up, wait on the ledge for the next one. Too early or too late drops you into the crack, and the next breath only lifts you back to the ledge you left.
- **Rhythm modifier from level 6** (was level 10), dark from level 9, wind from level 10.

## D-064 Hold to skip the opening (18 Dec 2026, Ruben's direction)

- **Hold jump to skip.** Ruben asked to "allow skipping cutscene also by holding space for 5 seconds". This replaces the "cannot be skipped" rule of D-040: the opening still plays by itself and asks nothing of the player, but holding jump (Space, or the controller's jump button) for 5 seconds ends it (`game/src/opening/opening.gd`). While jump is held a small ring fills in the lower right corner, beside the jump key cap and "Hold to skip" / "Maintenir pour passer"; nothing shows otherwise, so a first viewing is not disturbed. Letting go empties the ring again (three times faster than it fills). The 5 seconds are real seconds, not the scene's speed, so a faster test speed never makes it easier or harder.
- **Level 4 holds 60 obstacles.** Green Hollow is at its full planned height (595 m to about 814 m) and dense: fifteen rooms, many of them tall towers and multi-part courses, 60 recorded obstacles. Its plan target is now 60 (was 67). The 7 obstacles are moved to Deep Water (level 6), whose target is now 99 (was 92), where the merged rain caverns and drowned galleries have the room for them. The total stays the same.
- **Green Hollow's fall budgets match its rooms.** The towers of 0.7.2 cost more on a slip than the budgets written before them (Ruben asked for falls that cost more as you climb). The level's normal-mistake cap is now 17 m (was 16), and three segment budgets are raised to the worst slip their rooms really have: Patchwork 17 m (a slip near the top of the second flue costs 16.6 m), Overgrown Columns 12.5 m, Grip, Swing, Land 8.5 m. The other Green Hollow budgets are written out so they stay exactly as they were.
- **A level is declared built only when it is complete.** `tools/world/build_world.py` used to declare every level with a room in it "built", so a level still being written (Deep Water now) failed `tools/check_obstacles.py` for having fewer obstacles than planned. A level is now declared built once it holds its planned number of obstacles, and stays declared, so a built level that loses rooms still fails the check.
- **Green Hollow under the variety check.** With its target at 60 obstacles Green Hollow counts as complete, so `tools/check_variety.py` enforces it (it only reported on it while the level was short). It found five structures shared by three or four rooms each (four groups of rope rooms, one of moss flues), and the Moth Lantern's timing looser than Patchwork's. Eight rooms changed, each toward what its plan already said: the Root Cathedral's first ring and last rope pair land on wet rock ("hooks over slick ribs"), its "one release that has to be right" lands on a narrow root and goes on across a crust; the Moth Lantern's rope lands on a column top, its chain swing ends in the running gap its obstacle always listed (`run_gap`), and its rope pair lands 0.6 m higher on a 1.5 m ledge (it is marked narrow); Grip, Swing, Land's last swing and the Hanging Garden's wet landing are 0.2 m and 1 m higher. The Moth Lantern's flue now starts from that column top, which sets it apart from the two Patchwork flues. Every room is proven again by the recorder. The level now ends about 1.8 m higher, and everything above it moves up with it.
- **Deep Water's pylon and colours carry the level's key.** The rain caverns were written while they were a level of their own (key `drip`); in the 15-level plan they are the first part of Deep Water (key `flooded`). Their pylon still said `drip`, so the flyover from the Glow Forest pylon could not find it, and their blue look was never applied. The pylon, its flowstone carving (`game/data/beacons.json`) and the look (`game/data/looks.json`) now use `flooded`.
- **The light-jelly waits from a known moment.** Two Glow Forest rooms (Off the Jelly, Under the Gills) walked back from the edge after the jelly left, then waited for it to return. If you arrived late in its time away, the walk ran into its rest and the recording jumped on a jelly that was already leaving. When level 4 grew, the recorded climb arrived at such a moment. Both rooms now wait for the jelly to come and go first, so the walk always starts at the beginning of its time away, whenever the climber arrives. Nothing changes for the player.

## D-065 Singing Crystals mechanics (18 Dec 2026)

Level 7's four new mechanics run inside the fixed 120 Hz simulation (`game/src/sim/player_sim.gd`, `sim_world.gd`), with no randomness. They are tested in `game/tests/unit/test_crystal.gd`. A world with no crystal skips all of it, so levels 1 to 6 step exactly as before, and their snapshots are unchanged.

- **Clouded crystal** (material `lamp_crystal`, the old "lamp platform").
  - It is solid only while light falls on it. Otherwise it is a pale violet ghost you pass through.
  - The miner's lamp is a triangle from the shoulder along the aim: 6 m long (`LAMP_RANGE`), widening 0.36 m per metre, about 20 degrees each side (`LAMP_SPREAD`). A crystal block that overlaps the triangle wakes.
  - A crystal also wakes within 0.3 m of a beam (below).
  - After the light leaves, it stays solid exactly 60 steps, half a second (`LAMP_LINGER`). Then it clouds again.
  - It never wakes while it overlaps the miner's body, so it can never trap or shove him.
  - The aim the route already records is the lamp, so replays need nothing new.
- **Humming crystal** (material `note_crystal`, "resonance note").
  - Silent, it is a ghost.
  - A pick strike makes it sing and turns it solid for its note: 2.5 s, set per material in `materials.json` (`note`).
  - A new strike restarts the note.
  - The strike is the ordinary pick swing. It reaches 1.3 m from the shoulder and lands 17 steps after the press, on the first humming block along the swing before rock.
  - So a shelf is struck when it is beside you at chest height, never from on top of it.
  - It never turns solid while it overlaps the body.
  - Its brightness follows the note left, so you can see it fading.
- **Beams and prisms** ("beam redirect").
  - A beam is a straight ray from a crack (`beams` in a chunk: `at`, `dir` in 1/1024 turns, `len`).
  - Rock stops it. Crystal and moving columns let it through.
  - A prism (`prisms`: `at`, `r`, a list of directions, a start index `k`) lying within its radius of the ray sends the ray on in the prism's current direction.
  - Each prism is visited once per ray, and a ray turns at most 8 times (`BEAM_PIECES`), so a loop cannot hang the step.
  - Striking a prism (0.2 m of forgiveness) turns it to its next direction, in a cycle.
  - Clouded crystal within 0.3 m of any piece of the beam is lit, as by the lamp.
- **Dark crystal** (material `beam_crystal`, `"lamp": "beam"` in `materials.json`).
  - A deeper violet slab that only a beam wakes. The lamp is too weak for it.
  - It lingers the same 60 steps after the beam leaves it. While a prism keeps a beam on it, it stays solid wherever you look.
  - Without it a beam would only ever do what the lamp already does. With it, "Turn the Beam" teaches something the lamp cannot.
- **Crystal rings** (hook kind `shatter`, "hook shatter").
  - The same red ring with its short chain (the hook look never changes); it bursts into shards when it breaks.
  - It catches like any ring. It breaks the moment you let go, or when the swing turns round the second time, which drops you into the air as a release would.
  - A broken ring cannot be caught. It grows back whole after 720 steps (6 s).
  - One swing, no second try.
- **Crystal rings, the look** (added with the level's second half). The ring itself stays the same red ring. Only its mount changes: no bolted plate, its chain grows out of a small cluster of violet crystal on the rock. That cluster is the one sign that this ring breaks.
- **Bell rings** (hook key `bell`: a rectangle `[x0, y0, x1, y1]`, "The Crystal Organ", set piece SP-0801). Added with the level's second half.
  - The same red ring and chain, a static ring that holds as long as you like. Its chain hangs from a bell of rose crystal instead of a plate.
  - Catching it sounds every humming crystal in its rectangle, exactly as a pick strike would: solid for the note's 2.5 s, restarted by a new catch, never inside the miner's body.
  - Why: the plan asks for "a wall of rings, each a different note; hook them in the order the cave hums". A strike reaches 1.3 m, so with strikes alone a shelf can never be sung from a ring. The bell lets a ring sing a shelf far from it: the shelf you land on, the shelf under the next ring (a catch if you miss it), or a whole bridge whose note lasts just its length. The note's timer, not a new one, sets the rhythm.
  - The world builder writes it as `W.hook(..., bell=(x0, y0, x1, y1))`. The sim keeps it in `SimWorld.hook_bell` and sounds it in `PlayerSim._ring_bell`, on the step of the catch (`ev_bell`). Tested in `test_crystal.gd`.
- **Supports.** Crystal slabs are held like every platform, by drawn violet crystal struts (support style `crystal`, checked by `tools/check_supports.py`).
- **Determinism.** All state is in the replay snapshot (glow timers, prism directions, ring timers) when the world has crystal. It is reset when the world resets: crystal clouded or silent, prisms at their start, rings whole.
- **Recorder.** Rooms wait on these with ordinary route conditions: aims (`@x,y`) for the lamp, strikes, and step counts after a strike or a release. No arrival time is trusted.
- **Changes after Ruben played the level (18 Dec 2026).** These replace the numbers above where they differ.
  - **Thin lamp.** The lamp widens 0.18 m per metre (`LAMP_SPREAD`, about 10 degrees each side), half what it was: it lights the slab it is aimed at, not the room.
  - **The lamp never does a beam's work, and a beam never does the lamp's.** Clouded crystal answers the lamp only, dark crystal a beam only (the line above about clouded crystal waking in a beam no longer holds). Every prism room proves it with a `must_fail`: the prism left alone and the lamp full on the dark slab, any hop, never lands (`needs_beam` in `crystal.py`).
  - **Timed prisms.** A struck prism holds its turn 3 s (`PRISM_HOLD`), fades for 1 s (`PRISM_FADE`), then swings back to where it started. The strike zone is wide: a swing aimed within 0.6 m of a prism (`PRISM_NEAR`), up to 2 m along the aim (`PRISM_REACH`), turns it. A room never asks the light to outlast that: in The Light Lift (B07-S09-O02) the prism is struck from the column as it waits at the bottom, not from the floor long before the ride.
  - **Every pit has a way back a player can find, proven.** Every pit has a `must_work` climb out. In a prism room it is proven a second time on the first turn of the prism, with the dark slabs lit: nothing lit may hang over the pit's step (Turn the Beam, B07-S07-O01, moved its slabs past the step after Ruben was stuck under them at 1,625 m). Where a lit slab lies over the step by design (Swap the Beam, B07-S08-O01), the proof is the too-slow case: the light swings back, the slab goes dark, and the steps lead up again.
  - **Rings are hung inside a jump, never at its top.** A ring 5.8 m over the floor you jump from was caught only by the top of a full jump, from a strip of floor 0.6 m wide (Ruben, 1,478 m). Rings are now hung 5.4 m up (B07-S01-O02, S09-O07, S11-O02, S11-O03, S12-O05), and the jump for the first one is measured by a search (`tk`, the take-off must work over at least 0.65 m of floor: 100 ms at a run).
  - **Rooms wait on state, never on arrival time.** The Low Door (B07-S05-O02) once landed 1 cm short of its bridge in a whole climb because its tap started from wherever the stop had left the miner; it now walks to the edge first.
  - **Placement check** (`tools/check_placement.py`, in `check_all.py`). Over the built world it fails on a ring whose swing (chain plus ring, 60 degrees each side, the miner's half width swept along) meets rock; a ring within 0.6 m of a wall or ceiling other than the rock it hangs from; a ring at the very top of a jump (5.65 to 6.3 m over a floor beside it); and a prop or a piece of crystal dressing with no rock near its anchor, or buried in rock. Levels 1 to 6 were built before it and are only reported (warnings, counted per level); from level 7 on every finding fails the build.
- **Striking humming crystal, after build 0.7.4 (Ruben: "clicking on the crystals to make them glow is buggy a lot of the time clicking does nothing and its hard to tell the difference between them and the light up crystals with the torch"; "allow clicking on the crystals even when jumping").** These replace the strike rule above where they differ.
  - Why clicks were lost: (1) the strike was one thin line along the aim, tested once, 17 steps after the click, from wherever the miner had got to by then: jumping or falling he was a metre or two from where he clicked; (2) a click while the pick was still going round (0.28 s) was not a swing at all; (3) a click that went down and up between two frames was never seen (only Space had a latch); (4) the line had to pass through the slab exactly.
  - Now every press of the button (also mid-swing) arms the pick for the swing's length plus 6 steps (`note_seek`, in the snapshot of crystal worlds). Each of those steps looks along the aim as it is then, out to 1.9 m from the shoulder (`NOTE_REACH`), within a band 0.3 m wide at the shoulder widening 0.15 m per metre (`NOTE_NEAR`, `NOTE_WIDEN`), for the nearest humming crystal with no rock in between; the first found sounds on that very step. The old strike at the swing's impact still runs and restarts the same note (one chime: the view does not sound it twice), so the note's timing in rooms struck the old way is unchanged.
  - Never one under the feet: a slab whose top is at or below the feet is not struck, by the new search or by the old line (whose tip could just touch a slab underfoot when aimed straight down). A shelf is struck beside you, never from on top of it.
  - Controls: a click that starts and ends between two frames is latched, as Space is.
  - The look (`CrystalProps._note_slab`): humming crystal is warm amber-gold, cut in a row of tuning forks (two prongs on a stem), with a small pale pick-mark cut into its top edge; asleep it pulses gently (alpha 0.36 to 0.56), struck it flashes bright and fades with its note; sparks are gold. Clouded (lamp) crystal keeps its pale violet clouded planes; dark crystal stays magenta. A bell ring's bell is amber too, the kind it sounds.
  - Tests: `test_crystal.gd` (a strike rising, at the top, falling, falling at 20 m/s and drifting sounds on the press's step; a second click mid-swing sounds at once; a click before the crystal is in reach sounds when it comes in reach; underfoot never; rock between, never).

## D-066 Level 6, the drowned galleries: dives, rings under water, and the height (18 Dec 2026)

- **A deeper dive throws you higher, exactly.** Holding S now sinks you steadily (`swim_dive` 24, more than buoyancy). The body remembers how far under its float line this dive went (`dive_depth`); a jump out of the water as the head breaks the surface gets 2.2 m/s more for every metre of it, up to 3 m (`breach_depth_gain`, `breach_depth_max`): about 2 m over the water from a short dive, about 4.2 m from the deepest. A fall into water counts as a dive. Floating at rest, or leaving the water, spends it. This is what lets the drowned galleries climb: banks and walls higher than a jump, below the deepest breach, or higher than any breach where a ring is needed (`tests/unit/test_water.gd`).
- **Rings under water (Ring Below).** A ring whose point is under a surface swings at 0.55 of its speed: the same arc, slow and heavy (`hook_water_slow`). Let go under water and the water throws you out as a dive does: you leave the surface at the speed of the same release in the open air plus the dive gain for the depth, so a deep ring throws you higher than any breach. Caught rising from below, the ring hangs you under it; a catch level with a ring next to a wall stalls the swing (the pendulum has no speed at its top and the wall turns it), so the rooms have you dive past the ring and catch it on the way up. Currents do not act on a miner hanging from a ring: "Against the Flow" uses the ring to hold you where the current would not let you swim, not a swing lengthened by the flow.
- **Recorder conditions** for rooms in water and with swaying rings: `wet>=`, `wet<=` (how much of the body is under), `ring_x>=`, `ring_x<=` (where the aimed ring is now). The snapshot carries `dive_depth` only in worlds with water, so the fingerprints of levels 1 to 5 did not move.
- **Height.** Level 6 now climbs about 431 m from its pylon to First Glints (99 rooms), more than the 340 m in the plan: the rain caverns climbed faster than planned (+154 m by S11 against about +100), and the rings under water throw you up 4 to 7 m a room. The plan height of level 6, or the start of level 7, has to follow.
- **Water need not sit in a basin.** The Rising Column (S30) is water standing in the air, flowing up (`flow` (0, 4)): it carries you to its top, and a jump as the head breaks its surface carries that speed into the breach. Waters must not overlap: the simulation keeps each water in the chunk of its surface and answers the first one it finds, so where two overlap across chunks the wrong one can win. The column stands beside the sea, not in it.
- **Timing windows against the 115 ms target.** Measured from the recorder's searches (working values times their spacing, divided by the speed at the let-go; steps times 8.3 ms): the drowned galleries' tightest let-go is now about 117 ms (the high ring of the Old Sea and of the Last Swim, 50 ms before their ledges came down 0.4 m), Breach to the Ring about 150 ms. The first rain-cavern rooms, built before, are still tighter than the target and come at the start of the level: S07-O01 83 ms, S01-O03 92 ms, S11-O04 95 ms, S01-O01 97 ms, S08-O03 98 ms; they want widening before the re-record.
- **Moving rings are read from the floor.** The swaying-stalk rooms S12-O02 and S12-O04 waited on the stalk while hanging from a ring, so the swing had settled by a different amount on each arrival and the whole climb from the pylon missed S12-O04. They now wait on the floor for the stalk to swing back, then forward, and the beat starts there.
- **The ocean-blue look.** The level's colours in `game/data/looks.json` were keyed `drip` (the old Endless Rain); the biome is `flooded` since D-063, so level 6 drew in the plain look. Renamed: the rooms below 1,358 m are now ocean blue. Above that the blend turns to Singing Crystals (B07 starts at 1,380 m in the plan) and B07 has no colours of its own yet, so the top of level 6 (S23 on) draws warm until the plan height follows the real one.
- **Not built yet:** The Ferry (S28, set piece: a raft of oil drums riding the river, steered by rings overhead) needs a raft that rides a current in the simulation.

## D-067 The opening reworked: English names, a real door, the long break (18 Dec 2026, Ruben's direction)

Ruben watched the opening and asked for English names, a hut door that works, no man standing over the hole, better crystals, and a much longer descent where the danger builds one piece at a time.

- **Names.** The miner is **Alex Carter** (was Moreau), the rigger **Jess** (was Inès), the driver **Tom** (was Tomas). Halden and Bram stay. Changed in the opening, both languages and `docs/LORE.md`. The translation keys now name the role, not the person (`OP_NAME_MINER`, `OP_NAME_RIGGER`, `OP_NAME_DRIVER`), so a rename never touches code again. The 1913 and 1974 names in the lore (Ferrier, Marchetti and the rest) were not shown to Ruben and are unchanged.
- **The hut door** is a leaf hinged on its left post that swings outward. The wall to the right of the doorway and its post are painted a second time in front of the people (`_hut_wall`), so whoever steps out passes behind them. The camera follows level; the old follow offset pulled it down to the floor.
- **The camp.** The foreman stood on the far wall of the hole. He stands by the rig's near leg now, on the snow; the second floodlight's foot moved onto the far lip.
- **Heartglass** in the shaft is drawn by `OpeningSets.heartglass`: a collar of host rock, lit seams running back into the wall, a pool of light on the rock, six-sided crystals with pointed ends, small ones at their feet, slow glints. Three small growths down a working face close to the cable, and the biggest under a lip where the wall is cut back, out of reach (`shaft_edge`).
- **The descent, the mining and the break are one sequence of about 90 seconds** (was about 35). Order of the signs: clean work on the first growth; a creak on the second; a strand fraying far above (close-up) on the way to the third; a slip of the winch on the way to the big one; the red strand parts and the crew at the rim see it and shout; the miner swings for the stone three times, strands parting; the pickaxe goes in; the cable comes down past the miner and hangs on the harness; the crystal cracks and lets go; the crew at the edge; the fall as before.
- **The rim set is kept alive during the descent** (hidden, not freed) so the cutaways to the crew use the real set and cast. It is freed when the fall begins.
- **The cable falls with the miner clipped to it.** It parts far above, so its whole length comes down and hangs from the harness: its weight is what starts the crystal cracking. Nothing here flashes: the strand breaks keep their one soft glint.
- **No new sounds.** Crystal cracks use `glass` and `chime_c` pitched down, the shatter `rubble_break`, the strands `snap` pitched up and quiet, the falling cable `chain` and `whoosh`.
- **Development switches** (debug builds only): `--opening-seek=T` runs the first T seconds eight times faster, `--opening-times` prints each scene's length.
- **Each swing costs the cable, seen.** After the first swing two strands part in close-up; after the second a third strand lets its wires go one by one (close-up), then the crew; the last two part when the pick is in.
- **Broken-off crystals** are drawn as one simple outline (root, jagged break, root) with a pale band along the break. The first version drew the break as its own zig-zag polygon, which crossed itself and failed to triangulate every frame.
- **Length.** The shaft scene runs about 93 seconds; the whole opening about 3 minutes 30 seconds (measured headless, both languages). Nothing in the tests caps it.

## D-068 Feel fixes from build 0.7.3: a solid swing, a dependable grab, the knock-down, the geyser (18 Dec 2026, Ruben's direction)

Ruben played 0.7.3: the swing "bugs through" blocks, rings are hard to catch (under water above all), a big fall should drop the miner like a rag doll and let him get up by himself, and S under water should wind up a spin and shoot him up. All four live in the fixed 120 Hz simulation (`game/src/sim/player_sim.gd`, `feel.gd`), with no randomness; the drawing follows in `game/src/play/miner_view.gd`.

- **Why the swing went through rock.** The simulation already stopped the upright box while hanging, but the miner was drawn turned along the chain, so at a sway's end his legs reached up to 1.3 m past the box, into walls and ledges, and a wall turned the swing round at full speed. Catches also moved the body without any check (pulled in to the chain's length, or snapped to the top of the arc when caught high).
- **The fix, in the swing itself.** While hanging, the body is solid as it is drawn: the upright box (so a release is always clean) plus the body from head to boots along its lean (a 0.2 m thick capsule), turned toward the chain at 9 rad/s at most and never more than 60 degrees off upright. Every move while hanging is checked every 8 cm and bisected to the contact, so it never passes through or snaps. Meeting rock, the swing stops against it, the speed into it is lost, and it falls back from there and builds up again to its usual height at 1.2 m/s. Leaning out, the knees fold (the body keeps 55 to 100 % of its length, drawn the same), and a body blocked only by its lean keeps it or turns a little off the rock while the hands go on round the arc, so the feet slide off a ledge rather than pin the swing. A catch at or above the ring leaves the chain slack: the miner drops, as rock allows, until it is taut. The view draws the simulation's body line exactly (`hang_ux`, `hang_uy`, in the snapshot with `slack`). Tests: `tests/unit/test_swing_walls.gd`.
- **The grab.** The hands are swept from where they were at the start of the step to where they are now, and each ring and chain point is tested against the nearest point of that sweep, so no speed skips past a ring. Every reach (chain 0.75 m, ring 2.0 m and its shrinking later values) has a fixed **0.15 m** margin on top (`hook_grab_margin`). Swimming with the button up frees every ring to be caught again (water never let you land, so a ring let go under water could not be caught again before). Rooms set the difficulty, not the grab. Tests: `tests/unit/test_grab.gd`.
- **The knock-down.** A hard landing after a fall of 6 m or more (fall top to landing) puts the miner down for 0.6 s at 6 m, rising evenly to 1.5 s at 20 m and more (`down_fall`, `down_fall_far`, `down_time_min`, `down_time_max`). Keys do nothing meanwhile, and a key held through it must be pressed again. A soft landing (S just before touching down, moss, ash, water) is not knocked down, as it is not staggered. `down_left` and `down_total` are in the snapshot. Drawn: past 4 m of fall the body goes slack and turns over slowly (1.3 rad/s at most), arms and legs trailing; landing, he lies, braces on the pickaxe and stands. Tests: `tests/unit/test_knockdown.gd`.
- **The geyser.** S held on its own under water winds up a spin (from 0.15 s, full at 1.5 s; `geyser_min_time`, `geyser_full_time`). Letting go shoots the miner straight up: the feet top out at `geyser_top` (4.24 m) over the surface from a full wind-up, exactly the deepest dive's breach, and less from a shorter one along 1 - (1 - k)^1.5, which follows the old dive-for-n-steps heights within about 0.3 m. A and D steer the rise. S with A or D held is the old dive, and Space at the surface still breaches with the dive's depth, so the Deep Water rooms that swim under walls or breach keep their way. Drawn: he turns on the spot, up to 2.4 turns a second, never a blur, inside pale rings of current and rising bubbles; a bubble trail follows the release. `spin` is in the snapshot of worlds with water. Tests: `tests/unit/test_water.gd`.
- **Marks.** Levels 1 to 3 had no marks, so they could not be recorded on their own: B01 (the spawn), B02 and B03 (standing at their pylons) are added.
- **Routes.** The playground course lets go at 34.45 m instead of 34.0 (the swing now stops against the ledge it used to pass through). The fingerprints of every replay moved; the world route has to be re-recorded whole.
- **Letting go, after build 0.7.4 (Ruben: "when letting go it just drops me straight down", though the dots promised a throw).**
  - Why: the dots were worked out over two frames from a copy taken a frame earlier, and stayed up two more, so they showed a release up to about 6 steps old (12 at 30 frames a second). The best throw is at the front of the swing just before it turns round; one step after the turn the throw was the weakest one, backwards. A hand let go on the dots' promise landed on the other side of the turn: a short, low throw the wrong way.
  - The throw: for 0.12 s after the swing turns round at the top (`hook_late_release`, `turn_ago` in the snapshot), letting go still throws the way the swing was going, from the front, as high. A turn forced by rock is not a turn for this: the throw goes away from the rock at once.
  - The dots: `PlayerSim.predict_release` copies the simulation, lets go on the next step and steps it on with the keys held, every frame, so the dots are exactly the release the next step would give. It puts the shared world (columns, swaying rings, machines, boxes on and off) back as the real simulation left it. Tests: `test_hook.gd` (`test_the_hint_is_the_release_at_every_moment_of_a_sway`, `test_letting_go_just_after_the_top_still_throws_forward`, `test_the_hint_puts_a_swaying_world_back`).
- **Swaying rings, after build 0.7.4 (Ruben: "players shouldn't be able to swing themselves in the opposite direction of the rings").**
  - Why: hanging from a swaying ring, the body was carried by the ring but kept its own swing, the one that runs by itself at the same height, at its own pace (about 1.8 s a sway against the ring's 3 to 4 s). Half the time it went against the ring.
  - Now the swing on a swaying ring is a pendulum hung from a moving point. The ring carries the body; as the ring speeds up and slows down, the body is left behind and runs on (the ring's acceleration, read from the step, works on it). The body's own sway dies away (`sway_hang_damp`, 1.5 a second), so what is left is the swing the ring drives: in time with it, out past it at both ends, the body always going the way the ring goes. Never higher than `hook_swing_rise_max` of the chain. A catch takes the ring's motion (no speed of its own).
  - Letting go: thrown the way the body is really going (ring and swing together), with the ring's own speed added, sideways and up (`sway_carry`). Rings carried by machines (Ghost Mine) keep their swing as before; their release already adds the machine's speed.
  - Tests: `tests/unit/test_sway_swing.gd` (caught at every phase and either side, after the catch's sway has died the body never moves against a ring going faster than 1 m/s; wider than the ring; the throw carries the ring's speed; the dots are the release; exact).
- **A little climb on the chain, after build 0.7.4 (Ruben: "allow the player to climb slightly up and slightly down on the ring ropes but only a bit").**
  - Hanging, Up and Down (W and S, the arrows, the left stick) move the grip along the chain at 1 m/s (`hook_climb_speed`), at most 0.6 m either way from where it was caught (`hook_climb_range`, `rope0` in the snapshot), never shorter than `hook_min_length` nor past the chain's end. Rock in the way stops the grip where it is.
  - The swing keeps its angle (its height scales with the chain), so a shorter grip is a smaller, quicker swing, and the throw leaves from where the hands are. The dots follow, as they run the real release.
  - The swing still runs by itself: keys only move the hands, A, D and Space still do nothing while hanging. Drawn: hand over hand on the handle, knees coming up with each pull (`climb`, set each step for the view).
  - Tests: `test_hook.gd` (the rate and both limits, the chain's end, the same angle on a shorter chain, rock stops the grip, the throw and the dots follow, snapshot and copy exact).

## D-069 One build for everyone, updated from GitHub (18 Dec 2026, Ruben's direction)

- **Ruben:** "build updates into the game directly from github so 1 version can now be updated. block playing the game on any version before the LATEST just incase and make the game force roll out auto updates to everyone".
- **How:** before the title, an exported Windows build asks the public GitHub API for the latest release (`game/src/boot/updater.gd`). If its tag is newer than this build's version, it downloads `MineClimb-windows.exe` next to the running file, renames the running file to `.old.exe` (Windows allows renaming a running program), gives the new file its name, starts it and quits. The next start deletes the `.old.exe`. Nothing is installed and no key is needed: the repository is public.
- **Outdated never plays:** if the download fails, the screen says a new version is out and offers only Retry and Quit. If GitHub cannot be reached at all (no network), the game starts: there is nothing to compare with. When online play arrives, the server will refuse old versions too.
- **Releases:** every build is published as a GitHub Release by `release.yml` (Actions > "Release build"), started from the workspace through the API. Playtest builds run it with `checks` off: Ruben tests by playing, and the whole-climb route is no longer re-recorded for every build, so the route-replay tests would fail on rooms changed since the last recording. The validators and tests still run on every push in `ci.yml`. A release is marked latest.

## D-070 Twelve levels, 4,000 m; Singing Crystals under Deep Water; less help back up, then none (18 Dec 2026, Ruben's direction)

- **Twelve levels, 4,000 m.** Ruben: twelve levels in all, each packed with gameplay. Levels 1 to 7 are winding caves: Rock Bottom, Ashfall, Gold Pillars, Green Hollow, Glow Forest, Singing Crystals, Deep Water. Deep Water ends in a glass water tube that shoots the miner up to the foot of the real pit, the Sigh, at 2,000 m. Levels 8 to 12 are tall, straight-up shaft levels: Ghost Mine, Pitch Black, Wild Wind, Blue Ice, White Storm.
- **Singing Crystals is level 6, Deep Water level 7.** The crystal rooms (`tools/world/crystal.py`) now continue from Glow Forest and are numbered B06; Deep Water's rooms (`drip.py`) continue from the crystals and are B07 (obstacle ids, signs, measured windows renamed with them). Four crystal rooms used rain-cavern mechanics that are now taught later; they were rebuilt with older ones and proven again: the Long Run (B06-S02-O04, a quartz runway, was wet limestone), Glass and Ash (S02-O06, an ash crust that will not wait, was a drip), Two Bells (S04-O05) and Posts in the Light (S09-O06) without their drips. Crystal rooms that go ring to ring are labelled release launches (ring to ring is taught in Deep Water, after); Green Hollow's rope pairs already taught letting go of one and biting the next. Glow Forest's last rest now shows the first crystals; Deep Water's ends at the foot of the glass tube.
- **Heights.** Levels 1 to 7 keep the heights they were built to: 185, 200, 210, 219, 230, 348 and 608 m (Deep Water's 608 m are its rooms, to about 1,824 m, and the tube to 2,000 m). Deep Water's first rooms were climbed to the old plan's segment heights; `drip.py` keeps those (`BUILT_AT`), so the taller plan does not move them. Levels 8 to 12 share 2,000 to 4,000 m: 380, 390, 400, 410, 420 m. Time targets: the caves 37 to 80 minutes each, the shaft levels 120, 125, 150, 175 and 185 minutes (12.6 hours together, 18.5 hours in all).
- **Strange Pull, Salt and Bone and Breaking Point are no longer levels.** Nothing is lost: Wild Wind takes the iron and the aurora (polarity flip, curved jumps, magnetic rings, aiming round outcrops) after its winds; Blue Ice opens with salt and rime (brittle crusts, rings that hold a breath, the double-release) before the frost and the glacier; White Storm opens with the breaking ice (moving plates, snow slides, the upward avalanche, ring relays) before the blizzard. Soft landing moves down to Pitch Black, where you drop onto silt you can only hear. All 56 set pieces are kept. One shortcut per level and at most two marked big drops still hold (Wild Wind lost the magnetite shortcut, Blue Ice the glacier's). Ghost Mine's beats (B08) are left to the helper building it.
- **Plan checks follow.** `tools/check_plan.py`: at least 4,000 m; up to 140 obstacles a level; callbacks required up to level 11; a level after Deep Water may be four tenths shorter (its height holds the tube). Pitch Black gained landmarks so it never goes 10 minutes without something new.
- **Less and less help back up out of pits (levels 3 to 6), none in level 7.** Ruben: "from level 2 - 6 have less and less help with jumps", "from level 7 to 12 dont have any help backup", "when you fall you fall into gutters that push you back a while", "sending players back". `tools/world/drains.py` runs after every level is laid out. In each level the hardest rooms lose their way back first (exam, twist, set piece, test, teach; then the higher difficulty): Glow Forest 70 % of its pits, Singing Crystals 85 %, Deep Water all. Ashfall keeps every way back. Where the steps go:
  - **A drain.** The steps sink into the pit floor; the floor tips (slick stone of the level) to a hole at the foot of the near wall; a shaft drops to a chute that slides down to the left inside solid rock (at least 0.45 m of rock all round, real rock built where it runs under the tunnel's own) to the nearest earlier riser tall enough for a mouth, at floor height, on the route or in an earlier pit's far wall. A miss slides you out at least 6 m lower, often 20 to 60 m; a mouth into another drained pit sends you on down. The chute is drawn smooth: a worn lining over its cut roof, a polished floor that catches the lamp, a worn lip at the hole and the mouth, a little of the level's own dressing (`prop_view.gd`, `drain`). Every drain is proven by the recorder: walk in, slide, stand at rest on the route below.
  - **A dead end** only where no chute fits under that stretch of the level (flat stretches, tall halls): the steps sink and the proof becomes a `must_fail` (no way out but holding R, back to the level's pylon). Ruben named this himself ("either you should get stuck and need to respawn at next checkpoint").
  - Not yet changed: Gold Pillars' two walk-backs and Green Hollow's five bespoke ways back (warm-air flues, the breathing stair, one stair of steps), and Deep Water's ways back that are not stepped pits (water pools, chutes, clay). They are listed in `docs/PROGRESS.md`.
- **The known variety finding** (Deep Water, now B07-S05 easier than S04) is unchanged by the swap; see the changelog for its state.

## D-071 Ghost Mine's machines: winches, counterweights, timber, rotten bolts, belts, stampers, pistons, gears and carts (18 Dec 2026)

Brought over from the first, horizontal Ghost Mine (branch `wip/level8`, its D-067, renumbered here because D-067 was taken by the opening). Its rooms are not kept: the level is rebuilt in the shaft (D-072). The simulation is kept whole, with its tests (`game/tests/unit/test_mine.gd`, 20 tests).

- **One kind of moving thing for the whole mine: the machine.** `SimWorld.add_machine_entry` keeps 30 numbers per machine. Four kinds, all driven by the global step count or by a recorded event, never by randomness or arrival time:
  - **lever** (winch cages, counterweights, chains on a winch): rests until the pick strikes its lever (struck along the pick's swept line within 0.3 m, before rock; the strike is event kind 8, because clay keeps 7), then runs once: `go` steps up by `rise` (smoothstep), `hold`, `back` down. A second strike during a run does nothing. `invert` is the counterweight: in the world files it is built at the bottom of its run and rests `rise` higher; it comes down when the cage goes up.
  - **clock** (stampers, pistons, timed plates): the same run every `period` steps from `phase`. `throw` makes a piston (the same height every time, `piston_high` 1.55 times higher with an early press). `shove` makes a stamper: it shoves aside and knocks up, never crushes.
  - **orbit** (gear teeth, rings on wheels): the top middle or the ring goes round a circle once a `period`, with the shared `turn_cos/turn_sin` polynomials.
  - **cart**: waits until stood on, rolls its legs (or the `alt` leg if its switch was struck), can throw its rider off the end, rolls back. A jump out keeps the cart's speed.
  Riding moves the miner with the box through `_sweep_x`, never into rock. A ring on a moving machine is held with the solid swing of D-068 (`_hang_move`).
- **Old timber** crumbles 1.0 s after it takes weight and is back after 10 s, never over the miner. **Rotten bolts** pull out 3 s after they take weight and come back later. **Belts** work relative to their own speed. `iron`, `rail`, `oily` and `spoil` are plain materials.
- **Old levels unchanged:** a world with no machine, rotten bolt or lever never runs this code (`_mine` is false) and its snapshot is unchanged; levels 1 to 7 keep their fingerprints.
- **The recorder** waits on machines, never on time: `mach_x>=`, `mach_x<=`, `mach_y>=`, `mach_y<=`, `at_rest`, `ring_y>=`, `ring_y<=`.
- **The look**: `game/src/art/mine_props.gd` draws planks, plates, rails, belts, scaffold bracing, lanterns and every machine where the simulation has it.

## D-072 The water tube and the shaft: levels 8 to 12 climb one vertical pit (18 Dec 2026, Ruben's direction)

- **Ruben:** "after deep water ... a glass human tube like a waterslide ... the player activate it somehow and the tube sends them upwards and some cinematic camera climbs ... to the "bottom" of the real pit and from now on all levels ... are just climbing levels with no going left or right literally only up", and "make sure the tube is kinda appearing like a pylon so if you restart you get a cutscene of appearing from the dark and popping out of the tube again".
- **The tube is real, not a loading screen.** A pump hall (Kestrel pump P-2) holds the mouth: a glass pipe with brass bands and bolts, water rushing up inside, three pump chambers on the way, pipes around it. The bore through the rock is 150 m long and exists in the world (`tools/world/shaft.py`, `Shaft.build_tube`); the ride crosses it at full scale and the camera follows the miner up through the streaming walls. Its head stands on the floor of the Sigh.
- **The ride is a scripted state of the simulation** (`PlayerSim.tube`, `SimWorld.tubes`): stepping into the mouth (walking or jumping) starts it; 54 steps in, 1,080 steps up the bore on a smoothstep, 90 steps thrown out of the head in a fixed arc onto the landing spot. Keys are ignored while riding. The result is identical every time, so replays stay exact (`test_tube.gd`, 5 tests). A world with no tube never enters this code and its snapshot is unchanged.
- **The tube is level 8's pylon.** Its lamp is the pylon stone (lit like any pylon). A recall to it, or a game started there, plays a short cutscene: black, the water roaring up, the screen opening, the miner thrown out of the head onto the floor. The simulation already stands him at the landing spot; the cutscene only draws the arc (render-only, like every camera effect).
- **The shaft style (levels 8 to 12):** one vertical pit 20 m wide inside, rock walls on both sides dressed in the level's look with recessed faces. The route zig-zags up: ledges on both walls, planks, beams, cages and weights across the middle. A miss drops the miner down the shaft onto the route he climbed (every room proves where its fall lands with a `must_work`); nothing carries him back up, and there are no dead ends. The world fill leaves `open_shaft` regions open, so the pit can be any height. Daylight falls from far above (the sliver seen in the opening). The camera has a shaft zone: wider zoom and a lean upward that shows what is above.

## D-073 Drains that work, a harder Glow Forest, mixed rooms in Ashfall and Gold Pillars (18 Dec 2026, Ruben's direction)

- **Proving the drains showed three faults, now fixed in `tools/world/drains.py`.** A long pit's floor tipped only 0.9 m toward its hole (a slope of 0.05 in a 14 m pit), too flat to slide on, so a miss lay still; the floor now tips at 0.2, 0.16 or 0.13 (the steepest that fits under the rock), always steeper than the 0.114 a slick slope needs. A mouth was cut into a moss wall a room kicks off; no mouth is cut into a riser faced with moss, stalks, clay, crystal, caps, timber or metal any more. A steep chute (0.98) caught the miner's corners on its stepped roof; a chute is now 1.9 m plus 0.6 m times its slope inside. Chutes no longer run just under the floor of a pit that is still to tip (they would stop it tipping); in a level where every pit drains (Deep Water) the pits are drained from the level's start, so each floor tips before the chutes behind it pass under.
- **A drain stays in its level.** One Gold Pillars chute ran 270 m back into Ashfall, under the pylon. A mouth is now never before its level's start mark: a miss costs the level, never the one below.
- **Gold Pillars' pit proofs** step round the pillars standing on the pit floor (where the first pillar leaves no room, the proof drops onto the top step and jumps back).
- **Glow Forest, "way too forgiving" (Ruben).** The gill shelf under the Great Cap's crown is gone: a miss off the crown drops to the foot of the tower, 17 m, and the climb starts again from its bed (the set piece's fall budget is raised to 17 m, under the level's 18). Down the Far Side bounces you down five caps a metre wide (four of 1.6 m before), and the bed of caps under them that threw a miss straight back up to the exit is soft mulch you cannot leave (hold R). Carry It is five metre-wide caps in a row with the run held (three of 1.4 m before). The swaying-ring rooms search the catch and the let-go together, because since D-068 the ring drives the swing and the catch decides the release.
- **Mixed rooms (Ruben: "too much time on the simple stuff", "more mechanic mix ups").** Where Ashfall and Gold Pillars ran the same simple room again with new numbers, one in each run now mixes in an older mechanic: two of Slide and Stick's lips are crusts of ash; Vent Hopping has a crust before the air and a glass slope down into it; two of Ember Breath's vents have a crust between them; the Giant's Causeway's rest stone is a crust under a faster crest; a First Ring room lands you on a lip of drifted ash. The plan's beats say so. Green Hollow, Glow Forest and Singing Crystals already pass the variety rules (no more than three rooms in a row led by one mechanic).
- **Deep Water's coda** (B07-S05-O06) has five notes, closer together, so its window is no wider than the segment below it.

## D-074 Stability and speed after Ruben's 0.7.6 report (19 Dec 2026)

Ruben: "tons of performance issues when swinging on the rings", "constant crashes on lower systems", "even watching cinematics on my high end pc crashes the game fully".

- **Swing lag, found and fixed.** Two causes:
  - Each step of the simulation traced every light beam within 58 m again. In Singing Crystals that took about 4 ms of a step's 4.3 ms. The trace is now kept until a prism turns, a ledge or plug that can stop light comes or goes, or the miner moves 24 m. It gives exactly the same pieces as before.
  - The release hint ran 70 steps of a copy of the simulation every drawn frame. It now runs at most once every two steps, and less often when a frame finds it slow. Its copy looks only at the columns and rings within 40 m.
  - Result: a step costs about 0.25 ms anywhere in the climb, and the hint 0.3 to 7 ms (the most is in deep water).
- **Windows draws through ANGLE (Direct3D 11) instead of the graphics card's OpenGL driver.** OpenGL drivers on Windows, Intel's above all, are the usual cause of hard crashes in Godot's Compatibility renderer. Direct3D drivers are the ones every Windows game leans on. Godot's own fallback only switches when OpenGL is missing, not when it is unstable.
- **Not found yet:** the exact cause of the crashes. The whole opening runs to the end under real rendering here (Linux, software GPU) with steady memory (about 350 MB) and no error. The next step is a crash report: after a crash, the game sends its log to the server on the next start (with the online work, D-075).

## D-075 Online, first part: crash reports, accounts, live players, last positions (19 Dec 2026, Ruben: "online and live playing as fast as possible")

- **Server.** The Supabase project **willow-view-lake** (EU, Paris). It is not empty: another app of Ruben's ("wvl": its own `wvl` schema and `public.wvl_*` functions, its own logins, no Supabase Auth users, no Realtime) already lives there. Mine Climb touches none of it: every table and function is named `mc_`, the sign-up trigger only acts on game accounts, the Realtime policies only on `mc-level-*` channels. Both apps share the free plan's quotas. All SQL is in `supabase/migrations/` and was applied through the connector.
- **Crash reports first** (D-074 could not find the crash). A marker file says "running" while the game runs and "clean" after a normal quit. A start that finds "running" sends the tail of the previous Godot log (last 200 lines, at most 60 kB), the version that crashed, the OS, the video adapter and driver, the CPU and memory, and where the player was (title, opening, or the climb's height, noted every 30 s) to `mc_crash_reports`. Anyone may insert, no account needed; nobody can read it through the API (read with the connector); at most 120 reports a minute from everyone. Without network the report waits on disk for the next start.
- **Accounts without email.** Supabase Auth with a username and a password. The game makes an address from the name that nobody sees and that can never receive mail (`name@players.mineclimb.invalid`, a reserved domain), so no mail server is needed and the player is never asked for an email. Needs "Confirm email" off in the dashboard (YOUR-TODO). Consequence: a forgotten password cannot be reset by mail; it can be reset by hand through the connector. Names: 3 to 16 letters, digits or `_`, unique without regard to case, refused if reserved or rude (English and French lists, digits read as letters, in `game/data/online/names.json` and the same in the database; `tools/check_online.py` fails the build if they drift). The database checks again in a trigger, so a modified game cannot skip it. Sessions: the refresh token is kept in `user://account.json` (never the password), swapped for a new session at each start and before the old one runs out. Account deletion removes the auth user and, by cascade, the profile and last position.
- **Admin.** `mc_profiles.is_admin` is set by the sign-up trigger for the username Ruben and can be written by no client (no insert or update grant on profiles). `Admin.allowed()` asks it in released builds; development runs and tests keep the tools. So in the next release flight and the level strip are Ruben's only, once he has signed in as Ruben. Anyone could register "Ruben" first: Ruben should create the account as soon as the build is out (YOUR-TODO). Admin powers only change what one's own copy of the game does; they write nothing.
- **Playing without an account still works for now.** The account is offered in the title's top corner. Making it required is one line, left for when the flag maker exists, so nobody is locked out while the server is new.
- **Live players.** Each signed-in player in the climb joins a private Realtime broadcast channel for the level they are in (`mc-level-1` ... `mc-level-12`), speaking the Phoenix protocol 1.0.0 with `WebSocketPeer` (no plugin). Only signed-in players may join, send or listen (policies on `realtime.messages`). Each sends position, speed, facing, pose, aim and ring. Others are drawn as pale miners with their name over them, eased toward where they are, never solid, at most the 30 nearest. Nothing online goes into the simulation (tested: the simulation is bit for bit the same with 40 others around). Heartbeat every 25 s, a new token passed on after each refresh, reconnects by itself with a growing wait (1 s to 30 s). Names come from `mc_profiles` by player id, not from the message.
- **Send rate.** 6 messages a second while someone else is within 60 m; when more are near, the rate drops so that the whole crowd stays near 80 messages a second (every player receives every other player's messages, so N players cost about N x N x rate); one message every 2 s when nobody is near; nothing new is sent while standing still except that 2-second beat.
- **What the free plan allows**, and what that means at this rate: 200 players connected at once; 100 messages a second for the whole project (a message is counted when sent and again for each player who receives it); 2 million messages a month. A player climbing alone: about 1,800 messages an hour, so about 1,100 player-hours a month. Two players climbing side by side: about 86,000 an hour together, so about 23 hours of that a month. A crowd near each other: about 290,000 an hour, about 7 hours a month. When the month's messages run out Supabase may restrict the project, and it shares them with the other app. The Pro plan (25 dollars a month) gives 500 connections, 500 messages a second and 5 million messages, then 2.50 dollars a million. If Mine Climb draws players, either pay or lower `FAST_HZ` in `game/src/online/live_players.gd` (3 a second halves the cost).
- **Last positions.** Every 60 s a player's last position is upserted into `mc_positions` (one row each; players write only their own; the time is the server's; not more often than every 10 s; not while flying). Every 60 s the game reads the rows within 120 m of its height in its level and shows players who are not live as a small cairn of three stones with their name. Database and bandwidth cost of this are tiny next to the free plan's 500 MB and 5 GB.
- **Known limits, honestly.** A modified game could broadcast a false position under another player's id (the name shown is that player's); Realtime broadcast cannot check who sent a message without a server in between. It cannot write their saved position or anything else. Players in two levels do not see each other across the boundary.
- **Tested here:** every client part against a pretend server and a pretend socket (25 tests); every table rule as the anon and authenticated roles in SQL (sign-up trigger, name refusals, admin, no self-promotion, deletion, insert-only crash reports, own-row positions, the rate guard, the Realtime policies). **Not tested here** (this workspace cannot reach `*.supabase.co`): a real sign-up, a real Realtime connection and a real crash report from a built game. The first run on Ruben's PC is that test; the connector shows whether rows arrived.

## D-078 The permanent flag, server side first (19 Dec 2026)

- `mc_flags`: one row per player, `design` as compact JSON (at most 4 kB), `design_hash` unique. The hash is computed by the database from the design's canonical JSON text (sha256), never sent by the game, so a design cannot be claimed twice by reordering it or by lying about its hash.
- **Permanent:** players may insert their own flag once and read everyone's; there is no update or delete grant or policy, and a trigger refuses every update and every delete, even from the project's own tools, except the delete that comes with deleting the account (which frees the hash, as the bible asks).
- Tested in SQL as the authenticated role: own insert works; a second flag, an update, a delete, a hand-written hash and the same design with its keys in another order are all refused; the owner's update is refused by the trigger; deleting the account removes the flag.
- **Not yet:** the "too similar" refusal (same shape, pattern and emblem with every colour close) needs the banner maker's design format; it will be a check in the same trigger. The banner maker itself and the game's side are not built.

## D-076 Chutes you cannot stop in, drawn as one tube (19 Dec 2026, Ruben's 0.7.6 report)

Ruben: "fix or remove all the tunnels as they are super buggy", "they dont force slide you or even slide you enough so its super sloppy", "the texture of the tunnels on the outlines etc are fully broken", "tunnels like this you just get fully stuck and nothing you can do".

- **A forced slide, in the simulation.** Two new materials, `chute` (the gutter inside the rock, 8 m/s) and `chute_bed` (a drained pit's tipped floor, 5 m/s), carry a `chute` speed (`SimWorld.M_CHUTE`). On one the miner is always in SLIDE: he slides downhill at the chute's speed, reached at `Feel.chute_accel` (30 m/s²) from any landing, whatever the keys. No standing, no walking back up, no jump, and no late (coyote) jump off its end. A fall onto a chute is turned into the slide at once. Out of the mouth he is on his feet and walks again; walking back into a mouth, the gutter pushes him out. Steep or gentle, every chute runs at the same steady speed, so a miss always takes the same time. Tests: `game/tests/unit/test_chute.gd`.
- **Flumes carry you.** A drain's water (Deep Water) is marked `flume` (`WATER_STRIDE` 7): in it the keys do nothing, no stroke, no leap, no swimming back, no wind-up. A miss mashing jump had hung in the shaft, breaching into the roof.
- **No trap corners.** A pit with anything standing on its floor (a pillar, a column that rises, a crust within a body's height) no longer drains: the slide would stop against it. No mouth opens at the bottom of a pool (the pool's current pinned a miss against the wall above the mouth). The floor under a tipped pit bed meets the bed exactly. Those pits are dead ends (hold R): Gold Pillars B03-S07-O06 (pillars stand in it; it was Gold Pillars' only chute), Deep Water B07-S24-O03 and S31-O02 (mouths under pools).
- **The look.** The rock no longer draws a wedge of rock under a chute's floor (that was the "slab cutting across the room"). The drain draws one tube over the square-stepped cut: a dark bore with faint rings, a lining that covers every step (floor, roof, the shaft's walls), a mouth whose top edge is worn round, and the hole darkening into the rock. Each level lines it its own way: black glass with ember seams (Ashfall), timber planks (Green Hollow), worn stone with spores (Glow Forest), glassy crystal (Singing Crystals), wet limestone or running water (Deep Water). The rock around a tube is shaded as solid rock, so no lit rim runs along the cut, and a long tube is drawn with the chunk of its middle so it never vanishes at one end. The old ellipse ring and the stray rim line across the pit floor are gone.
- **Proof.** `tools/dev/prove_drains.gd` drops a miss into every drained pit from three places under eight key patterns (none, right, left, jump, right+jump, down, right+up, a player fighting it): every one must slide out of the mouth without ever stopping, and with no keys come to rest on the route at least 6 m lower. The route recorder proves each drain's room as before.

## D-077 The shaft after Ruben's 0.7.6 report: inside the tube, steady walls, machines that clear everything (19 Dec 2026)

Ruben: "going into the tube doesnt look like you are in the tube", "the sides of the map going upwards are glitchy and flashing", "elevators and rings etc its all colliding".

- **The tube is drawn in two layers** round the miner: pipes, back glass and deep water behind him; the water veil, streaks, bubbles, front glass, highlights and brass bands in front. The head's window is lifted in front of him while he rides.
- **The flicker:** the rock is shaded from a quarter-size mask of the screen. The mask moved with the camera, so every sub-texel move and every eased zoom shifted the rock's edges by a mask texel and re-rolled the grain hashed from it, all along the tall shaft walls. The mask is now held on the world (whole texels, zoom in 1/64 steps) and read through the leftover scale and shift; the grain is anchored to the whole world (not the floating origin) and wrapped every 3,000 px so it stays clean far from the start.
- **check_placement checks every machine's travel** (lifts and their bars and chains, counterweights, pistons, stampers, carts, gear teeth, rings on lifts and wheels) against rock, ledges, walls, rings, the swing of rings and each other. Machines on one lever or clock are checked step by step; any two others path against path. A machine may leave a dock it rests in. It fails the build from level 8 on; older levels are reported only.
- **A landing over a cage shaft has a slot for the winch chain** (S10), too narrow to fall through: a real cage shaft's landing.

## D-079 Ghost Mine's top and the ease into Pitch Black (19 Dec 2026)

- **Built:** S27 to S33 and the ease. S27 Ring on a Wheel (two rooms), S28 Top of the Turn (the sump wheel, the prism and the wheel), S29 The Steam Slalom, S30 The Bells, S31 Worn Teeth, S32 The Drum (two rooms), S33 The Machines Stop (rest, a gallery in the right wall at 380 m above the floor of the Sigh). Difficulty climbs 70 to 80. Every room proves by partial records; the full route record (and with it `tools/windows.json` for level 8 and the route fingerprint) waits for the next full re-record, so test_hearth and test_world fail until then, as before.
- **New pieces.** A swaying ring may be drawn as a great bronze bell (`kind: "mine_bell"`, HookView): the ring is the clapper, the bell hangs at the pivot and tilts with it. A crystal ring can ride a gear (`kind: "shatter"` plus `gear`): it holds one swing there and back, then breaks. An iron stage off the sump shelf (S28) catches a miss from the Steam Slalom's shelf, which would otherwise have fallen 53 m.
- **Scope, stated plainly.** Level 8's plan asked for 110 obstacles and 120 minutes. It is built with 51 rooms; each shaft room is a whole screen or two of climbing with its own machine, and most take several tries. The plan now asks for what is built (51, about 100 minutes, `tools/plan/biomes.py`), which makes the level count as complete, so its variety rules are enforced (they pass) and the plan's novelty check passes. The game's expected length is 18.2 hours. Real play time of level 8 is untested; if Ruben finds it short, more rooms can go between S10 and S25 without touching the top.
- **Checks made true, not loosened.** S06-O01 and S09-O01 list their mechanics in another order so no mechanic leads four rooms in a row; the ore plant's tests (S18, S20, S22) are rated 69 and The Deep Level (S15) 70 so the rating never drops back; the curriculum's exams and twists are where they are built: The Bells is an exam (piston and swaying rings), Worn Teeth's shelf is a real belt running back into the wall (the twist on belts), The Drum starts with a skip (the exam of skips).
- **The ease into Pitch Black.** Above S33 the shaft goes on with no lanterns: five plain red rings on chains running up into the dark, alternating walls, each with an easy step up after it, to Pitch Black's pylon at its entrance, 411 m above the floor (about 2,379 m; the plan says 2,382). No daylight is drawn above 380 m (`Shaft.close(dark_from)`). Pitch Black now has its own colours in `game/data/looks.json` (near black, rim-lit rock, a deep-water accent), so the one height blend drains Ghost Mine's magenta to black between 2,356 and 2,404 m instead of holding it to the top.


## D-080 The ending (19 Dec 2026)

`scenes/ending/ending.tscn`, about 2 min 54 s. It plays by itself and can be skipped only by holding jump for 5 seconds (D-064). The scenes:
1. The tunnel mouth in the storm, with the last red ring.
2. White-out, then the camp seen across the hole and the son running in.
3. The Rim at first light: the drawing, then the flag planted.
4. The pull-back over a lip ringed with flags.
5. Credits with height, time and falls.

The final brief's reunion is followed where LORE.md had the son stay away; the final brief wins. "Replay ending" in the admin strip plays it. Reaching the top of the climb calls `Playground.play_ending()`. Play time and falls are read from the save once they are counted (not yet). Other players' flags come in through `other_flags` when online flags are drawn.

## D-085 The climb's numbers: play time, falls, best height, time per level (19 Dec 2026)

`game/src/core/play_stats.gd`, owned by the play scene. Counted only from what the play scene already reads after each simulation step (`sim.y`, `is_grounded()`, `hook`, `water`, `tube`, `ev_landed`, `ev_splash`): PlayerSim is never touched, so replays play exactly the same (tested by stepping two simulations side by side while one is counted).
- **Play time:** seconds while the play scene runs and the player has the miner. The pause menu, cinematics and the title stop the play scene, so they never count; waking up and the recall beam lock the controls, so they do not count either.
- **A fall:** a landing (or a splash) more than **4 m** below the highest point since the miner last stood, hung on a ring or rope, swam or rode the tube. A hop down a step is not a fall; a recall or a flight is never one.
- **Best height:** the highest place he stood or hung, never the top of a jump. Free flight counts neither falls nor heights.
- **Time per level:** by height, levels from `biomes.json`, saved as `level_seconds` {"1": s, ...}.
- **Kept** in `user://progress.json` at the top level (`play_seconds`, `falls`, `best_m`, `level_seconds`) with every save, every 30 s of play, on pausing and just before the ending. The ending's `take_stats` already read `play_seconds` and `falls` (D-080); the play scene now also hands them to it directly. The online part can upload the same four fields later.
- **Shown** as one line under the pause heading, for example "2 h 14 min · 37 falls · best 1,204 m" / "2 h 14 min · 37 chutes · record 1 204 m" (French marks thousands with a space and says "0 chute").
- A fall of 12 m or more hushes the music for a while (MUSIC.md "hush", D-086).

## D-086 The score, route A: composed in code, synthesized (19 Dec 2026)

Ruben never picked a route in `MUSIC.md`; the rule is that no placeholder music ships, and route A was the recommendation, so the score is built that way. It can still be replaced file by file.
- **The renderer:** `tools/audio/make_music.py`, standard library only, fixed seeds. Each level's loop is written there as notes (chords, ostinatos, motif statements) and played by small synthesized instruments: soft piano and an old detuned upright, marimba, kalimba, glass bells, harp and harp harmonics, muted plucks, pizzicato, string and cello ensembles with vibrato, clarinet, a two-formant choir, glass harmonica, drones, sub-pulses, ash ticks, a far metallic resonance, pipe knocks, tape hiss. A Schroeder-Moorer reverb per piece. No samples, so nothing to license or credit. Rendering all nine takes about seven minutes; ffmpeg (libvorbis) encodes them to Ogg Vorbis, 32 kHz stereo, quality 4.
- **Seamless loops:** notes that ring past the end wrap round to the start, every held tone has a whole number of cycles in the loop, and the reverb and every filter run round the loop so the tail already sounds at the start. The script then decodes each file and checks it: length 2 to 4 minutes, decoded length equal to the rendered one, peak under -1 dBFS (in practice -3.6 to -12 dBFS) and no clipped sample, overall level -18 to -32 dBFS, the step across the seam no larger than the music's own 99.9th-percentile step, and the level change across the seam no larger than the music's own changes elsewhere.
- **The son's motif** (sol, mi, la, sol: degrees 5-3-6-5 of the level's major centre) is in every loop, in that level's instrument: far piano (A F# B A), plucks, marimba, clarinet, kalimba, glass harmonica, harp harmonics, upright piano, and once a lone voice in Pitch Black. It never resolves; the ending's answered A F# B D stays the ending's.
- **Nine loops** (levels 1 to 9), each in its MUSIC.md identity, mapped onto the twelve levels of D-070: Rock Bottom (D drone, 172.8 s), Ashfall (D dorian, 192 s), Gold Pillars (A minor, 96 bpm, 180 s), Green Hollow (F, 174.5 s), Glow Forest (F lydian, 182.9 s), Singing Crystals (E lydian, 180 s), Deep Water (A minor, 200 s), Ghost Mine (E minor, 192 s), Pitch Black (a held B, 192 s). 14.6 MB in all.
- **In the game:** the `Music` autoload. Loops cross-fade by height through the looks' own blend zones (`biomes.json` `blend_zone_above`) with equal power (cos and sin of the same smoothstep), so the sum never dips. A level with no loop yet (Wild Wind, Blue Ice, White Storm) keeps the one below. Music stops for cinematics and comes back after. After a fall of 12 m or more it drops to 15 % and returns over 12 s.
- **Buses:** sound effects now play on an "Sfx" bus (the Sound slider) and the score on a "Music" bus (the new Music slider in the pause menu, stored in `settings.json`, 50 % by default); the master bus stays at 0 dB. The title keeps its old column: a second slider would push Quit off the screen.
- **Night mix:** the Music bus has a low-pass and a reverb that `Music.night` (0 to 1) turns into the night mix (quieter, darker, longer reverb), so no second set of files. Nothing drives it until day and night exist.
- **Not done yet:** MUSIC.md asks for three pieces per level plus tension, stinger and swell stems; this is one loop per level. Levels 10 to 12, the opening, the fall, the Rim finale and the credits have no music yet.

## D-090 The banner maker and the "too similar" rule (19 Dec 2026)

- **What a flag is.** Compact JSON, the same for every client: `{"v": 1, "pattern", "field", "second", "mark", "emblem", "motto"}`. `field` and `second` colour the cloth, `mark` the emblem; each is an index into a palette of **24 colours, two shades of each of 12 colour families** (red, orange, yellow, green, teal, blue, purple, pink, brown, white, grey, black; family = index / 2). **20 patterns** in 9 families (plain; band, halves, stripes, wave; upright, split, three bands; slash, backslash, two diagonals; cross, saltire; chevron, wedge; quarters, checks; border, disc). **24 emblems** drawn as plain shapes (star, sun, moon, peaks, the son's sun over the peak, pickaxe, ring, crystal, flame, drop, snowflake, lantern, bell, gear, leaf, mushroom, fish, bird, anchor, key, crown, arrow, heart, rune) or none. An optional **motto** of up to 24 letters, digits, spaces and `' . , ! ? -` (French letters included), checked against the username lists for rude words. The lists live in `game/data/online/flags.json` and in the server's functions; `tools/check_online.py` fails the build if they drift. `FlagArt` draws a flag from that data on any canvas (banner maker, world, ending).
- **Narrower than the bible's wish list, on purpose.** The bible asked for 12+ cloth shapes, a free colour picker, 100+ emblems with position, size and rotation, a second emblem, borders, pole toppers and cloth waves. The task for this step asked for a curated maker (patterns, two or three colours from a palette, a set of drawn symbols, a motto), and a palette is what makes "too similar" definable and moderation easy. 20 × 24 colours³ × 25 emblems gives far more looks than players; the rule below still leaves about 9 × 25 × 12³ ≈ 390,000 distinct looks. More shapes and emblems can be added later without breaking any flag already made (the format has a version).
- **The rules a flag must pass** (game and server, the same): every key present and no other; known pattern and emblem; colours are whole numbers 0 to 23; the two cloth colours are of **different families**; an emblem's colour is of a family different from the cloth's (and from the pattern's, unless the field is plain); the motto as above.
- **Too similar, defined.** Two flags are too similar when they have **the same pattern family, the same emblem, and every colour that shows in the same colour family**. A colour that does not show is left out (the second colour of a plain field, the emblem colour of a flag with no emblem). The motto never counts. So a mirrored pattern, the other shade of each colour or another motto is still the same flag; changing the emblem, the pattern family or one colour family makes it a new one. The server writes this as one text, `similar_key` (for example `point:pick:5:2:9`), and keeps it **unique**, so the rule holds even when two players press Confirm in the same second. The exact design keeps its unique sha256 hash as before (D-078).
- **Permanent:** as D-078 (no update or delete grant, the trigger refuses both, the account's deletion frees the flag and its look). `mc_flag_check(design)` lets the maker ask before the hold: free, "similar", "have" or a problem.
- **The maker** opens once after signing in (when the account screen closes) and in any case before the first Start for a signed-in player whose flag the server says does not exist. It does not open with no account or when the server cannot be reached: nobody is locked out by a network fault (the account is still optional, D-075). The design is checked by the game at once and by the server 0.6 s after it rests. Plant: a last screen says the flag is permanent and can never be changed, and plants it only after holding the button (mouse, Enter or A) for 2 seconds. Back leaves without a flag (the climb does not start for a signed-in player without one).
- **Tested:** the rules and the similarity key in GDScript (`test_flags.gd`, 14 tests) and the maker against a stand-in server (`test_flag_maker.gd`, 8 tests). The same rules are SQL tests in `supabase/tests/mc_flag_rules_test.sql`, run on the real database through the connector on 19 Dec 2026: **49 passed, no failures** (rules, similarity key, check, refusals of rude, similar, second, someone else's and client-keyed flags, no update or delete even for the owner role, account deletion frees the look). The test rolls itself back; no test account or flag was left.

## D-091 Flags in the world (19 Dec 2026)

- **Live players** carry their flag on a short pole on their back, trailing behind them, a little clearer than the pale miner; the name moved up over it.
- **Players not climbing now** show their flag on a small pole with three stones at its foot, on the **nearest dry ledge** under the last position written (no higher than half a metre over it, no lower than 12 m under it; when the floor under it is a pool's bed, the nearest dry floor up to 8 m sideways; where they stood when there is none), faded. Clusters: every pole within 3 m of a newer one joins it; a pole shows up to three flags (the newest in front) and counts the rest ("Mira +4").
- **Cheap:** each pole is one canvas item drawn once and again only when what it shows changes; moving with the camera is a transform. Designs are fetched **once** per player, in one request for all the ones missing, and kept in `user://flags.json` (up to 5,000; flags never change, so the cache never goes stale); a player with no flag yet is asked about again after 5 minutes. A design the game would refuse is never drawn.
- **The ending:** the player plants his own permanent flag; round the Rim stand the flags of the highest climbers (the 44 last positions highest in the last level, fetched once on entering it), then drawn flags fill the rest so the lip is always ringed. Not yet "everyone who finished": there is no record of finishing yet.
- Tested against a stand-in for the server (`test_live_players.gd`): poles, clustering and counts, no redraw while still, the ledge finder, the carried flag, the Rim's fetch. Pictures: `tools/ci/screenshot.sh out.png 300 -- --start=game --pg-ghosts`.

## D-092 Admin Mode (19 Dec 2026)

- **Toggle:** F9 or the right stick's click, or the "Admin Mode" button in the pause menu's admin strip; off at every start. Only for whoever `Admin.allowed()` says (in released builds, once `Admin.SERVER_GATE` is on, the server's admin only).
- **While on, nothing counts.** Every save write goes through `SaveGate` (`game/src/core/save_gate.gd`): the saved climb (`Progress.store_save` and `clear_save`), the last position sent to the server, the flag. All refused. Settings (language, volume, keys, fly speed) are not progress and are kept. The others see the miner frozen where he was (his live broadcast repeats that spot, in that level's channel). A red banner at the top: "ADMIN MODE: nothing is being saved", with its keys.
- **Right Ctrl (or RB) held flies** (gravity off, the arrows or the stick move him, at the pause menu's fly speed); let go and he falls from there. Right Shift flight stays as it was for whoever has the admin tools.
- **Off puts back exactly what was there**: the miner's whole simulation (every variable of `PlayerSim`, copied deep: position, speed, hook, bucket, every machine's and crumbling rock's timers), the climb's numbers, the pylons lit and the one to return to, the "stuck?" hint's memory, and the camera, with the recall's beam (out where the admin is, in where the miner was). The world holds still during the beam, and the SaveGate opens only once everything is back. Leaving the climb in Admin Mode (to the title, quitting, a crash) keeps nothing: the next start is from the last real save.
- **The server's half** (`mc_admin_mode`, migration `..._mc_admin_mode.sql`): `mc_admin_mode(true)` checks `mc_profiles.is_admin` and marks the account as in Admin Mode for 3 minutes; the game renews it every minute and lifts it when Admin Mode goes off; while the mark stands a trigger refuses the account's position writes and flag. A crashed game's mark runs out by itself. Nobody reads or writes the table through the API. The client asks only when the server's profile says admin, so it works as soon as Ruben's account is marked admin, whatever `SERVER_GATE` says.
- **Honest limit (bible §7):** a modified game can ignore its own SaveGate; the server's mark only stops writes while it stands, and only for the admin's own account.
- **Tested:** the client with a pretend server and in the real play scene (`test_admin_mode.gd`, 9 tests: the gate, the renewal, no request from a non-admin, the exact restore, flight only in Admin Mode, off at every start, the pause menu's button, keyboard and controller bindings). SQL tests in `supabase/tests/mc_admin_mode_test.sql`, run on the real database on 19 Dec 2026: **16 passed, no failures** (a player cannot turn it on or touch the table, the admin's position and flag are refused while marked, even for the project's own role, a lapsed mark no longer blocks, off clears the mark, not signed in is refused). The test needed one fix: it tried to backdate a position past the 10-second write limit, which the limit itself refuses; it now relies on the Admin Mode guard running first and clears the row between steps.

## D-093 Online is required; forgot password through the admin; slide on RB (19 Dec 2026, Ruben)

- **No climb without an account and the server.** Released builds open the account screen before the title menu until the player is signed in and the server has answered this run (`Online.ready_to_play()`). Start opens it again otherwise. Development runs keep playing offline unless started with `--require-online`.
- **Admin tools are Ruben's alone.** `Admin.SERVER_GATE` is on. Ruben's account was marked admin by hand on the server, the only way an account becomes admin.
- **Forgot password, no email.**
  1. The player types their name and asks for a code (`mc_request_reset`). The server makes a six-digit one-time code, and an open request keeps its code.
  2. The code shows only to an admin: "Password codes" on the account screen (`mc_reset_codes`).
  3. Ruben hands the code on. The player types it with a new password (`mc_reset_password`), which sets the password, ends every session of that account, spends the code, and signs straight in.
  - A code lasts 24 hours, and five wrong tries spend it. The table has RLS and no grants; only the three functions touch it.
- **Controller slide on RB** as well as the stick (Ruben). Scout stays on LB. Admin flight moved from RB to the D-pad's up.
- The account screen is opaque, and the name rule sits under the name. The "no email needed" line is gone (Ruben: "bloat text").

## D-094: chunks are never built in one go; girders hold the shaft (19 Dec 2026)

Ruben: crashes and stutters when falling, landing or jumping. The crash report
(0.7.9, flying at 1,967 m) ends with no error: a freeze long enough to be
killed. Measured: one chunk costs 75 to 900 ms to build, and a chunk within
10 m of the camera was built at once. Now: an urgent chunk gets at most 12 ms a
frame, a fall streams ahead of the camera (lead 1.2 s, only above 10 m/s, so a
jump never churns chunks), props are built one per step, and chunks around the
camera are never freed or cancelled. Shaft shelves were held by plates bolted
to the back wall, which read as floating: from 1,960 m up a shelf first tries
an iron girder to the nearer wall (reach 14 m, must clear hooks, vents, water
and machines; check_supports verifies it reaches rock).

## D-095: shaft sets dress the back wall of the Sigh (19 Dec 2026)

Ruben: the higher the shaft, the barer and sloppier it looks. Every 5 to 8 m
from 1,962 m to the pylon at the top, a shaft set (the frame old shafts hang
wall to wall) is drawn on the back wall: timber, every third one iron, with
straps and end bolts, some with a slack cable, a marker plate or a chain stub.
Far back, dark and partly see-through so it never reads as a ledge; no broken
or slanted variant (that read as a ramp). Placement is generated in
build_world from the real wall faces, varied by a fixed noise.
