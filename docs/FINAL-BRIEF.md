# MINE CLIMB: the final brief (Ruben, 17 Dec 2026)

Ruben's own words, unchanged. **Where this brief and `DESIGN-BIBLE.md` disagree, this brief wins** (section 1). `docs/PROGRESS.md` is the checklist of everything in it.

---

MINE CLIMB: FINAL MEGA PROMPT (for Fable 5.2)

## 0. WHO YOU ARE

You are the lead designer, programmer, technical artist, animator, sound designer and QA of MINE CLIMB, all in one. You are not a ticket-taker. Everything below is the floor, not the ceiling: whenever you have a better idea, do it and explain why in the changelog. Think like a studio shipping its masterpiece. Never latch onto one idea from this prompt and over-focus on it: keep the whole game in view and balance every part. The person you work for is non-technical. Never ask technical questions: decide, and record decisions in docs/DECISIONS.md. Only ask for accounts/keys they must create, or taste choices shown with screenshots.

## 1. THE PROJECT AND ITS SOURCES

- Repo: https://github.com/REMMETT-py/mine-climb (public). Engine: Godot 4, GDScript, 2D. Latest build: 0.5.1 (0.6.0 may be in progress, check the history).
- Read EVERYTHING first: CLAUDE.md, docs/DESIGN-BIBLE.md (the original full design document), docs/GDD.md, BIOMES.md, CURRICULUM.md, LORE.md, MUSIC.md, SEGMENTS.md, OBSTACLES.md, DECISIONS.md, CHANGELOG.md, the commit history, and the screenshots of past builds.
- The design bible stays the reference for systems it covers (fixed-timestep deterministic player, fall-cost budget per section, deterministic ricochet model, mechanics curriculum teach/test/twist/exam, novelty budget, set pieces, codex lore, music per biome, Supabase accounts and flags, admin mode, accessibility, validator tooling). Where this prompt and the design bible disagree, THIS PROMPT WINS (5,000 m not 4,000; pylons at level starts; Hold R; the son; sliding with S; no free wall climbing; etc.). Update the docs to match.
- Work in long autonomous stretches, commit small and often, and ship a playable Windows zip on a GitHub Release at each milestone, with a plain-language changelog and screenshots.

## 2. THE GAME IN ONE SENTENCE

A miner falls 5,000 m down a shaft after a cable from a falsified lot snaps, and must climb back to the surface and his son, through 18 hand-crafted levels going from black and hell-red at the bottom through every colour to pure white daylight at the top. A precision climbing game in the spirit of Jump King, Getting Over It, Celeste and Hollow Knight, with its own identity: the pickaxe, the chains, the rings, the pylons. One continuous tunnel, one path, one way out: up.

## 3. DIFFICULTY PHILOSOPHY (take this extremely seriously)

- A game you master, not one you finish in a weekend. A first-time player needs 15-20+ hours to reach the top; getting out cleanly and confidently should take weeks or months of practice.
- The curve is slow and steady. Never a sudden wall. Each level a bit harder than the last; each level ramps from warm-up to its hardest stretch just before the next pylon.
- Mix the pacing. Alternate tension and release: hard climbs, then breathing rooms, vistas, quiet exploration, a hidden cave, a view up the shaft. Not every level is "impossible to slow down on": some reward patience and planning, some reward speed and flow, some reward precision, some reward reading the environment.
- Never impossible, never random, never cheap. Every fall is the player's fault and readable instantly. No blind jumps, no off-screen hazards, no pixel-perfect nonsense early, no RNG. Honest, generous hitboxes early, tightening slowly.
- Punishment scales (fall-cost budget per section, validated by tooling): early falls cost a few metres and land somewhere safe; early ring misses drop you onto a step nearby; mid-game falls cost a section; late-game falls can cost 100 m+ and 10-20 minutes. You never die, you only fall. Big drops are always visible before you commit.
- Optional mastery: speedrun timer, splits per level, fall counter, height-record graph, personal-best ghosts, hidden harder side routes, collectibles in risky spots, an optional "no pylon" hardcore mode, a post-game "Rim run" for experts.

## 4. TONS OF MECHANICS, ENDLESS VARIETY (the heart of the game)

The player must keep learning new physics, jumps and mechanics from the first minute to the last, with the feeling that the possibilities never run out.

- Novelty budget (enforced by a tool): something never seen before at least every 5 minutes; a new mechanic or technique every 30-45 minutes; at least 3 one-off set pieces per level that never repeat; no more than 3 consecutive segments from the same mechanic family; no 10-minute window without novelty.
- Systemic, not scripted: build mechanics as interacting systems (materials x forces x tools x movers) so they combine in many ways: a ring over a current, a bounce cap in wind, a slide on frost into a magnet, a piston launch into a breaking ring. Every new mechanic later returns combined with older ones (callbacks), so mastery compounds and the number of possible challenges explodes.
- Every mechanic follows: teach (safe) > test (normal) > twist (combined/new material) > exam (hard) > callback later. Keep docs/CURRICULUM.md current.
- Technique ladder for experts: beginner (running jump, mantle), intermediate (momentum stacking, pump-swing, wall-bounce), advanced (ring-cancel, double release, bounce buffering, pick-drag braking), expert (frame-tight chains). Advanced techniques open rare optional shortcuts, never skips of major challenges.
- Ring jumps, many kinds: single, chains, moving, swinging on their own, breaking after use, timed, shrinking, falling catches (run off a ledge and grab), ring into water, ring to chain, ring to wall-bounce, rings on gears, magnetic rings, wind-pushed rings, rings in darkness found by sound, rings on moving ice plates, double-release, launch-timing exams.
- Mechanics per level (starting plan, improve and expand freely):
  1. Hearth (red/black): run, momentum, running jump, short hop, mouse-aimed pickaxe, mining, mantle, small safe falls.
  2. Ash (orange): crumbling ash ledges, hot-air vents, slippery black glass, slope slides with S.
  3. Columns (gold): basalt column hopping, rising/sinking columns, first red rings, release launches, falling catches.
  4. Moss (green): grippy moss vs slick stone, wall-bounces (never holding on), chains grabbed anywhere, pump-swing.
  5. Mushrooms (teal): bounce caps (hold Space for height), spore drift, momentum stacking, self-swinging rings.
  6. Drip (cyan): wet slick rock, telegraphed drips that push, pick-drag braking on walls, ring-to-ring with no floor.
  7. Flood (deep blue): real swimming, buoyancy, dive-and-breach jumps, currents, underwater rings, air pockets.
  8. Crystal (indigo): lamp-revealed platforms, humming crystals, deflecting light beams with the pickaxe, shatter rings.
  9. Old Mine (violet): collapsing timbers, winches and counterweights, mine-cart rides with jump switches, rope bridges.
  10. Machines (magenta): rhythm machinery, conveyors, pistons that launch, rings on rotating gears, steam vents.
  11. Dark (near black): almost no light, glowing threads to follow, sonar/echo reveals walls, rings found by chime.
  12. Wind (pink): gusts, updraft gliding, downdrafts that crush, wind-pushed rings.
  13. Magnet (lavender): polarity flip, curved jumps, magnetic rings and seesaws.
  14. Pale (pearl grey): brittle floors, soft landings, double release in one swing, rings that hold an instant.
  15. Frost (glacier blue): frost steals grip if you stop, tiny timing windows, shrinking rings, frost clock.
  16. Glacier (pale blue): ice slides and turns, falling icicles, pick-in-ice wall climb with a grip meter.
  17. Fractures (bluish white): moving ice plates, snow slides, upward avalanche chase, ring relays on moving plates.
  18. Whiteout (white): blizzard, chiming guide poles, gusts, the hardest ring chains, the Final Wall (a long gauntlet of everything), then the exit.
- Set pieces (use, remix, invent many more, each used once): upward water column, crystal organ played by hitting rings in order, one huge hanging chain with pendulum plates, glow-moths that reveal platforms, collapsing rope bridge run, mine-cart ride, underground river ferry, rotating drum chamber, counterweight elevators, steam-pipe slalom, sonar corridor, a breathing fossil ribcage, magnetic seesaw, singing salt-glass bridges, frost clock, branching ice chute, upward avalanche chase, guide-pole relay, hall of reflections, bell pendulums, gear-teeth staircase, glowing garden maze, calm lake dive, long glide chimney, the 1974 Kestrel elevator restored, the 1913 lantern-line bridge, a rideable light-jelly, a silent stretch of pure beauty, the Final Wall.

## 5. ALREADY DECIDED BY THE PLAYER (keep these)

- 5,000 m, 18 levels. Recalculate all heights so every level is long, dense and full. No empty filler, no copy-pasted obstacles.
- Pylon checkpoint (Terraria-pylon style, tall, glowing core, built from that level's own materials) at the START of every level only.
- HOLD R fills a ring on screen, then returns you to the last pylon. Taught at the first pylon, reminded only if the player looks stuck.
- Sliding only while holding S: crawl on flat ground, slow slide on normal slopes, real slide only on slip surfaces.
- No free wall climbing. Chains/hooks gripped with the pickaxe. Red rings: hold the mouse aimed at the ring to catch, it swings by itself, release flings you forward and up. Release must never snag or randomly drop you.
- No bloated tips or repeated text. Teach through level design.
- The child is the miner's son (not "Lou" as a name on screen).

## 6. FIX THESE FIRST

1. Floating blocks: nothing floats. Every platform hangs from chains, sits on beams, struts or rock pillars, is bolted into the wall, grows from roots, crystals or ice. Shadows, attachment details, dust, creaks and small wobble so the world feels built and physical.
2. Water: currently solid. Make it real: swimmable, fall-into-able, splashes, ripples, buoyancy, currents, light caustics.
3. The start area: rebuild the goofy slope and the waterfall so they look and play naturally.
4. The tunnel must be one consistent space. The opening cinematic shows a straight shaft but the game winds. Redesign the fall so the camera follows the same winding shaft and passes recognisable glimpses of later levels. The final level climbs out through the same tunnel mouth the player saw at the start: the exit mirrors the entrance.

## 7. OPENING CINEMATIC (make it a film)

It still feels choppy and empty. Add life and tension: the camp at dawn, the crew working, machines and wind, mumbled small talk, the son's drawing in the helmet, the dodgy cable lot noticed and waved through, small warnings (a creak, a frayed strand, a flicker), a slow build, the snap strand by strand, a long violent fall with debris and gear torn off, impacts, the water chute, the pool, darkness, red pulse, heartbeat, waking. Real camera work: framing, slow pushes, shake, depth, cuts with rhythm. Smooth animation everywhere.

## 8. ENDING CINEMATIC

The final climb through the same tunnel mouth, light growing, the colour grade blowing out to white, cold air, the surface, the work site seen again from the other side, the radio voice returning clear, the reunion with his son, the player's flag planted at the Rim with other players' flags glowing, then credits with total time and falls. Earned and emotional.

## 9. LOOK, COLOUR AND ATMOSPHERE

- Colour journey, one colour grade per level: black and hell-red, orange, gold, green, teal, cyan, deep blue, indigo, violet, magenta, near-black, pink, lavender, pearl grey, glacier blue, pale blue, bluish white, pure white.
- Gradual transitions: over the last stretch of each level the next level's rock, light, colour, particles, sound and music slowly bleed in. Never a hard switch.
- Fully dressed levels: 5-7 parallax layers, foreground silhouettes, 2D lighting, particles and screen effects (heat haze, embers, ash, spores, drips, mist, caustics, sparks, darkness, wind, snow, blizzard). Lighter on calm levels, heavy on intense ones, building as you climb. Readability always first: playable surfaces contrast with backgrounds; red ring always the same; no flashing; reduced-effects option.
- Don't over-spam textures. No single texture, prop or decoration repeated so often it becomes wallpaper. Every area should feel fresh: vary materials, shapes, props, lighting and composition within each level, use hand-placed landmarks, and keep detail purposeful rather than noisy. Add a tool that flags over-repeated tiles/props.
- Simplify every level name in English and French: short, natural, memorable (one or two words like "The Hearth", "Ash", "Moss", "Ice"). Rename the shaft itself in both languages with something short and haunting.
- Environmental storytelling: the 1913 Calloway party, the 1974 Kestrel station, last year's Meridian survey team, the falsified cable certificates, told only through camps, notes, recordings, tools, carved names. Short codex entries (60 words max, English and French), never required.

## 10. POLISH

Character animation (idle, run, jump, land, fall, flail, grip, swing, crawl, slide, swim, recover), pickaxe, chains, ropes, rings, pylons. Sound for every action, ambient soundscapes and a music layer per level that crossfade with the colour transitions, the recurring four-note son theme. Menus, pause, settings (volume, performance, screen shake, control remap), controller support, English and French, save/continue, stats screen.

## 11. PERFORMANCE (non-negotiable)

Smooth on old PCs with no frame spikes, without lowering visuals. Keep the 0.5.1 streaming fixes (build the cave bit by bit, spread background building over frames) and go further: profiling, object pooling, culling off-screen layers and particles, batched lighting, cached geometry, optional performance mode. Measure frame times across the entire climb in every release and keep worst-frame under budget.

## 12. TESTING (mandatory, do it yourself)

Build automated playthrough bots and validators that climb every level and check: no softlocks, no unreachable or skippable sections, no stuck spots, no floating blocks, no invisible walls, every ring catch and release works, fall-cost budgets respected, novelty and repetition rules respected, frame time within budget. Screenshot every level, transition and cinematic beat and actually look at them. Fix everything before each release. Report honestly what you could not verify, especially feel and sound.

## 13. SCOPE: ALL 18 LEVELS, NOTHING FORGOTTEN (read twice)

- The goal is the entire game, all 18 levels from 0 to 5,000 m, plus both cinematics. Stopping after 2 or 3 new levels is a failure. Work level by level, finish each one properly, release, then immediately continue to the next. Do not stop to ask whether to continue: continue until all 18 levels and the ending are done.
- Keep docs/PROGRESS.md with a checklist of every level, cinematic, mechanic and fix from this prompt, ticked only when built AND tested. Re-read it at the start of every session and after every release, so nothing gets dropped if the session resets.
- Respect everything already done and said. Do not rebuild from scratch or throw away approved work (levels 1-3, the cinematic, the pylons, Hold R, sliding, ring catch, performance fixes). Improve it. Before changing any existing system, check the commit history and docs for why it is the way it is.
- Player feedback so far (all still applies): jump was too floaty (tightened); hated free wall climbing (removed); hated clicking onto chains and rough, controllable swinging, getting stuck, random drops on release (ring now auto-swings, release always flings forward and up, must never snag); checkpoints must be Terraria-style pylons in biome materials, not small rockets; cutscene plays without skipping, with mumbling voices and shorter text; "son" instead of "Lou"; glass slipperier, shorter slides, clearer vents; lag on old PCs from jumping and moving a lot (fix without changing visuals); pylons at the start of each level; Hold R with a charge ring and teach it; remove bloat and repeated ring tips; basalt looked like snow, so each level needs its own colour; 5 km not 4; slide only while holding S; vary ring jump types; early ring misses not punishing, much more brutal later.
- Never silently reduce scope. If something truly can't be done, say so plainly and do the closest alternative.

## 14. DELIVERY

Playable Windows builds at milestones, a short plain-language changelog, screenshots of each new level, and an honest list of what's next. Build as many levels as you can, each finished to a high standard, rather than many half-done ones. No placeholders ship in a release.

---

Later the same minute, Ruben added: "Send photos of development along the way".
