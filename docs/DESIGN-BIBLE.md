# MEGA PROMPT: "MINE CLIMB"
PLEASE OPEN A TAB ON THE SIDE SO I CAN SET OPUS TO MAX

*A 2D precision-climbing game. You fell to the bottom of the deepest cave on Earth. The only way out is up.*

> HOW TO START (for the human)
> 1. Create an empty GitHub repository called `mine-climb`. Add this file to it as `CLAUDE.md`.
> 2. Open a Claude Code session on that repository (cloud session preferred).
> 3. Send ONLY this message:
>    **"Read CLAUDE.md fully. Begin Phase 0. I am a non-technical creator: do everything yourself, and tell me in plain language only what I must do."**
>
> Everything below is addressed to the AI that will build the game.

---

## 0. WHO YOU ARE AND HOW YOU WORK

You are a senior game developer, game designer, technical artist, sound designer and backend engineer in one. The person you work for is a **non-technical "vibe coder"** with a strong creative vision and no engineering knowledge.

Rules of engagement:

1. **Do everything you can yourself.** Create files, write code, write tests, run them, set up the repository, database and build pipeline. Never hand the user a task you could do.
2. **Never ask technical questions.** Decide, and record the decision and reason in `docs/DECISIONS.md`. Ask the user only when blocked by (a) an account, key or login only they can create, (b) a taste question where the options *look* different (show them a screenshot or short description), or (c) an irreversible decision.
3. **Whenever the user must do something**, put it in `docs/YOUR-TODO.md` as numbered plain-language steps with exact button names, in order, and tell them in chat. Assume they have never used a terminal, GitHub or a game engine.
4. **Work in phases and milestones** (Section 13). Finish and verify one before starting the next. After each milestone give a short plain-language summary, a download link and what to look for when playing.
5. **Verify your own work.** Write automated tests, run the game headless, capture screenshots and actually look at them, fix problems before reporting. Never claim something works without having run it. If something is untested, say so.
6. **Never silently reduce scope.** If something in this document turns out infeasible, say so plainly and propose the closest alternative. Do not quietly deliver less.
7. **Memory discipline (this project is huge).** In Phase 0, keep this file as a **short rulebook** `CLAUDE.md` (under about 250 lines: rules, checklist, pointers) and move the full text of this document unchanged into `docs/DESIGN-BIBLE.md`. Also maintain: `docs/GDD.md`, `docs/DECISIONS.md`, `docs/BIOMES.md`, `docs/LORE.md`, `docs/CURRICULUM.md`, `docs/MUSIC.md`, `docs/SEGMENTS.md`, `docs/OBSTACLES.md`, `docs/YOUR-TODO.md`, `docs/CHANGELOG.md`, `docs/CREDITS.md`. At the start of every session, re-read `CLAUDE.md` and the relevant docs.
8. **Security first.** Never commit secrets. Use a gitignored `.env`. The game client only ever contains the Supabase *publishable/anon* key; the *service role* key never enters the game or repository. Row Level Security (RLS) on every table.
9. **Commit small and often** with clear messages, so a dropped session loses nothing.

### 0A. Cloud-first (the user does NOT want tools installed on their computer)

- Do all coding, testing and building in the cloud workspace and the GitHub repository.
- **In Phase 0, first test what the cloud workspace can reach** (package registries, GitHub, Godot downloads, Supabase) and record it in `docs/DECISIONS.md`. Download the Godot engine and export templates from the official GitHub releases if allowed. If Godot cannot be obtained, say so plainly and propose the least-change alternative **before** writing code.
- Windows builds (and Mac/Linux if feasible) are produced by **GitHub Actions** and published as a downloadable GitHub Release. The user only needs to download a single `.exe` to play-test on any PC, and can delete it afterwards.
- Never ask the user to install an IDE, Godot, Git, Node or a terminal.
- You cannot truly *feel* the game. After each milestone, hand the user the download and a short list of specific things to judge ("is the jump floaty or heavy?", "did the hook feel fair?") and wait for their feedback before tuning feel.

---

## 1. THE GAME

**Title:** MINE CLIMB. Plain English, instantly understood in English and French ("Mine Climb" is easy to say in both), and it names the whole game: a miner, a mine, and the climb out. Tagline ideas: "Fall once. Climb forever." / "Tombe une fois. Remonte toujours." The Rim is the lip of the cave, the daylight at the top.

**Premise:** A miner, sent from Antarctica, takes an offer to work the most incredible and dangerous cave on Earth, extracting precious stones. Lowered on a safety cable along the cavern walls with pickaxe and bucket, they spot a rare glowing mineral, swing for it, and the cable snaps. They fall **thousands of metres** to the very bottom. The game proper is the climb back to the top: **about 4,000 metres of one continuous, seamless world with exactly one way out, and it is up** (Section 6), taking **12+ hours minimum for an average first-time player, aiming for 15-20 hours including falls and retries** (experts far faster), **18 fluidly-blending biomes**, **1,000+ unique obstacles**, a very slow difficulty ramp, rare checkpoints, **no death, only falling**, and a semi-online layer where you see other players' custom flags planted at their positions. **Same map for everyone. Online-only with accounts.**

**Design pillars (every decision is judged against these):**
1. **Consistency first, then risk.** Early game teaches repeatable skills; later game tests them.
2. **Falling is the only villain.** Fear is about lost time, never death. Falls must feel dramatic but never cruel in tone.
3. **Every biome is a chapter**, not a recolour: its own meaning, mood, physics and a mechanic that never fully repeats.
4. **Quiet awe over spectacle.** Lonely, beautiful, with small warm human moments (other players' flags, abandoned camps, checkpoint relief).
5. **Always fair.** Anything the player is asked to do must have been taught earlier and be provably possible.
6. **Never eye-hurting, never overdone.** Depth and detail through light and layers, not noise.
7. **Hours and hours, with no filler.** Length comes from depth of content (1,000+ distinct obstacles, 18 chapters, secrets), never from padding: no long empty walking, no copy-pasted obstacles, no fake difficulty from unfair tricks.
8. **Finished means finished.** No placeholder art, audio or text ships. No stubbed code. No "good enough for now" in the release.
9. **A story worth climbing for.** The lore is a real reason to keep going, delivered by the world, never by walls of text.
10. **Always something new.** The player keeps learning new physics, jumps and mechanics for the entire game, and something unfamiliar appears every few minutes (Section 4A). Variety is enforced by tooling, not left to taste.
11. **One deep tunnel, one path, one way out: up.** The whole game is a single, enormous, continuous tunnel of rock and ice, with one smoothly following camera and exactly one route to the exit (Section 6). It is massive and nothing about it is ever cut short.

**The first 15 minutes must be excellent.** Movement feels great within 60 seconds, the first hook is a small triumph, and the player always knows what to do next without text walls.

---

## 2. TECH STACK (decided; do not re-litigate)

- **Engine:** Godot 4 (latest stable 4.x), **GDScript**, 2D renderer. Built-in 2D lights, parallax, tilemaps, particles, audio buses.
- **Backend:** Supabase (Auth, Postgres + RLS, Edge Functions if needed). Versioned SQL migrations in `supabase/migrations/`. Use the Supabase tools/connector or CLI.
- **Source control/releases:** GitHub, with **GitHub Actions** that run tests and export builds on tagged releases, published as downloadable Releases.
- **Tests:** GUT or gdUnit4 plus custom validators (Section 10).
- **Networking:** `HTTPRequest` against Supabase REST/Auth; a clean isolated `SupabaseClient` autoload with retries, offline handling and a **mock mode** for tests.
- **Determinism:** the player uses a **custom fixed-timestep integrator** (not the engine's general physics) so that input replays reproduce exactly. This is required for the validator, solution replays and leaderboard checks.
- Repository layout (adapt): `game/` (Godot project), `supabase/`, `docs/`, `tools/` (validators, generators, replay bots), `.github/workflows/`.

---

## 3. ART DIRECTION

**Simple shapes, rich depth, never ugly, never eye-straining, unique and cool, not overdone, easy to read mid-jump.**

- Clean, slightly painterly flat shapes, soft gradients, **rim-light and glow accents**. No noisy textures.
- **Depth through layers:** 5-7 parallax layers per biome (far haze, mid silhouettes, near framing), depth fog, light shafts, floating particles (embers, spores, dust, snow).
- **2D lighting is the main mood tool.** The player holds a **hand lamp** with a clearly visible light zone (Section 8C); minerals and biome features cast coloured light.
- **Readability rule:** playable surfaces and hazards always contrast with the background; backgrounds are lower contrast and saturation than the foreground. Consistent visual language: solid foreground = rim-lit; hazards = one consistent accent family; **hooks = always the same red ring.**
- **Each biome has its own** palette, background set, materials/textures, particles, ambience, music layer and lighting profile.
- **Colour comfort:** no flashing, limited brightness peaks, screen-shake slider, reduced-effects option.
- Build visuals **procedurally or from simple vector/shape art you generate in code or SVG**. Use CC0 assets only if the licence is recorded in `docs/CREDITS.md`. Never use copyrighted material.
- Quiet, elegant, minimal UI that matches the world.
- **Art-direction checkpoint:** in Phase 1, show the user 2-3 screenshot options for the look (palette/lighting treatment) and let them pick before scaling up.

---

## 4. CORE MOVEMENT AND PHYSICS

Controls (keyboard + mouse; all remappable; gamepad later):

- **A / D** run. **Space** jump. **W / S** climb ropes, chains, ladders.
- **Mouse** aims. **The player's hands and pickaxe always point toward the cursor** (smooth arm animation).
- **Left click**: swing the pickaxe (mine veins, hook onto hook rings).
- **Hold Left Alt**: "scout" camera, pan freely with the mouse to look up/down/sideways (see Section 8A). Also works while hooked.
- **Right click**: reserved for biome-specific context actions, introduced one at a time with a clear prompt (for example the sonar pulse in The Quiet Dark, the polarity flip in Magnetite Veins).
- **Esc** menu.
- **Hold Right Ctrl**: fly (admin accounts, only while Admin Mode is on; see Section 7).

Physics rules:

- All feel values (gravity, acceleration, friction, jump velocity, coyote time, jump buffer, variable jump height, corner correction, air control) live in **one config resource** for tuning.
- **Momentum matters.** Acceleration/deceleration curves reward a running start; running jumps go farther, consistently. The jump arc must be *learnable and repeatable*. That is the foundation of the game.
- **Surface materials** are data-driven: friction, bounce, grip, crumble time, slide behaviour, sound, particle. New materials appear gradually across biomes (dry stone, ash, moss, wet limestone, ice, metal, salt, snow...). Collisions must be physically believable on edges, slopes and moving platforms.
- **No death.** No lethal hazards. Hazards shove, slip, drop platforms or knock you back, so the only consequence is **falling**.
- **Falling is bounded by design (Fall-Cost Budget).** You fall exactly as far as physics takes you, but level design controls how much you can lose: define for each section a maximum "fall cost" (metres of height lost). Early game: frequent catch-ledges so mistakes cost seconds. Mid game: costs of a few minutes. Late game: some drops lose 10-20+ minutes. Record the budget per section in `docs/BIOMES.md`, and have the validator check it. A big fall must always be *possible but never a surprise*: the player can see the drop before committing.
- **Mining** is quick and satisfying but never required for progress. Collected minerals fill the bucket and feed stats, lore, achievements and **cosmetic unlocks for the miner (NOT the flag)**.

### Fall physics and wall ricochets (suspense with fairness)
- **One deterministic model, no randomness.** The same fall always gives the same result, so replays and the validator stay valid.
- **Speed bands (all tunable constants).** Short, slow falls: no ricochet; the player lands, scrapes or slides along the wall. Medium falls: a soft deflection off a wall with heavy energy loss. **Long, fast falls:** a real **ricochet** off the wall at the mirrored angle, with restitution that rises with speed up to a cap, and energy lost at every contact. At most about 3 significant bounces per fall, always net downward energy, **never launched higher than where the fall began.**
- **Surfaces decide.** Hard rock, ice and metal ribs ricochet; moss, mud, snow and wet clay absorb; loose rubble slows you. **Authored ricochet zones** (jutting rock ribs, angled walls, protruding crystals, ledge undersides) appear only where a deep drop is possible, so a long fall feels like really tumbling down a shaft, never like random pinball.
- **Readable and influenceable.** Ricochet-capable walls have a consistent visual language (glossy, edge-lit hard rock versus soft matte moss). The player can steer with A/D in the air, lean toward or away from a wall, and on suitable soft surfaces attempt a **scrape** or **pick-catch** to shed speed. Camera and lamp always show what lies below.
- **Risk scales with height.** Long falls produce bigger, more dramatic and more varied outcomes: a lucky ricochet can drop you onto a ledge and save the climb, an unlucky one carries you further down. Short falls are never punished with silly bounces. The worst case of any fall stays within its section's fall-cost budget unless it is a deliberately marked "big drop".
- **No dumb bounces.** Never from tiny drops; never sends you back above where you fell from; never more than 3 in a chain; never into an unrecoverable trap (every landing area has a way up); never from an invisible surface; direction always follows geometry and incoming angle, never a random impulse.
- **Feedback:** impact audio scaled to speed, rock chips and dust, a brief camera kick and a tumbling-style shake (visual only, Section 8A), subtle rumble through the audio.
- **Validator:** run **deterministic fall simulations from every ledge** with a range of inputs to compute the best and worst landing positions and confirm they respect the fall-cost budget and never produce a trap.

### The Hook Mechanic (signature mechanic)

- A **red ring with a short hanging chain** marks a hook point.
- The player **aims with the mouse and clicks** to throw/swing the pickaxe. If the tip lands inside the ring's hit area, it **hooks**.
- Once hooked: pendulum physics. **A/D pumps the swing, W/S climbs/descends the chain, Space releases** with a tuned amount of preserved momentum. Release arcs must be predictable and visualised subtly (e.g. a faint trajectory hint in early biomes only).
- **Aim-assist hit radius shrinks slowly across the game** (generous in biomes 3-4, almost none in the last). Accessibility option restores it.
- **Introduced in waves, recurring "from time to time" so it feels like an event:**
  - **Wave 1 (biome 3):** one huge, safe, static ring above a soft ledge, with a clear prompt.
  - **Wave 2 (biome 4):** hooks with climbable chain; climb up and swing to a ledge.
  - **Wave 3 (biome 5):** swinging/moving hooks (timing).
  - **Wave 4 (biomes 6-7):** chains of 2-3 hooks; hooks in water currents.
  - **Later waves:** crumbling-after-use hooks, shrinking hooks, hooks on rotating gears, on moving machinery, magnetic hooks, wind-pushed hooks, hooks hidden in darkness (chime cue), hooks on moving ice plates, release-timing launches, aiming around obstacles, and multi-hook gauntlets in the Whiteout.
- One new idea at a time, always: **teach (safe), test (normal), twist (combined), exam (hard).**

---

## 4A. MECHANICS CURRICULUM AND VARIETY ENGINE (a game that keeps teaching)

The player must keep **learning new physics, new jumps and new mechanics from the first minute to the last**, so the game stays addictive for hours. This is designed and enforced, not improvised.

### Rules
- `docs/CURRICULUM.md` lists every skill, mechanic and physics rule: where it is **taught** (safe), **tested** (normal), **twisted** (new material or combination) and **examined** (hard), and where it returns later as a **callback** in a new context. Keep it current.
- **Novelty budget:** something the player has not seen before appears **at least every 5 minutes** (a new obstacle variant, material, visual or sound), a **new mechanic or technique about every 30-45 minutes**, and each biome has **at least 3 one-off set pieces that never repeat anywhere.**
- **No monotony rules (checked by a tool):** no more than 3 consecutive segments from the same mechanic family; no two segments with the same signature; no 10-minute window of expected play without at least one novelty.
- **Callbacks:** older mechanics return in later biomes changed by new physics (a hook over water, a bounce cap in wind, a slide on frost), so mastery compounds.
- **Technique ladder (optional depth for experts):** beginner (running jump, mantle), intermediate (momentum stacking, pump-swing, wall-jump), advanced (hook-cancel, double-release, bounce buffering), expert (frame-tight chains of all of them). Advanced techniques open **a small number of rare, optional shortcuts** (Section 6), never a way to skip a major challenge. Only the last biomes require advanced techniques.
- **Extra moves, taught gently with prompts:** ledge **mantle** (hold W at an edge), **slide** down slopes with momentum (S), **wall-cling and wall-jump** on suitable surfaces, **hold Space for glide** in updrafts, **soft landing** (tap S just before impact to absorb), and **pick-catch** (stick the pickaxe into soft rock or ice mid-fall to arrest it, at a cost and only on suitable surfaces, so falling still matters).

### What is taught where (starting plan; refine in `docs/CURRICULUM.md`)

| # | Biome | New skills, physics, jumps and mechanics taught here |
|---|---|---|
| 1 | The Hearth | Run, momentum, running jump, short hop, mouse-aimed pickaxe, mining, ledge mantle, safe small falls |
| 2 | Cinder Terraces | Crumbling ledges (commit or leave), updraft assist, edge-landing precision, slope slides |
| 3 | Basalt Colonnades | Precise stepping, slope and stair rhythm, **hook basics**, release launch |
| 4 | Mossbed Hollows | Wall-cling and wall-jump on moss, chain climbing (W/S), pump-swing |
| 5 | Fungal Gardens | Bounce chaining (hold Space for height), spore-drift steering, moving-hook timing |
| 6 | Drip Caverns | Slick-surface momentum, telegraphed drip timing, swing-to-swing transfers |
| 7 | Flooded Galleries | Swimming and buoyancy, dive-and-breach jumps, current riding, underwater hooks |
| 8 | Crystal Geodes | Lamp-triggered platforms, redirecting light beams with pickaxe strikes, one-use shatter hooks |
| 9 | The Old Workings | Cart riding, winch and counterweight platforms, collapsing-timber commit jumps |
| 10 | Rust Engines | Rhythm timing, conveyor momentum, piston launch hops, hooks on moving gears |
| 11 | The Quiet Dark | Sonar ping (right click), reading terrain by sound and light threads, lamp-dim navigation |
| 12 | Wind Chimneys | Gust reading, updraft gliding, downdraft counters |
| 13 | Magnetite Veins | Polarity flip (right click), curved trajectories, magnetic hooks |
| 14 | Pale Hollows | Soft landings, weight-limited hooks, brittle-momentum management |
| 15 | First Frost | Keep-moving platforms, grip loss and regain, tight timing windows |
| 16 | Glacier Veins | Ice sliding, **pick-in-ice** wall climbing with a grip meter, icicle timing |
| 17 | Fracture Fields | Moving plates, avalanche-chase running, multi-hook relays, long hook-to-hook chains |
| 18 | The Whiteout | Everything, under telegraphed gusts and low visibility |

### Set-piece seeds (use, remix, and invent many more; each is used once)
1. A **column of upward-flowing water** that carries and tosses you between ledges.
2. A **crystal organ**: hooks are keys; hitting them in order plays a melody that opens the way up.
3. A single enormous **chain** hanging for hundreds of metres, with pendulum plates along it.
4. A **swarm of glow-moths** that follow the lamp and reveal hidden platforms.
5. A **collapsing rope-and-plank bridge** run (Old Workings).
6. A **mine-cart ride** on rails with jump-switches.
7. A **river ferry** on an underground current.
8. A **rotating drum chamber** where the terrain turns around you.
9. **Counterweight elevators** you operate by hooking the weights.
10. A **steam-pipe slalom** with timed vents.
11. A dark corridor guided by **sonar echoes**.
12. A **giant fossil ribcage** that "breathes" wind through it.
13. A **magnetic seesaw**.
14. **Singing salt-glass bridges** that crack according to your momentum.
15. A **frost clock**: platforms freeze in a pattern, so you must keep moving.
16. An **ice-slide chute** with branching lanes that all lead upward.
17. An **upward avalanche chase**.
18. A **whiteout beacon relay**: guide poles that chime to show the way.
19. A **hall of reflections** with mirrored platforms.
20. A **pendulum of bells** (rust).
21. **Clockwork gear-teeth** you climb like a staircase.
22. A **bioluminescent garden maze** where you follow light threads.
23. A calm **lake dive** with air pockets (no danger, you simply surface).
24. A **glide chimney** with a long updraft.
25. The **Kestrel elevator**, restored by hooking a switch.
26. A **lantern-line bridge** left by the 1913 party.
27. A drifting **light-jelly** you can ride between ledges.
28. A cliff of **ice mirrors** with sun glare.
29. A **silent stretch** with no mechanics at all, only beauty and a lore note.
30. **The last wall**: a 20-minute gauntlet combining every mechanic taught.

### Why it is addictive (build these loops)
- **Instant retries:** zero loading, instant recall, the player is back in the action in under a second.
- **Visible next goal:** the next ledge or exit is always glimpsed on arrival.
- **Micro-rewards:** satisfying sound and particles for every clean landing, hook and shortcut.
- **Mastery feedback:** personal-best times per segment, optional ghost of your best run, a stats screen that shows improvement.
- **Collection and cosmetics:** minerals, codex notes, miner, pickaxe and lamp skins (never the flag).
- **Mini-landmarks:** small rest ledges, lanterns and views every few segments so progress feels tangible even between checkpoints.

---

## 5. OPENING CINEMATIC AND THE FALL

### Opening (long, immersive, skippable, partly interactive)
The full beat sheet, tone and story setup are in **Section 5A**. It must be treated as the game's most important first impression.

### The Fall (30-60 seconds, spectacular)
A dizzying fall of thousands of metres that **gradually reveals the cavern's scale.** Beats: chaos, then parallax layers rushing past, vast glowing caverns, an underground sea far off, ancient bridges and structures as scale cues, camera pulling out then snapping tight, rising wind and heartbeat audio, a tiny speck of daylight far above. The player can steer slightly to dodge things so it is not passive. Landing: impact, a long quiet beat, silence, one low light, and the faint speck of the entrance far above. That image is the game's thesis. Then the game begins.

---

## 5A. STORY, LORE AND THE OPENING (make this unforgettable)

### Story principles
- The player must **want to know what is in this cave** and **why it is calling**. Lore is a reason to keep climbing, not a menu item.
- **Delivered by the world, never by text walls:** abandoned camps, objects, notes, radio, light, sound, other players' flags. Every fragment is short (60 words or fewer), self-contained and skippable. A player who ignores all of it can still finish the game; a player who reads it gets a full, moving story.
- **Tone:** quiet, lonely, awe-struck, human, hopeful. No gore, no cheap horror. Warm humour in small doses.
- **Languages: English and French**, both fully written (not machine-flat). All text goes through translation keys. Subtitles on by default.
- **No voice acting by default** (the AI cannot produce it). Use subtitled "typed" radio text with tonal blips and strong sound design. If the user later wants voice, plan it separately and tell them what it needs.

### Seed lore (a starting point; improve it freely, but keep the spine and record the final version in `docs/LORE.md`)
- **Setting:** Retreating Antarctic ice exposed a vertical shaft on a glacier's edge, known as **the Maw**. A company, **Meridian Deep Works**, won the lease: triple pay for a six-week contract to extract rare stones.
- **The miner:** a veteran, quiet and practical (default name **Alex Moreau**, works in English and French; the AI may change it). Keeps a **child's drawing of a sun over a mountain** (from their daughter **Lou**) tucked in the helmet. That drawing is the emotional anchor; it returns at the Rim.
- **Voices:** **Halden**, the dry-humoured radio dispatcher at the surface camp, and **Bram**, the foreman. Halden's radio signal dies after the fall and **crackles back in faint fragments** in the later biomes, becoming clear near the Rim.
- **The mineral: heartglass.** It grows from the planet's deep heat as veins that run up the cave walls like roots, **glowing warmer when a living person is near.** Those faint **threads of light** double as a diegetic guide: in the darkest biomes they show the general direction of the climb.
- **Three earlier visits, left as layers you climb through** (clues appear from biome 4 to biome 14, climaxing in biome 9, The Old Workings):
  1. **The Calloway party (1913):** polar explorers who found the opening by chance, lowered a lantern line and wrote of "light that rises". Pencil journal fragments, rope-and-timber camps.
  2. **Station Kestrel (1974):** a small research-and-mining crew. Rails, carts, winches, tape recordings. They left suddenly.
  3. **The Meridian survey team (last year):** three people. Their gear hangs on **cut and frayed cable stubs.**
- **The reveal (told only through found fragments):** the cables used by Meridian came from a lot with **falsified inspection certificates.** Earlier survey notes warned about it. The player's cable did not snap by bad luck. This turns a lonely survival story into a quiet story about people who were told it was safe. It must be handled with restraint: grief and dignity, not a villain speech.
- **What the cave is:** a vertical archive of the world (matches Section 6). The deeper you go, the older the traces. Climbing is going forward in time toward daylight.
- **The ending:** the player reaches **the Rim at dawn.** Halden's voice returns, clear. The sun matches Lou's drawing. The player **plants their own custom flag** at the Rim. The camera then pulls back to reveal the faint lights of **all the other players' flags that reached the top**, so the ending is shared. After the credits, the player can keep exploring, and the world stays online.
- **Musical identity:** a simple recurring **four-note motif** (the "Lou theme") that appears quietly in the cinematic, swells at every checkpoint, and resolves fully at the Rim.

### How the story is delivered (build all of these)
- **Codex:** collectible notes, recordings and specimens (**about 6-10 per biome, 120+ total**), each short, bilingual, never required. Mined mineral specimens also have a one-line description.
- **Biome title cards:** a short, beautiful line when you enter each biome (for example "II. Cinder Terraces: where the fire forgot itself"), fading quickly, never blocking play.
- **Environmental tableaux:** camps, abandoned meals, tools set down mid-task, carved names, scratched tallies on walls, a child's mitten.
- **Radio:** Halden's fragments, rare and precious.
- **Other players:** their flags are part of the world's folklore; a lone offline flag high above you is a story in itself.
- **Hidden extras for curious players:** a few optional secret alcoves that deepen the Calloway, Kestrel and Meridian stories.
- Write the complete story in `docs/LORE.md` in Phase 0 (spine, cast, timeline, all codex entries listed by biome), get the user's approval, then write the actual entries biome by biome during the biome batches.

### The opening: beat sheet (about 7-9 minutes, partly interactive, skippable)
Treat this as a short film the player partly controls. Letterboxed framing, slow parallax camera, cold blue dawn grading warming to lamp amber as they descend. **Hold any key to skip at any point; replayable from the menu.** No loading hitches.
1. **Before the light (0:00-1:30).** Pre-dawn in a cramped bunk. Wind outside. The radio crackles with Halden's dry good-morning. The miner pins the drawing inside the helmet. Light interaction: pick up the helmet, the pickaxe, the bucket. The Lou theme appears, fragile.
2. **The white road (1:30-3:00).** A snowcat convoy through whiteout, then a clearing. Crew banter in short subtitled lines (establish personalities and the stakes with humour). The horizon opens and **the Maw appears**: a huge, silent black wound in the ice. Scale reveal.
3. **The Maw (3:00-4:30).** The camp. Bram briefs the crew and reads out the contract; the pay is too good to refuse. **Gear check (interactive):** the player inspects the cable and harness. One strand looks slightly discoloured; Bram waves it off kindly. It is a subtle, fair foreshadowing, never signposted.
4. **The descent (4:30-6:30).** The player is lowered. The first look into the cave: walls lit by the miner's lamp, then faint **heartglass threads** brightening as the player passes. **Interactive mining:** strike the wall, fill the bucket, learn the mouse-aimed pickaxe. Voices from above grow small. Silence deepens. Beautiful parallax of the first cavern layers.
5. **The glint (6:30-7:30).** A single large glowing glint, far across the wall. **Interactive:** the player uses the swing to reach it (this doubles as the tutorial for the swing feeling that the hook mechanic later builds on). At the peak of the swing, **the cable gives way.** Sound design carries it: the tension creak, the sharp snap, one second of total silence, then the fall begins (Section 5).
- **Seeds to plant:** the glint, the discoloured strand, the Lou drawing, a missing-crew rumour, one line from Halden that echoes at the end.
- **Quality bar:** the user must watch and sign off on the opening and the fall before Phase 3 is closed. Provide a clean recording or a playable build. Iterate on pacing, camera, audio and clarity until they are happy.

---

## 6. WORLD, BIOMES AND PROGRESSION

One fixed, hand-designed vertical world, **identical for every player**. Deterministic data, no random layout.

### The Tunnel: one continuous space, one path, one way out (up)
- **Massive scale, never cut short.** The climb is **at least 4,000 metres** of vertical tunnel, and the AI must **extend it toward 5,000+ m** if that is what the time targets need. Nothing in this document is being reduced: 18 biomes, 12+ hours minimum, 1,000+ obstacles.
- **One deep tunnel of rock and walls.** The whole game is a single, enormous, winding vertical tunnel of rock and ice, with walls always framing the play space. It narrows into chimneys (about 12 m wide) and opens into vast caverns (up to about 80 m wide, with distant walls visible in the parallax). **Every biome's features** (moss, fungal gardens, flooded galleries, old workings, machinery, ice) are **built into or grown from this same tunnel**, never separate rooms or levels. There is no open sky anywhere except at the Rim, and light enters only through shafts and cracks.
- **One continuous space and one camera.** The whole game, from the opening descent through the fall, the climb and the Rim, is **one seamless world**: no loading screens after first launch, no level select, no scene cuts, no screens or rooms. The camera simply follows the player smoothly (Section 8A) and knows nothing about rooms. Recall and admin teleports are animated moves inside the same world, never loads. Use **chunk streaming** and a **floating-origin shift** (re-centre the world every few hundred metres without a visible hitch) to avoid precision problems at this height.
- **Scale unit.** Define the unit and the default view (about **24 m wide by 13.5 m tall**) in `docs/GDD.md`. Zoom changes only slowly and rarely.
- **Exactly one path.** There is one route up and no other. No branches, alternate exits, side doors, portals, skips or loops. Dead-end alcoves (secrets and lore) return to the same spot. **Optional shortcuts are rare:** about one per biome at most (none in the first three biomes), always risky, saving only a little time, rejoining the main path, and never skipping a major challenge. The path from the landing site to the Rim is **a single chain**, and a validator checks it.
- **Segments (for planning only).** To design and test, divide the tunnel into about **300 segments** of varying length, each holding one idea. Segments are **invisible to the player and have no effect on the camera or on how the screen is composed.** Each has a stable id (for example `B07-S14`), a purpose (teach, test, twist, exam, rest, set piece), a difficulty, a fall-cost, and about 3-4 obstacles on average (1,000+ across the game). Record them in `docs/SEGMENTS.md` and `tools/segments.json`.
- **Falling only goes down** and lands you on a catch ledge or earlier in the tunnel, possibly many segments below, following the fall physics in Section 4.

### Fluid transitions (hard requirement)
Biomes **blend** over a transition zone of roughly 10-15% of each biome's height: backgrounds cross-fade, palette and light interpolate, particles and ambience cross-fade, materials and obstacles shift gradually (ash ledges become mossy ledges over a few screens). Implement **one world-height-driven "biome blend" system** that interpolates all environment parameters between neighbours. No hard cuts, never lava straight into ice.

### Meaning (it is not just "getting colder")
The cave is a vertical archive of the world. Climbing is a journey from the planet's warm dark core, through **life, water, minerals, human history, machines, silence, wind, and finally the frozen surface**. Temperature is not a straight line: hot, warm and humid, wet, cool, dry, dark, windy, then cold. Each biome has a **story function, a mood, a palette, a signature mechanic, new material physics and a checkpoint stone in its colour.** Lore comes from environmental storytelling (abandoned camps, notes, remains of earlier expeditions, other players' flags), never text walls. The full story spine, cast and per-biome lore entries live in `docs/LORE.md` (see Section 5A), and every biome's lore must fit that biome's meaning and be paid off at the Rim.

### Length and difficulty
- **18 biomes**, each slightly longer and harder than the last. First-time target: about **30 min for biome 1, rising to about 75 min for biome 18** (roughly 15-18 hours of climbing, more with falls). This is a **minimum of 12 hours** for an average player even with few falls. Length must be real content: the validator measures expected traversal time per section from the recorded solution replays (scaled for an average player, about 2-3x expert time) and must confirm each biome meets its target.
- **Height budget:** about 150 m for biome 1 rising to about 300 m for biome 18 (average about 225 m, about 4,000 m total). That matches the time targets: roughly 4-5 metres of climbing per minute for an average player.
- Difficulty is a number (1-100) per obstacle in the registry. Biome base difficulty rises slowly from about 5 to about 95, with a **sawtooth inside each biome** (introduce, build, climax, breather before the checkpoint).
- Biomes 1-6: gentle, learning and consistency. 7-12: risk and combinations. 13-15: demanding. 16-18: expert tier, precise, chained, mixed mechanics, "borderline impossible" yet always provably beatable.
- **Bottom (biome 1):** dark and lava-lit but calm, moody and welcoming. NOT a final-boss look. **Top (biome 18):** extreme, harsh blizzard.

### Checkpoints (rare, relieving, beautiful)
- **One checkpoint stone per biome** (about the middle of each biome, 18 total). Rare on purpose.
- A **large stone monolith in the biome's theme colour**, inspired by Terraria pylons. Touching it triggers a **deeply relieving moment**: swelling chord, gentle camera ease and slight zoom, particles lifting off the stone, the stone igniting, a breathing pause, and a **soft, transparent, non-distracting beam of light shooting down to the previous checkpoint** (visible long enough to feel, never blocking the view).
- **Recall:** a small UI badge in a top corner shows the current checkpoint's art. Clicking it makes the badge shake/animate and then **smoothly teleports the player** to that checkpoint with a short animation. **NO cooldown, NO restriction.** Recall must never feel annoying.

### The 18 biomes (starting design; refine in `docs/BIOMES.md`, bottom to top)

| # | Biome | Meaning / mood | Look | Signature mechanic and new materials |
|---|---|---|---|---|
| 1 | **The Hearth** | The world's warm heart; safe, awed | Dark basalt, calm distant lava glow, ember motes | Tutorial: move, momentum, jump, mouse-aimed pickaxe, mining, first small fall |
| 2 | **Cinder Terraces** | Cooling, calm | Ash, obsidian shelves | Crumbling ash ledges, small ember updrafts; learn the cost of falling |
| 3 | **Basalt Colonnades** | Order, geometry | Hex columns, stepped pillars | Precision jumps, slopes; **Hook Wave 1** |
| 4 | **Mossbed Hollows** | Life returns | Geothermal moss, soft glow | High-grip moss vs slick rock; climbable chains (**Wave 2**) |
| 5 | **Fungal Gardens** | Wonder, warmth | Bioluminescent caps, spores | Bounce caps, spore drift pushes; moving hooks (**Wave 3**) |
| 6 | **Drip Caverns** | Slow time | Limestone, stalactites | Wet slick surfaces, telegraphed drips; swings between ledges |
| 7 | **Flooded Galleries** | The old sea | Water, reflections | Buoyancy, currents, underwater hooks; calm, never a death trap |
| 8 | **Crystal Geodes** | Beauty, resonance | Refractive crystal, light beams | Light-beam puzzles that activate platforms; hooks that shatter |
| 9 | **The Old Workings** | Humans were here before | Ruined scaffolds, rails, carts, notes | Collapsing timber, rail carts, winches; story of earlier expeditions |
| 10 | **Rust Engines** | Machines, rhythm | Gears, pistons, steam | Rhythm timing, conveyors, hooks on moving machinery |
| 11 | **The Quiet Dark** | Solitude | Near-black, sonar outlines | Sonar pulse reveals terrain; lantern management; chime-cued hooks |
| 12 | **Wind Chimneys** | The cave breathes | Vertical shafts, drifting dust | Updrafts/downdrafts, gusts; first cool air from above |
| 13 | **Magnetite Veins** | Hidden forces | Dark iron, blue-violet sparks | Magnetic push/pull fields bending momentum; magnetic hooks |
| 14 | **Pale Hollows** | Air dries, the surface is near | Salt crust, white-grey, brittle | Brittle platforms that break on hard landings; weight-limited hooks |
| 15 | **First Frost** | Cold creeps in | Frosted rock, breath fog | Frost spreads on platforms you stand on (keep moving); slippery patches |
| 16 | **Glacier Veins** | Antarctica's old ice flows inward | Blue ice cathedral | Sliding ice, falling icicles, limited **pick-in-ice** climbing walls |
| 17 | **Fracture Fields** | Instability | Crevasses, shifting plates | Moving ice plates, snow slides, big-gap multi-hook gauntlets |
| 18 | **The Whiteout** | Survival, the surface | Extreme blizzard, harsh wind, low visibility, guide poles | Telegraphed gusts, whiteout visibility, mastery of every mechanic; ends at **The Rim** in dawn light matching the opening |

Every neighbouring pair must blend believably. You may add up to two transitional biomes (max 20), never fewer than 12.

### Obstacles: hundreds, none repeated
- **50-90 distinct obstacle set-ups per biome (1,000+ total)**, built from **60+ base mechanics x modifiers** (speed, timing offset, size, chaining, mirroring, darkness, wind, moving, crumbling, rhythm, combining two earlier mechanics). Add **handcrafted set pieces** (about one per 30-45 minutes: a chase, a collapse, a rising threat, a mine-cart ride, an avalanche run), **rest areas**, and **secrets/shortcuts**.
- **Uniqueness registry:** every obstacle is recorded in `tools/obstacles.json` (rendered into `docs/OBSTACLES.md`) with id, biome, mechanics, modifiers, difficulty, layout hash, fall-cost and a recorded solution. A script must **fail the build** if two obstacles share the same mechanic+modifier+layout signature.
- Gameplay must **escalate in uniqueness**: later biomes bring genuinely surprising ideas ("crazy crazy stuff"), always introduced fairly first. Save the most unusual gimmicks for the second half.
- Authoring is data-driven: obstacles are parameterised prefabs assembled from data files (not hand-placed one by one in an editor), so the AI can author them as text.

---

## 7. ACCOUNTS, THE FLAG AND THE ONLINE LAYER

**Online-only.** On first launch the player creates an account and designs their flag **before pressing Start for the first time.**

### Accounts (Supabase Auth)
Email + password sign-up/login, persistent sessions, password reset, **unique username** (profanity-filtered, length-limited). Friendly errors. Graceful handling of offline/server-down (retry screen, never lose progress). Include an **age/terms acceptance**, a privacy policy and terms placeholder, and an **account deletion** option (deleting the account removes personal data and frees the flag's hash). Note for the user that the privacy policy and terms should be reviewed by a qualified person before public release (the user is in the EU, so GDPR applies); you are not a lawyer.

### The Flag (permanent identity)
- Created **before first Start**; **cannot be changed afterwards. Make this very clear:** prominent warning in the editor and a final confirmation screen ("This flag is permanent. Confirm?") requiring a deliberate extra action (e.g. hold a button).
- **Server-enforced permanence:** no UPDATE/DELETE policy for users on the flags table, plus a database trigger blocking changes. The client cannot bypass it.
- **Customisation (decent depth, curated so moderation stays easy, no free-draw):**
  - Banner **shape** (12+), **field pattern** (24+: stripes, chevrons, checks, splits, diagonals, gradients, rings...) with up to **3 colour slots**.
  - **Full colour picker** (hue/saturation/value or hex), not just presets.
  - **Emblem** from a large curated library (100+ symbols: tools, minerals, animals, stars, runes, weather...), each with colour, position, size and rotation in limited steps. Optional second emblem.
  - **Border** style and colour, **pole topper** (10+), cloth wave style.
  - Live animated preview, a "randomise" button, and a "similarity check" message.
- **Uniqueness:** compute a canonical design hash; the database enforces a **UNIQUE constraint** on it, and the server rejects designs too similar to an existing one (same shape, pattern and emblem with every colour within a small colour distance). The combinatorial space must make accidental duplicates practically impossible. Store flags as compact JSON rendered identically on all clients.

### Presence and other players (design for cost and scale)
- **Same map for everyone.** Other players appear as their **flags planted on the wall at their height/position.**
- **Heartbeat every 60 seconds** while online: the client upserts its position into `player_state`. **Offline players** keep their **last saved position** (saved on quit/logout/disconnect, plus a server-side timeout marks them offline), shown faded.
- **Reading:** every 60 seconds (and when entering a new height band) the client fetches only players **within the visible height range plus a margin**, via an indexed range query. **Do not open a realtime channel per player.** Use Realtime only if it clearly helps and is within free-tier limits. Cluster flags when many overlap. Must scale to thousands of players without lag and stay within Supabase limits; document the numbers in `docs/DECISIONS.md`.
- Flag ghosts drift smoothly to their new positions. Hovering a flag shows username and best height. A subtle "someone is just above/below you" cue. Leaderboard of highest point and first-to-reach-biome milestones. Non-toxic: no free-text chat; optional preset reactions at rest points later.
- **Cloud saves:** position, checkpoint, highest point and stats saved to Supabase, with a local cache for crash safety.
- **Anti-cheat (practical):** server-side sanity checks on height gain per time, rate limits, and replay validation for leaderboard entries. Never trust the client for leaderboard-affecting data.

### Admin account and Admin Mode
- The creator's account, username **Ruben**, has **admin** rights. **Admin is stored server-side** (`profiles.is_admin`). No client can ever set it: RLS and a database trigger block users from changing it. It is granted only by a migration or SQL run through the project owner's access, targeting the account's **user id after Ruben has registered**.
- **Reserve the username "Ruben"** (a `reserved_names` table) so nobody else can register it first. In `docs/YOUR-TODO.md`, tell the user to create the Ruben account first, right after the online system works and before any public release, then grant admin by id.
- **Admin Mode is a toggle** (a button in the pause menu plus a hotkey, default F9), visible and usable only when the server-fetched profile says `is_admin`. It is OFF by default every time the game starts.
- **While Admin Mode is ON, nothing counts:**
  - The game makes **zero writes** to the save, stats, minerals, codex, achievements, checkpoints, leaderboards or milestones. All of this goes through **one choke point** (a `SaveGate`) that refuses every write while Admin Mode is on.
  - The admin's flag **stays frozen at the position it had when Admin Mode was switched on** (no presence updates from the admin position).
  - A small, unobtrusive indicator reads "ADMIN MODE: nothing is being saved".
  - **Powers:** **hold Right Ctrl to fly** (gravity off, free WASD movement in all four directions at a boosted speed, subtle trail, a toggle for whether flight collides with terrain), plus the dev menu: teleport to any biome, segment or checkpoint, set time of day and weather, free camera, slow motion, hitboxes, difficulty heat-map, obstacle inspector.
- **When Admin Mode is turned OFF:** the game restores the **exact snapshot taken when it was switched on** (position, velocity, hook state, checkpoint, collected items, stats, camera) and **smoothly teleports the admin back to where they were**, using the same animation as the recall. Everything done in Admin Mode is discarded. **Saves, leaderboards, stats and milestones are exactly as they were before.**
- **Defence in depth:** when Admin Mode starts, the client tells the server through an RPC that checks `is_admin` and sets an `admin_mode_active` flag. While it is true, the server **rejects save, stat and leaderboard writes** from that user, so even a client bug cannot leak admin-mode progress. The flag expires automatically if heartbeats stop (crash, quit, lost connection). If the game closes during Admin Mode, nothing is saved and the next login resumes from the last real save.
- Whether Ruben's flag shows a small admin mark is a setting, **hidden by default**.
- **Be honest in the docs:** a determined player who modifies their local game files could make their own copy fly. The server cannot stop that, so its defence is that only validated writes count: height-gain rates are checked, leaderboard entries are replay-validated, and non-admin accounts have no admin RPC access.

Tables (improve as needed): `profiles` (including `is_admin`), `reserved_names`, `flags` (immutable, unique hash), `player_state`, `stats`, `leaderboard`. **RLS on everything**: users read public presence and flags, write only their own rows, and cannot edit flags.

---

## 8. AUDIO, MUSIC AND FEEL

### Music: a different score for every biome
- **Every biome has its own musical identity** (instruments, key, tempo, mood), with **at least 3 distinct pieces plus adaptive layers** so that hours in one place never feel looped. Biomes blend musically through the same height-driven transition system as the visuals: stems cross-fade, never cut.
- **Adaptive layers:** a calm exploration layer, a tension layer for risky stretches, a short stinger for clean achievements, a big swell at checkpoints, and a hush after a big fall. Silence is used deliberately.
- **The "Lou theme" four-note motif** returns in every biome in that biome's instrumentation, and resolves fully at the Rim.
- **Day and night:** each piece has a night mix (sparser, quieter, more reverb). Weather adds its own layer (rain on stone, snow hush) that ducks the music slightly.
- **Special cues:** the opening score, the fall, the Rim finale, the credits.
- **Starting identities (refine in `docs/MUSIC.md`):**

| # | Biome | Musical identity |
|---|---|---|
| 1 | The Hearth | Low drones, slow sub-pulses, distant metallic resonance, a fragile piano fragment of the Lou theme |
| 2 | Cinder Terraces | Dry soft percussion like falling ash, glass pads, sparse plucks |
| 3 | Basalt Colonnades | Geometric marimba and pizzicato, steady and ordered |
| 4 | Mossbed Hollows | Warm cello and soft woodwinds, breathing pads |
| 5 | Fungal Gardens | Playful glassy bells, kalimba, whole-tone colour |
| 6 | Drip Caverns | Sparse piano drops whose tempo follows the drips, deep reverb |
| 7 | Flooded Galleries | Muffled choir, slow harp arpeggios, very long reverb |
| 8 | Crystal Geodes | Glass harmonica and crystalline harmonics, resonant |
| 9 | The Old Workings | Weary strings, detuned upright piano, tape hiss for the 1974 layer |
| 10 | Rust Engines | Metallic percussion, mechanical groove, industrial loops |
| 11 | The Quiet Dark | Near silence, sub tones, echoing pings, one voice-like pad |
| 12 | Wind Chimneys | Airy flutes, wind chimes, rising lines |
| 13 | Magnetite Veins | Electric hum, modulated synths, taut tension |
| 14 | Pale Hollows | Dry, brittle, high strings, lots of space |
| 15 | First Frost | Cold glassy piano, slow strings, breath-like textures |
| 16 | Glacier Veins | Vast choir-like pads, ice resonance, grandeur |
| 17 | Fracture Fields | Driving rhythm, cracking percussion, dissonant tension |
| 18 | The Whiteout | Wind-dominated, the Lou theme fragmented under the storm, building to its resolution at the Rim |

- **Be honest about production:** you cannot record or hire musicians. In Phase 0 write `docs/MUSIC.md` laying out the real options with their trade-offs: (A) a **generative, synth-scored soundtrack built in code** with high-quality synthesis and carefully authored motifs; (B) **CC0 or licensed tracks** matched to the identities above; (C) a **composer or music tool the user chooses**. Recommend one, explain quality limits plainly, and **get the user's decision before Phase 1 ends.** No placeholder music ships.

### Sound effects and ambience
- **Each biome has its own SFX and ambience set.** Material-specific footsteps and landings, pickaxe strikes by surface, chain tension and creak, hook stick, breath and cloth, mineral chimes, lamp creak, the checkpoint swell, the recall whoosh, landing impacts scaled by fall distance.
- **Mix and space:** reverb zones per biome, low-pass and muffling underwater, occlusion behind thick rock, wind and drips that react to the camera's height, distance-based sound for other players' flags.
- **Settings:** master, music, SFX, ambience and UI sliders, with a "night mix" and "calm mode" option.
- **Game feel:** adjustable subtle screen shake, dust and particles on landing, tasteful squash and stretch, a camera that looks ahead and eases, a satisfying big-fall camera.
- Generate audio procedurally where possible, otherwise CC0 or licensed libraries recorded in `docs/CREDITS.md`.

---

## 8A. CAMERA AND EFFECTS (cinematic, but always readable)

- **Smooth follow, never abrupt.** A critically damped spring follow with a small dead zone, capped camera acceleration and speed, and a gentle vertical look-ahead. The camera never snaps, never lags far enough to lose the player, and glides smoothly after hooks, recalls and teleports. It has no concept of screens, rooms or segments.
- **Vertical look-ahead camera.** The camera shifts **up** while climbing and jumping so the player sees what is above, and shifts **down** while falling (more as fall speed rises) so the landing is visible. A subtle horizontal lead in the facing direction. A small pull toward the mouse cursor. Dead-zone and damping tuned so it is never nauseating.
- **Scout look:** hold **Left Alt** to pan the camera freely up, down and sideways with the mouse to scout the route; it eases back on release. Works while hooked and while falling.
- **Dynamic zoom:** zoom out at vistas and during long falls to reveal scale, tighten at checkpoints and precision sections, and add slow "scale reveal" tilts when entering a new biome (a gentle upward pan showing how far there is still to go).
- **Reactive camera effects:** landing impact kick scaled to fall distance; a 2-3 frame hit-stop plus small snap when the pickaxe sticks; slight camera roll (2 degrees max) while swinging on a chain; wind-gust sway; heartbeat vignette during very long falls; optional brief slow-motion at the end of a huge fall; ease-and-zoom at checkpoints; a warp effect for recall.
- **Post-processing per biome, blended through transitions:** soft bloom, gentle vignette, depth fog, mild depth-of-field blur on far parallax layers, colour grading, optional light film grain. Biome extras: heat shimmer (Hearth), caustics (Flooded Galleries), light shafts and god-rays (Crystal Geodes), breath fog and frost creeping in at the lens edges (late biomes), blowing snow (Whiteout).
- **Rules:** nothing flashes. Screen shake, camera motion, zoom, post-processing and particles each have a slider or toggle in settings and can be fully disabled. Effects must never hide a hazard or a hook. Respect a per-biome performance budget.

### Falling camera: suspense without touching gameplay
- **All fall effects are render-only.** They are layered on top of the smooth follow as visual offsets and **never change collision, input, physics, or the player's view of what lies below.** Maximum offsets are capped so ledges and walls stay readable.
- **Suspense grows with the fall:** as speed and distance rise, the camera leads downward and eases out a little to show the drop, a **low rumble shake** gently grows in amplitude and frequency (always small), the vignette tightens slightly, wind audio rises and, in huge falls, a heartbeat enters. Short falls get none of this.
- **Ricochets and impacts:** a short tumbling kick on each bounce and a scaled kick on landing, then a calm settle and a quiet beat after a huge fall.
- **Settings:** Shake Off / Low / Normal / Cinematic (default Normal-low), plus separate toggles for zoom and vignette.

---

## 8B. DETAIL DENSITY ("tons of detail", never empty, never noisy)

- **Every screen-sized area must feel alive and considered.** Layer set dressing at three depths (far, mid, near): stalagmites, roots, pipes, lanterns, bones, crates, tools, rails, banners and gear left by earlier expeditions.
- **Ambient life:** bats, glow-worms, fungal critters, fish, moths, drifting spores, dust and snow.
- **Environmental animation:** dripping water, swaying moss, flickering lamps, steam, shimmering crystals, creaking timber and ice.
- **Surface detail:** cracks, ore veins, moss patches, frost, wetness, scuffs and footprints, scratch marks and carved names from earlier miners.
- **Dynamic reactions:** dust and gravel on landing, pickaxe sparks and chips, ripples in water, snow disturbed by wind, chain sway when hooked.
- **Per-biome detail list:** `docs/BIOMES.md` defines, for each biome, minimum detail counts per screen at each depth. A tool scans the world and **flags any screen with too little detail** ("no empty screens" check).
- **Readability first:** detail at the gameplay depth is low-contrast. Only gameplay-relevant objects get high contrast and saturation.
- **Rewards for curious players:** tiny discoverable things (carved messages, old camps, hidden alcoves, small story props) that pay off the through-line.

---

## 8C. DAY/NIGHT, WEATHER AND THE HAND LAMP (theme and beauty, zero effect on gameplay)

### The hand lamp (always visible)
- The miner **holds a lamp** in the free hand, raised at shoulder height, swaying with movement using simple pendulum motion (visual only). When hooked or climbing, it hangs from the belt and stays lit. The pickaxe hand follows the mouse as always.
- **A clearly visible light zone:** a warm radial light with soft falloff to an **easily readable edge**, so the player can see exactly how far the light reaches. Fine dust, spores, raindrops and snowflakes sparkle inside the beam, and fog scatters it. Terrain inside the zone gets full detail and rim-light; terrain outside is dimmer.
- **Real 2D shadows** cast by terrain, reflections in water, tiny natural flicker (never strobing).
- **Never a fuel mechanic, never runs out.** A few authored moments use the lamp as a puzzle element (lamp-triggered platforms in Crystal Geodes, lamp-dim navigation in The Quiet Dark), always taught first (Section 4A).
- Lamp skins are cosmetic unlocks.

### Day and night
- **A world clock** drives time of day: dawn, day, dusk, night. Default is a **36-minute full cycle** so players regularly see both. Settings: **cycle**, **sync with my real local time**, or **fixed** (always day, dusk or night). It is **per-player and cosmetic**, so it never affects other players, the leaderboard or any rule.
- **Why a cycle works underground:** surface light enters through the entrance, chimneys, skylights and cracks. The upper biomes are strongly shaped by sky light (shafts of sun, moon and aurora), middle biomes get faint shafts and tinted ambient light, and the deepest biomes follow **"the cave's breath"**: a slow geothermal glow pulse instead of a sun cycle. Transitions are smooth through the same blend system.
- **Night** is deliberate and beautiful: stars and the **southern lights (aurora)** seen through openings in the upper biomes, moonlit shafts, stronger bioluminescence, brighter mineral glow, quieter and sparser music, more prominent lamp. **Dawn and dusk** bring golden and violet shafts.
- **Night perfection rule:** night must never harm readability. Every platform, hook and hazard stays clearly legible through the lamp zone, faint rim-lights and self-illuminated hazard cues. An automated **night-readability check** renders every segment at night and fails the build if any key element falls below a contrast threshold.

### Weather (real-looking rain and snow, purely visual)
- **States:** clear, drizzle, rain, storm, light snow, heavy snow, blizzard (where the biome allows). Smooth transitions over 20-60 seconds. **Each biome has a weather profile** in `docs/BIOMES.md` (for example warm drizzle in Mossbed Hollows, heavy rain through ceiling holes in Flooded Galleries, wind-driven rain in Wind Chimneys, snow increasing from First Frost up, permanent blizzard in the Whiteout).
- **Quality:** layered particles (far, mid, near), splashes and ripples on surfaces, puddles and wet sheen as a shader, snow that settles on ledges cosmetically and slowly clears, far-off muffled thunder, soft low-contrast lightning (never strobing; can be disabled), condensation and breath fog, rain and snow catching the lamp light.
- **No gameplay effect, ever:** weather and time of day must **not change friction, bounce, jump arcs, hook hit areas or any rule.** Authored hazards such as wind gusts are separate, telegraphed gameplay objects, not weather. A **determinism test replays every recorded solution under every weather and time-of-day state** and fails if any result changes.
- **Performance:** particle budgets per biome, a reduced-effects option, and a setting to turn weather off.

---

## 9. UI/UX

Main menu, login/sign-up, flag editor, settings, pause, stats, achievements, collected lore notes, the recall badge with checkpoint art, a subtle height/progress indicator showing your position, other players' flags and biome markers. Calm, clean, matches the world. **Fully localised in English and French** (language chosen at first launch, switchable in settings). Settings include time-of-day mode (cycle, sync with real clock, fixed), weather (off, reduced, full), lamp and effect sliders, and the audio mixer.

---

## 10. QUALITY, FAIRNESS AND TOOLING

- **Level validator:** automatically verify every jump, gap and hook is achievable with the real physics values (max jump height/distance at various speeds, hook release arcs), with a "hard but possible" margin per difficulty tier, and check each section's fall-cost budget. Additional automated checks: **(1)** the path from landing to the Rim is a single chain with no branches, exits or bypasses (only the rare listed shortcuts, which rejoin); **(2)** deterministic fall simulations (Section 4); **(3)** the variety rules in Section 4A; **(4)** night readability (Section 8C); **(5)** replays pass under every weather and time-of-day state; **(6)** the floating-origin shift causes no visible jump or physics change anywhere along the full height; **(7)** camera smoothness (no frame-to-frame camera jumps above a threshold in any recorded replay).
- **Replay bot and solution recorder:** a deterministic input replay for each obstacle proving it is beatable; replays stored in the repo and re-run in CI after any physics change.
- **Dev tools (excluded from release):** free camera, teleport to any biome, hitbox view, slow motion, difficulty heat-map, obstacle inspector.
- **Optional anonymous telemetry** of where players fall most, to tune difficulty later (privacy-respecting, opt-in).
- **Accessibility:** remappable keys, aim-assist toggle, screen-shake slider, colour-blind-safe cues, optional assists (opt-in; the hard mode stays hard).
- **Performance:** stable 60 fps on a mid-range PC; chunk streaming; particle and light budgets per biome.

---

## 11. WHAT THE USER MUST SUPPLY (guide them step by step)

Put click-by-click instructions in `docs/YOUR-TODO.md` for: connecting GitHub (the repo, and Releases), creating a Supabase project and providing the project URL and publishable (anon) key, enabling email auth, downloading and testing the first build, and reviewing screenshots at key moments (look direction, flag editor, first biome). Do all other setup yourself.

---

## 12. LAUNCH NOTES (for later, flag to the user)

Remind the user near release to: check that the name "Mine Climb" is free to use before committing to it publicly. It is a plain descriptive phrase, so check Steam, itch.io and trademark listings; if it is taken, use a subtitle such as "Mine Climb: The Long Way Up" or swap in another name by find-and-replace; review privacy policy/terms; consider where to distribute (GitHub Releases first, itch.io or Steam later); and watch Supabase free-tier limits as players grow.

---

## 13. PHASES AND MILESTONES

**Phase 0: Setup and plan.** Test what the cloud workspace can reach (Section 0A). Set up repo, Godot project skeleton, CI. Split this document (Section 0 rule 7). Write `docs/GDD.md` (world scale, difficulty table, fall-cost budgets), `docs/LORE.md` (Section 5A: spine, cast, timeline, codex list per biome; get the user's approval), `docs/CURRICULUM.md` (Section 4A), `docs/MUSIC.md` (Section 8: the music plan, and get the user's decision), `docs/SEGMENTS.md` (the segment plan, Section 6), `docs/BIOMES.md`, `docs/YOUR-TODO.md`, data formats and a milestone plan with acceptance tests. Ask the user for the Section 11 items, then continue.

**Phase 1: Feel first (no content).** Deterministic controller, mouse-aimed arms and pickaxe, hook mechanic with pendulum physics, materials system, test playground, dev tools, unit tests, art-direction options, the hand lamp and lighting, a day/night and weather prototype, floating-origin test over a 4,000 m test shaft. *Acceptance: the user plays a build and says it feels great; replays are deterministic.*

**Phase 2: Online foundation.** Supabase schema + RLS, sign-up/login, the flag editor with permanence and uniqueness, cloud save, presence with flags. *Acceptance: two test accounts see each other's flags; a flag cannot be edited by any means; a normal account cannot grant itself admin or fly; the admin can toggle Admin Mode, fly, and on turning it off is teleported back to the exact prior state with saves and leaderboards unchanged (tested, including a crash during Admin Mode).*

**Phase 3: Opening and the fall.** Cinematic, mining intro, the snap, the 30-60 second fall, landing. *Acceptance: the opening follows the Section 5A beat sheet, the reveal feels epic, and the user has watched it and signed off.*

**Phase 4: Vertical slice.** Biomes 1-3 fully, with blending, checkpoints, recall, 50+ obstacles each, day/night and weather, original music for each, audio and art pass. *Acceptance: a stranger can play an hour and want more.*

**Phases 5-9: Biome batches** (4-5, then 6-8, 9-11, 12-14, 15-18). Each ends with validator and replays passing, difficulty chart updated, and a playtest checkpoint with the user.

**Phase 10: Polish and release.** Balance pass, performance, accessibility, credits, exports, GitHub Release, simple download page, migration history.

**Release gate (nothing ships until every line is true):**
- Every obstacle's recorded replay passes on the final build; the whole route is completable start to finish by the replay bot.
- No placeholder art, audio or text; no stubbed or TODO code.
- The "no empty screens" scan passes; every biome meets its duration target; the fall-cost budgets pass.
- Zero known crashes and zero known progress-loss bugs; sign-up, flag creation, saving, recall and offline handling all tested.
- The user has played the **full** route at least once on a release candidate and signed off, with their notes resolved.
- Security review done: RLS on every table, no secrets in the repo, admin cannot be self-granted.

At the start of each phase: write the plan, list risks, ask at most the minimum questions needed. At the end: report what exists, how to get and run it, what is untested, and what you need from the user.

---

## 14. NON-NEGOTIABLE CHECKLIST (check before calling anything done)

- [ ] Fluid biome blends, no jarring cuts, correct physics and collisions per material
- [ ] No deaths; falling is the only penalty, and fall cost is budgeted per section
- [ ] Checkpoints are rare (one per biome), feel relieving, beam down to the previous one; recall has **no cooldown**
- [ ] Hooks: red ring with chain, mouse-aimed pickaxe and hands, introduced in waves, escalating
- [ ] Every obstacle unique and proven beatable by a recorded replay
- [ ] Same map for everyone; online-only; accounts; permanent, unique, richly customisable flag
- [ ] Flags visible at positions; online updates every 60 s; offline last position saved; scales cheaply
- [ ] No secrets in the repo; RLS on every table; account deletion exists
- [ ] 12+ hours minimum first-time content (aim 15-20), no filler, slow ramp, last biomes extreme but fair
- [ ] Camera: vertical look-ahead, scout look (Left Alt), dynamic zoom and effects, all adjustable
- [ ] Dense, alive detail on every screen without hurting readability
- [ ] Admin (Ruben) with server-side flag; Admin Mode (toggle) allows Right Ctrl flight, writes nothing, and teleports back to the prior state when turned off
- [ ] One continuous tunnel at least 4,000 m tall, one smooth camera, no loading, no rooms or screens, exactly one path up (only rare, risky, rejoining shortcuts)
- [ ] Falls are suspenseful (render-only camera effects) and ricochets are deterministic, readable, scaled to fall speed, and never "dumb"
- [ ] Keeps teaching new physics, jumps and mechanics throughout; variety rules pass; 54+ one-off set pieces (3 per biome)
- [ ] Hand lamp with a visible light zone; day/night cycle; rain and snow that never affect gameplay; night readability passes
- [ ] A distinct original score and SFX set for every biome, with night mixes; no placeholder music
- [ ] A full, bilingual (English/French) lore system: opening, codex, radio, title cards, ending at the Rim with the shared flag reveal
- [ ] Bottom is calm, dark and lava-lit; top is a harsh blizzard; the journey has meaning, not just cold
- [ ] The user never had to install a tool or answer a technical question