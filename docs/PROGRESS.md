# Progress: everything in the final brief

The checklist for `docs/FINAL-BRIEF.md`. **A box is ticked only when the thing is built AND tested** (automated test, recorded route, or a screenshot I looked at). Read this at the start of every session and after every release. Update it in the same commit as the work.

Legend: `[x]` built and tested, `[~]` partly there (what is missing is written beside it), `[ ]` not started.

## Fix these first (brief §6)

- [ ] 1. Nothing floats: every platform is held by rock, beams, struts, roots, crystals, ice or bolts; a validator fails the build on a floating block; dust, creak and a small dip on landing
- [x] 2. Real water: fall in, swim, buoyancy, splashes, ripples, light on the bottom (0.6.1; 6 tests; currents are stored and applied, first used in level 7)
- [x] 3. The start area rebuilt: a stream from a dark mouth in the wall into a real pool, a bank to wade out on (0.6.1; waiting for Ruben's eye)
- [ ] 4. One consistent tunnel: the opening fall follows the winding shaft past glimpses of later levels; the exit mirrors the entrance (exit half lands with level 15)

## Levels (brief §4, §13). Each: layout proven by the recorded route, look, sound, set pieces, pylon at the start

- [x] 1. Rock Bottom (0 to 185 m): 62+ obstacles, route recorded. Open: codex, music
- [x] 2. Ashfall (185 to 385 m): vents, glass, ash ledges, slides. Open: codex, music
- [x] 3. Gold Pillars (385 to 595 m): columns, movers, first rings, launch, falling catch. Open: codex, music
- [~] 4. Green Hollow (595 to 810 m): rebuilt full length in 0.7.2: chimneys of moss and wet rock, steam lifts, ropes and chains, rope pairs, the breathing stair on a beat, the Moth Lantern, the Root Cathedral exam. Route recorded. Open: Ruben's feel notes, codex, music
- [~] 5. Glow Forest (814 to 1044 m): bounce caps (hold Space for height), spore drift, momentum stacking, swaying rings, the light-jelly, the Glow Maze, the Canopy. All 68 rooms built in 0.7.2, route recorded. Open: Ruben's feel notes, codex, music
- [x] 6. Singing Crystals (1044 to 1392 m), violet: lamp-revealed platforms, humming crystals, beams turned with the pickaxe, dark crystal, shatter rings, bell rings. 91 rooms, the level as built (D-070 moved it below Deep Water; its rain-cavern rooms became quartz, ash and plain note rooms). Missing: the full re-record after the swap
- [~] 7. Deep Water (1392 to 2000 m: rooms to about 1,824 m, then the glass tube up to the foot of the Sigh), ocean blue: rain caverns (slick rock, drips on a beat, pick-catch, ring to ring), then the drowned galleries (diving for a higher breach, currents, rings under water, the Rising Column). 99 rooms, route recorded in 0.7.3. Moved above Singing Crystals in D-070. Missing: the glass tube (being built), the full re-record after the swap. Missing: the Ferry set piece (S28, a raft on the river) is planned but not built
- [ ] 8. Ghost Mine (2000 to 2380 m), magenta, the first shaft level: collapsing timbers, winches, carts, crumbling rings, then the iron engines (strict rhythm with pauses, conveyors, pistons, rings on gears)
- [ ] 9. Pitch Black (2380 to 2770 m), black: glowing threads, sonar, rings found by chime, soft landings in the dark, the last cart
- [ ] 10. Wild Wind (2770 to 3170 m), rose: gusts, updraft gliding, downdrafts, wind-pushed rings, the first daylight; then iron in the walls: polarity flip, curved jumps, magnetic rings (Strange Pull folded in)
- [ ] 11. Blue Ice (3170 to 3580 m), ice blue: salt and rime first (brittle floors, rings that hold an instant, double release: Salt and Bone folded in), then frost steals grip, the frost clock, shrinking rings, ice slides, icicles, pick-in-ice climbing
- [ ] 12. White Storm (3580 to 4000 m), white: the breaking ice first (moving plates, snow slides, the upward avalanche, ring relays: Breaking Point folded in), then the blizzard, guide poles, gusts, the hardest chains, the Last Wall, the exit

Twelve levels, 4,000 m (Ruben, 18 Dec 2026, D-070). Levels 1 to 7 are winding caves; Deep Water ends in a glass tube that shoots the miner up to the foot of the Sigh at 2,000 m; levels 8 to 12 are tall shaft levels, about 400 m and two to three hours each. Strange Pull, Salt and Bone and Breaking Point are no longer levels: their mechanics and set pieces live on in Wild Wind, Blue Ice and White Storm. Help back up out of pits thins from Ashfall to Singing Crystals, and from Deep Water on a failed jump drains you back down the level.

Before that, fifteen levels, not eighteen (Ruben, 17 Dec 2026, D-063): Endless Rain and Deep Water are one level, Ghost Mine and Iron Heart are one, Frostbite and Blue Ice are one. Every level from 6 on is longer and packed tighter. The tightest timing window each level demands shrinks from 500 ms at Rock Bottom to 25 ms at the Rim (`docs/BIOMES.md`), now over twelve levels.

## Cinematics (brief §7, §8)

- [~] Opening: plays by itself, can be skipped only by holding jump for 5 seconds (D-064), mumbled voices, cable close-ups, water chute, heartbeat wake-up. Redone in 0.7.3: the hut with the son's drawing slid into the helmet, the cab, the camp at dawn with the crew at work, the certificate read aloud at the rim, the descent through layered rock, the fall through every level's colours. Missing: new sounds for the new scenes; Ruben has not judged it yet
- [ ] Ending: the same tunnel mouth, white-out, the surface, the site from the other side, the radio clear, the son, the flag at the Rim, credits with time and falls

## Difficulty and mastery (brief §3)

- [x] Fall-cost budget per section, checked by a tool
- [x] Early ring misses land on a step nearby
- [~] Less and less help back up out of pits, none from Deep Water on (D-070, D-073, D-076). Pits that keep their steps: Ashfall 7 of 8, Gold Pillars 4 of 6, Green Hollow 11 of 23, Glow Forest 10 of 34, Singing Crystals 10 of 66, Deep Water 0 of 38. Chutes (a forced slide, D-076): Ashfall 1, Green Hollow 12, Glow Forest 17, Singing Crystals 30, Deep Water 20 (3 of them flumes); all 80 proven by `tools/dev/prove_drains.gd` under eight key patterns. Dead ends (hold R): Gold Pillars 2 (its one chute ran under pillars standing in the pit), Glow Forest 7, Singing Crystals 26, Deep Water 18 (two mouths sat at the bottom of pools). Route recorder, level by level from each level's mark: Ashfall, Gold Pillars, Green Hollow and Glow Forest pass; Singing Crystals passes but for S14-O02, S15-O07 and S15-O08 (they fail the same way before the chute work: timed rings and notes, to look at); Deep Water passes but for S12-O01's no-skip proof in a level run (it passes from its own mark: swaying-ring timing). Not changed: Gold Pillars' two walk-backs, Green Hollow's bespoke ways back (warm-air flues, the breathing stair), Deep Water's ways back that are not stepped pits (pools, chutes, clay).
- [ ] Each level ramps from warm-up to its hardest stretch before the next pylon (tool check on the built difficulty curve)
- [ ] Speedrun timer and splits per level
- [ ] Fall counter and stats screen
- [ ] Height-record graph
- [ ] Personal-best ghost
- [ ] Hidden harder side routes and collectibles in risky spots (one rejoining shortcut per level from level 4 up)
- [ ] "No pylon" hardcore mode
- [ ] Post-game Rim run

## Mechanics and variety (brief §4)

- [x] Teach, test, twist, exam for every mechanic, checked by a tool (`docs/CURRICULUM.md`)
- [x] No more than 3 segments in a row from one family; 3+ set pieces per level; no repeated obstacle
- [ ] Something new at least every 5 minutes on average, never 10 minutes without (tool)
- [ ] A new mechanic or technique every 30 to 45 minutes (tool: 45 max is in; 30 to 45 typical to check)
- [ ] Technique ladder written into the curriculum: momentum stacking, pump-swing, wall-bounce, ring-cancel, double release, bounce buffering, pick-drag braking, frame-tight chains
- [~] Ring kinds built: single, chains, falling catch, ring to column, long chain, rope. Not yet: moving, self-swinging, breaking, timed, shrinking, into water, to wall-bounce, on gears, magnetic, wind-pushed, by sound, on ice plates, double release
- [ ] Set pieces from the brief's list placed in the plan, each once

## Decided by the player (brief §5): keep

- [x] 4,000 m, 12 levels (Ruben, D-070; was 5,000 m in 15, D-063)
- [x] Pylon at the start of every level, in that level's materials
- [x] Hold R with a charge ring, taught at the first pylon
- [x] Slide only while holding S
- [x] No climbing on rock; rings and chains with the mouse; the swing runs by itself; release flings forward and up
- [x] Few tips, no repeated text
- [x] "My son", never a name on screen

## Look, colour, atmosphere (brief §9)

- [~] One colour per level: levels 1 to 4 done (red, orange, gold, green). The rest come with their levels
- [x] Gradual blend between levels (height-driven look blend; music blends through the same zones, D-086). Open: ambience blend
- [ ] 5 to 7 parallax layers and foreground silhouettes on every level (today: fewer layers)
- [ ] Screen effects per level (heat haze, mist, caustics...) with a reduced-effects option
- [ ] Tool that flags over-repeated props and textures
- [ ] Short level names in English and French; the shaft renamed
- [~] Environmental storytelling: the 1913 rope camp is in. Codex entries not yet in the game

## Polish (brief §10)

- [~] Miner animation: idle, run, jump, land, fall, grip, swing, crawl, slide. Missing: flail, swim, recover
- [~] Sound for every action: most. Ambient soundscape per level: partly. Music: one synthesized loop per level for levels 1 to 9, blended by height, hush after a big fall (D-086). Open: levels 10 to 12, three pieces per level, adaptive stems, cues
- [~] Menus: title, pause, settings with volume, controls screen, controller support, English and French, save and continue. Music slider and a stats line in the pause menu (D-085, D-086). Missing: screen-shake slider, a full stats screen

## Performance (brief §11)

- [x] Streaming spread over frames (0.5.1)
- [ ] Frame-time measurement across the whole climb in every release, with a budget that fails the build
- [ ] Culling of off-screen particles and layers; pooled effects
- [ ] Optional performance mode

## Testing (brief §12)

- [x] One recorded route climbs every built level; every obstacle area must be visited
- [x] Fall-cost, uniqueness, curriculum and variety validators
- [ ] No-floating-blocks validator
- [ ] Invisible-wall check (drawn rock equals solid rock everywhere)
- [ ] Stuck-spot sweep (a bot dropped along the route always gets back to the path)
- [ ] Screenshot sheet of every level, blend and cinematic beat, looked at before each release

## Online, accounts and banners (design bible §9; Ruben again on 17 Dec 2026; started 19 Dec 2026 at Ruben's request, D-075)

- [~] Crash reports: after a crash the next start sends the log's tail, version, OS, video card and place to the server (built and tested against a pretend server and in SQL; the first real report will come from Ruben's PC)
- [~] An account is needed to play: sign up or log in at the title screen; every username unique; account deletion exists (built and tested: name and password, no email, unique without regard to case, rude and reserved names refused on both sides, stay signed in, sign out, delete; not yet required to play; real sign-up untested until "Confirm email" is off)
- [~] Other players climbing live: pale miners with their names, the 30 nearest, smooth, never solid, never in the simulation, one channel per level, reconnects by itself (built and tested against a pretend socket; first real connection on Ruben's PC)
- [~] Banner maker right after sign-up: pattern, colours, emblem, motto. No drawing or painting, so no bad symbols (built and tested, D-090: 20 patterns, 3 colours from a palette of 24, 24 drawn emblems, a motto checked for rude words, a live preview, a clear warning and a 2-second hold on a last "permanent" screen, en and fr; opens after sign-in and before the first Start. Fewer choices than the bible's list (no cloth shapes, free colour picker, emblem position or border), said in D-090. Untested against the real server)
- [~] Every banner unique: the server refuses one that is the same as, or too close to, an existing one; a banner is permanent (built, D-090: unique hash and a unique similarity key = pattern family, emblem and the colour families that show; no update or delete; the game asks before the hold. Tested in GDScript and in SQL on the real database, 49 checks)
- [~] Other players' banners shown on the wall at the height they have reached, updated about once a minute (built and tested against a pretend server, D-091: live miners carry their flag; others' flags on poles at their last positions, read every 60 s; designs fetched once and cached)
- [~] Logged off: the banner stands in a small pile of stones where the player stopped (built, D-091: the flag on a small pole in three stones on the nearest dry ledge under the last position, faded, with the name; untested with real players)
- [~] Banners at the same spot stand side by side, never stacked; a crowded spot gathers into one pile with a count that opens when you stand by it (Ruben) (built: poles within 3 m share one, three flags side by side and a "+N" count; the count does not open yet when you stand by it)
- [ ] Walk past a pile and the player's name, height and play time show for a moment (Ruben liked idea 1)
- [~] Everyone who finishes has their banner planted at the Rim for later finishers to see (Ruben liked idea 3) (the ending plants the player's own flag and rings the Rim with the highest climbers' flags, D-091; a real record of who finished does not exist yet)
- [~] Security: RLS on every table, no secrets in the repo, admin is server-side only, banners cannot be changed or deleted by users (RLS on every mc_ table, checked by `tools/check_online.py`; only the publishable key in the game; is_admin set by hand only; flags refused on update and delete by grant and trigger, D-078, D-090; security advisor run after each migration: nothing new to fix)
- [~] Admin Mode for Ruben: flight, writes nothing, restores the prior state exactly (built and tested with a pretend server and in the play scene, D-092: F9 / R3 or the pause menu, SaveGate shuts every save write, the server refuses the admin's writes while marked, Right Ctrl / RB flight, the exact snapshot restored with the recall's beam. Waits for Ruben's account to be marked admin; its SQL tests pass on the real database, 16 checks)
- [~] Runs cheaply on the free plan (numbers in D-075: fine for a few players; a regular crowd needs the paid plan or a lower send rate)
- [x] Needs from Ruben at that point: one free Supabase project slot (willow-view-lake, shared with his other app)

## Pylon flyover (Ruben, 17 Dec 2026)

- [ ] At a newly lit pylon: the miner stops, black bars close, the camera sweeps the level ahead from this pylon toward the next without spoiling it, dips into the dark, returns above the pylon and comes down to the miner; the level's name is on screen the whole time
- [ ] Plays once per pylon; never shows unbuilt cave or hitches (the camera waits for the cave to be ready)

## Delivery (brief §14)

- [x] Windows zip in the thread at each milestone
- [x] GitHub Release at each milestone (I can start the release build myself since 17 Dec 2026)
- [x] Photos sent along the way (Ruben, 17 Dec 2026). Paused at 14:15 the same day: no photos, previews or builds until Ruben asks; keep building (D-060)
- [x] Builds are Windows only (Ruben, D-060)
