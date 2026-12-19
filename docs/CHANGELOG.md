# Changelog

What exists, newest first. Written for a reader who was not here.

## 0.8.2 (19 Dec 2026): the shaft dressed

- Timber and iron shaft sets on the back wall of the Sigh every 5 to 8 m, wall to wall, up to the top pylon, with straps, bolts, slack cables, marker plates and chain stubs. Dim and far back, never read as a ledge.

## 0.8.1 (19 Dec 2026): no more freezes when falling or jumping, the shaft held up

- **Freezes and "crashes"**: a chunk of cave coming near the camera was built in one go (0.2 to 0.9 s). A jump or a fall near a chunk edge froze the game; fast flight froze it for seconds (the crash report of 19 Dec ends mid-flight with no error). Chunks are now built a slice per frame, ahead of a fall, props one at a time, and nothing around the camera is let go.
- **The shaft (level 8 up)**: every shelf out in the shaft hangs on an iron girder run to the shaft wall, with a raking strut and, on long spans, a truss web (66 girders). Scaffold legs that ended in the air are gone. A pipe run in mid-air moved onto the wall.
- **Camera** in the shaft sits a little lower, the miner nearer the middle.

## 0.8.0 (19 Dec 2026): online for real

- **Sign in to play.** The account screen comes first; no climb without an account and the server (D-093).
- **Your flag** (D-090): a banner maker before your first climb (patterns, three colours, an emblem, a motto). Permanent, unique, never too close to anyone else's. Other players' flags are on the wall where they climbed; live players carry theirs.
- **Admin tools only for Ruben's account**: the level buttons, the cinematics, flight, and Admin Mode (F9: nothing is saved while it is on; turning it off puts everything back exactly).
- **Forgot password**: ask for a code, Ruben sees it under "Password codes" and gives it to you, type it with a new password and you are in (D-093).
- **Controller: slide on RB** as well as the stick.

## Unreleased: flags and Admin Mode

- **The banner maker (D-090).** After signing in, and before the first climb, every player makes their flag: one of 20 patterns, two colours for the cloth and one for the emblem from a palette of 24, one of 24 drawn emblems (or none), and a motto if they like. A live waving preview, the server's answer ("no other flag looks like this one" or "too close to another player's flag") as soon as the design rests, a clear warning that it can never be changed, and a last screen where the button must be held for two seconds. The server refuses a design too similar to another (same pattern family, emblem and colour families) and never lets a flag be changed or deleted.
- **Flags in the world (D-091).** Others climbing live carry their flag on their back. Players who are away leave their flag on a small pole on the nearest ledge where they stopped; poles close together share one and count the rest. Designs are fetched once and remembered. In the ending, the miner plants his own flag and the Rim is ringed with the highest climbers' flags.
- **Admin Mode (D-092).** F9 (or the right stick's click, or the pause menu's admin strip): nothing is saved, on this computer or on the server, Right Ctrl held flies, and turning it off puts everything back exactly as it was. A red banner says so while it is on.

## 0.7.9 (19 Dec 2026): music and the climb's numbers

- **Music** (D-086): an original loop for each built level, 1 to 9, all sharing the son's theme, cross-fading by height like the colours; a big fall hushes it for a moment. Music slider in the pause menu.
- **The climb's numbers** (D-085): play time, falls and best height, in the pause menu and in the ending's credits.

## Unreleased: music and the climb's numbers

- **Music (D-086).** Every level from Rock Bottom to Pitch Black has its own quiet loop of about three minutes, composed in code and synthesized (no samples), each carrying the son's four-note motif in that level's instrument. The loops cross-fade by height through the same zones as the colours. A big fall hushes the music for a few seconds. A **Music** slider sits under Sound in the pause menu; Sound now sets the effects only.
- **The climb's numbers (D-085).** Play time (only while actually playing), falls (any drop of more than 4 m), the best height and the time spent in each level are counted and kept in the save. The pause menu shows them in one line under its heading, and the ending's credits show the real time and falls.

## 0.7.8 (19 Dec 2026): Ghost Mine to the top, the ending

- **Ghost Mine finished** to 380 m above the floor of the Sigh: Steam Slalom, the Bells, Worn Teeth, the Drum and the Last Wheel, then a rest gallery and a 30 m climb where the machines thin out and the light dies, up to Pitch Black's pylon at 2,379 m. 51 obstacles instead of the 110 planned (D-079).
- **The ending cinematic** (D-080): the tunnel mouth, white-out, the camp from the far side, the son, the Rim at first light, the flag, the pull-back over the flags, credits. "Replay ending" in the pause menu's admin strip.

## Unreleased: Ghost Mine reaches its top, and the light drains into Pitch Black

- **Ghost Mine is built to its top (D-079):** 51 rooms up the Sigh, 380 m from its floor to The Machines Stop, every one proven by a recorded run. The new top third: a ring on a slow wheel (catch it low, leave at the top), a board to a second wheel, a wheel dipping its ring through a flooded sump, a prism whose light holds a dark slab while a third wheel throws you there, **The Steam Slalom** (a skip up the wall and across under a stamper and a hot drip, its steam buffer throwing you up the far wall), **The Bells** (two bronze bells swinging in turn, their clappers red rings, reached from a piston on the same beat), **Worn Teeth** (a belt, a piston, and a crystal ring on a gear that holds for one swing), **The Drum** (a skip up a bell's arm, the great winding drum's treads, then one last fast wheel across the shaft).
- **The ease into Pitch Black:** above the last lantern the shaft goes on up with no lamps and no daylight: five old rings on chains lost in the dark and bare shelves, the magenta draining to near black, to Pitch Black's pylon at its entrance.
- **Pitch Black has its colours** (near black, lamp-lit, a deep-water accent), so the height blend takes Ghost Mine's magenta down to black instead of holding it.
- Level 8's plan now asks for the 51 rooms that are built (it asked for 110) and about 100 minutes (it said 120). Said plainly in D-079.

## 0.7.7 (19 Dec 2026): smoother swings, chutes that work, the tube from inside, online begins

- **Swinging no longer lags.** A step of the simulation is about 16 times cheaper (the light was traced again every step), and the throw preview runs less often and looks only at what is near (D-074).
- **Fewer crashes on Windows.** The game draws through Direct3D 11 (ANGLE) instead of the graphics card's OpenGL driver (D-074). After a crash, the next start sends the log to the server, so the cause can be found (D-075).
- **Chutes rebuilt (D-076).** Inside a chute you always slide, fast, to the exit; you cannot stop, stand or jump out. Every chute is one tube with a mouth that reads as an opening, themed per level. 80 proven by a new checker; 3 that could not work removed (their pits are dead ends: hold R).
- **The water tube from inside (D-077).** The miner rides behind the front glass, inside the water, and pops out over the lip.
- **Steady shaft walls (D-077).** The rock's shading is pinned to the world, so walls no longer shimmer as the camera moves.
- **Ghost Mine cleaned up (D-077).** No machine's travel passes through a ring, a ledge, a wall or another machine (checked by the build). Four rooms re-tuned for the new swing.
- **Online, first part (D-075).** Sign in with a name and a password; other signed-in players climb live beside you as pale miners with their names; your last position is kept every minute and shown to others as a small cairn when you are offline. Needs two clicks from Ruben on the server before sign-up opens (YOUR-TODO A and B).

## Unreleased: online, first part (D-075)

- **Crash reports:** if the game did not close normally, the next start sends the end of its log, the version, Windows version, video card and where you were to the server, so crashes can finally be found. No account needed.
- **Accounts:** top right of the title screen, **Sign in**: a name and a password, no email. Names are unique, 3 to 16 characters, and rude or reserved ones are refused. You stay signed in. Sign out and Delete account are on the same screen.
- **Ruben is the admin:** in released builds, flight and the level buttons are only for the account named Ruben (the server says so; no game file can change it).
- **Other players, live:** signed in, you see everyone climbing in your level as pale miners with their names, moving smoothly. They never block you and never change your climb.
- **Where others stopped:** players who are not playing right now show as a small pile of stones with their name, where they last were.

## Unreleased (after 0.7.6): drains that work, a harder Glow Forest, mixed rooms

- **Chutes you cannot stop in** (Ruben 0.7.6, D-076): once a miss is in a drained pit or its chute, the miner slides, quick and steady, whatever the keys: no standing, no walking back up, no jumping out, all the way to the mouth, where he comes out on his feet. Deep Water's flumes carry you the same way (no stroke, no leap). Pits where something stands on the floor, and mouths at the bottom of a pool, trapped a miss: those pits are now dead ends (hold R).
- **Chutes drawn as one tube:** a dark bore through solid rock, lined per level (black glass, timber planks, worn stone with spores, glassy crystal, limestone or running water), a mouth worn round at the top, the hole darkening into the rock. No more slab of rock across the room, no ellipse ring, no stray line across the pit floor.
- **Every drain proven:** `tools/dev/prove_drains.gd` drops a miss into every drained pit under eight key patterns; all come out of the mouth without stopping.
- **Singing Crystals:** Slide to the Light (a glass slope into a gulf, the lamp carried ahead onto the far slab) is proven; a pick held in a ring no longer strikes a humming crystal seconds after you let go.
- **Drains that really drain** (D-073): a pit that drains now tips its floor toward the hole steeply enough to slide on (long pits lay flat before, so a miss just stood there); no chute opens into a moss wall a room kicks off; steep chutes are taller inside; a drain never sends you below the level's own pylon.
- **How much help back up is left:** Ashfall 7 of 8 pits keep their steps, Gold Pillars 4 of 6 (one drain, one dead end), Green Hollow 11 of 23, Glow Forest 10 of 34, Singing Crystals 10 of 66, Deep Water none (half drain down the level, half are dead ends: hold R).
- **Glow Forest is harder:** nothing catches a miss off the Great Cap's crown (back to the foot of the tower); Down the Far Side is five narrow caps over mulch you cannot leave; Carry It is five narrow caps in a row.
- **More mixed rooms in Ashfall and Gold Pillars:** crusts of ash in Slide and Stick, Vent Hopping and Ember Breath, a glass slope into warm air, a crust in the Giant's Causeway, an ash lip after a ring.
- **Deep Water's coda** has five notes, closer together.
- **Inside the water tube** (Ruben, 0.7.6): the miner rides behind the glass, in the water, with bubbles, highlights and brass bands in front of him; he steps through the mouth's arch, rises behind the head's iron and pops out over its lip with a burst.
- **Steady shaft walls** (Ruben, 0.7.6: "glitchy and flashing"): the rock's shading no longer slides and re-rolls under the camera, and the grain no longer jumps when the world shifts.
- **Ghost Mine machines clear of everything** (Ruben, 0.7.6: "all colliding"): no cage, counterweight, skip or ring on a winch runs into a ring, a ring's swing, a ledge or another machine; the build checks it from level 8 on (D-076). Rooms moved: S03, S04-O03 to S06-O01, S09-O02, S10, S13; all re-proven.

## 0.7.6 (18 Dec 2026): twelve levels, the water tube, Ghost Mine begins straight up

- **Twelve levels, 4,000 m** (Ruben, D-070): Singing Crystals is level 6, Deep Water level 7, and at the top of Deep Water a glass water tube carries you up to the floor of the Sigh at 2,000 m (D-072). The tube is a pylon: recall to it and you rise out of the dark and pop out of its head again.
- **Ghost Mine, the first shaft level:** one vertical pit, walls on both sides, the route going up from side to side. The first six sections: timber, scaffolds, greased chutes, winches and cages, rotten bolts (D-071). A miss falls down the shaft onto the route below.
- **Less help back up:** in Ashfall, Gold Pillars and Green Hollow some pits no longer have a way back up; a miss slides down a chute to an earlier part of the level. Deep Water has flumes that carry a miss back down. More to come in Glow Forest and Singing Crystals.
- **Rings:** letting go throws you exactly where the dots show; swaying rings carry you their way and add their speed to the throw; Up and Down move your grip a little along the chain.
- **Humming crystals** answer every swing of the pick, in the air too, and are now amber-gold forks, never confused with the lamp's violet crystal.
- **Deep Water:** the stuck notch at 1,382 m is now a flume that carries you back; the "impossible" sump at 1,400 m is wider, its ring higher and its window bigger.
- **Rock Bottom:** a 75 m walk in the dark out of the pool before the pylon; the stream into the pool redrawn as real water.
- **Lifts** drawn as real lifts in each level's material, with guides.
- **Opening:** lines stay up long enough to read, the bucket hangs from his belt, the cable end leaves him in the first second of the fall, the depth counter matches the game and ends at Rock Bottom.
- **Performance** toggle in the pause menu's corner: no backgrounds, no effects.

## 0.7.4 (18 Dec 2026): the swing, the opening's long break, Singing Crystals fixes, admin buttons

- **The swing is solid:** hanging from a ring, the body stops against walls and ceilings instead of passing through. Rings are easier to catch, also under water and rising out of it (D-068).
- **Big falls knock you down:** the miner tumbles limp, lands, lies a moment, pushes himself up (D-068).
- **The geyser:** hold S alone in water to wind up a spin, let go to shoot straight up; A and D steer (D-068).
- **The opening:** English names (Carter, Jess, Tom), a real hut door, the foreman on the snow, new heartglass crystals, and the long break: he mines on the way down, the danger comes one sign at a time, the crew shouts, he swings for the last crystal, the cable drops, the crystal cracks, he falls (D-067).
- **Singing Crystals:** a thinner lamp, prisms that turn the beam for a few seconds then fade back, a wide strike zone, magenta crystal that only a beam wakes, pink cracked crystal rings, crystals rooted to rock, no brown at the top.
- **Cave dressing:** drip spikes and shards hang from real rock or are not drawn, decorations stop at block edges, undersides drawn under open ledges, no wall over the Ashfall columns, the clay pick-catch dependable.
- **Admin strip** under the pause menu: jump to any level's pylon, replay the opening.
- Not re-recorded as one whole climb for this build (Ruben does the testing).

## 0.7.3 (18 Dec 2026): Deep Water complete, Singing Crystals begins, the opening redone

- **Deep Water is complete** (1,044 m to about 1,475 m, 99 rooms, every one proven by the recorded route). After the rain caverns come the drowned galleries:
  - **Dive to climb.** Hold Down to sink. The deeper you dive, the higher you breach when your head breaks the surface: about 2 m from a short dive, about 4 m from the deepest. A fall into water counts as a dive. Banks and walls are set just under what a deep dive can reach.
  - **Rings under water.** A red ring under the surface swings slow and heavy. Let go under water and the water throws you out higher than any breach.
  - **The Rising Column:** water standing in the air, flowing up, that carries you to its top.
  - The level is taller than planned (435 m, not 340 m), because the breaches climb fast. The levels above are a little shorter in metres to keep the climb at 5,000 m, and none is shorter in time (D-066).
- **Singing Crystals**, in violet: 91 of its 94 rooms, from 1,475 m to about 1,830 m (D-065). Its rooms are each proven from the start of their own section; the whole climb in one run was not re-recorded for this build (one crystal room, B07-S05-O02, failed in that long run and is still to fix).
  - **Clouded crystal** is solid only while your lamp is on it, and for half a second after the light leaves.
  - **Humming crystal:** strike it with the pick from close by and it rings and holds solid for 2.5 s.
  - **Beams and prisms:** light from a crack runs until rock stops it. Strike a prism to turn the beam. **Dark crystal** wakes only in a beam, never in your lamp.
- **The opening is redone scene by scene** (Ruben's notes):
  - **The hut:** a window, a coat on its hook, the radio, the table. Moreau gets out of bed and walks with weight. A close-up inside the helmet shows the son's drawing slid under the straps.
  - **The cab:** frost on the glass, the driver's hands on the wheel, heads that turn.
  - **The camp:** the crew at work, the hole breathing mist behind rope and pennants, sleds and fuel drums sliding past in front.
  - **The rim:** the cable drum, the certificate read aloud by Bram ("Lot K-7. Load tested. Passed."), and a look down the hole at cave mouths in every level's colour.
  - **The descent:** ice, then layered rock with quartz veins, the 1913 rope with its lantern, the survey stake, a frozen waterfall and old iron rungs.
  - **The fall:** every level's walls in that level's colours, with side passages glowing as you pass them.
- **Stuck hint** now says "Stuck? Hold R to respawn at the last checkpoint" (Ruben).
- **Wet rock in the moss walls** is drawn dark and slick, so it no longer reads as missing moss (Ruben, 579 m).
- **Level 6's early timing loosened:** one rain-cavern room (Quick Drops) had its run measured as two short windows when it is one long one; it is now measured whole.

## 0.7.2 (17 Dec 2026): Green Hollow at full length, and the plan in 15 levels

- **Green Hollow climbs now.** It used to end lower than it began (595 m to 593 m). It now climbs from 595 m to 814 m through fifteen rooms and 60 obstacles, every one proven by the recorded route:
  - **Towers of moss and wet rock:** chimneys you climb by kicking from wall to wall, with wet bands where a kick slips and ash bands that fall away; the Patchwork tower; the Hollow's Throat with sixteen metres of air under its worst kick.
  - **Steam:** the Steam Lift (step in as the breath starts), the Draught (holes in both walls), ropes that drop you into rising air.
  - **Ropes and chains:** the 1913 rope camp, then swings that teach where the pick bites and when to let go (front for high, back for low), rope pairs (let go of one, bite the next in the air), swings onto wet rock and onto column tops.
  - **The Hanging Garden:** a green void hung with ropes, and the first **breathing stair**: cracks in a wet stair breathe warm air on a slow beat. Jump in as a breath starts (about 150 ms to do it), ride it up, wait on the ledge for the next. Miss it and you drop into the crack; the next breath lifts you back to the ledge you left.
  - **The Moth Lantern:** courses in the dark where ash crusts will not wait for you and moss lets you stop and breathe: run, run, pause, run.
  - **The Root Cathedral (the exam):** red rings among the roots, a long swing down into the nave, a three-breath stair out of it on a tighter beat, and narrow landings at the end of ropes.
  - **Spores on the Air:** a rest where the first glowing spores drift past before the Glow Forest.
  - **No two rope rooms alike.** Green Hollow is complete, so the variety check now holds it, and it found rooms that were the same room with new numbers: four groups of rope rooms and three moss flues. Eight rooms changed: in the Root Cathedral the ring and the last rope pair land on the wet ribs the plan promised, and the one release that has to be right lands on a narrow root before a crust that will not wait; in the Moth Lantern a rope lands on a column top, a chain throws you straight into a long running gap, and the last rope pair lands higher on a narrower ledge; two swings land higher than before.
- **Falls cost more** as you climb (Ruben): the worst normal slip in Green Hollow is now 16 to 18 m, and the tallest rooms are stacked so a slip near the top costs the whole room.
- **Fifteen levels instead of eighteen** (Ruben, D-063). Same 5,000 m. Levels 6 to 15 are longer and packed: Deep Water (rain caverns, then the drowned sea), Singing Crystals, Ghost Mine (the old workings, then the iron engines), Pitch Black, Wild Wind, Strange Pull, Salt and Bone, Blue Ice (first frost, then the glacier), Breaking Point, White Storm.
- **A colour for every level**, blending up to the blizzard: ocean blue, violet, magenta, almost black, rose, lavender, pearl grey, ice blue, silver, white.
- **Timing gets tighter every level:** each level has a tightest window it may demand, from half a second at Rock Bottom to three frames at the Rim, with pauses between the timed parts.
- **Glow Forest is complete** (814 m to 1,044 m, 68 rooms, every one proven by the recorded route): bounce caps you never stand on (they throw you a fixed height, higher with Space held), spore clouds that drift you sideways in the air, speed stacked from bounce to bounce while you push, rings that sway on their own, the light-jelly that drifts and carries you, the Glow Maze, and the Canopy at the top.
- **Deep Water begins**, in ocean blue, with its own pylon of flowstone: the first 46 rooms of the rain caverns, up to about 1,232 m. Wet limestone that runs fast and will not let you stop, heavy drops that fall on a clock you can watch and shove you the way their stalactite leans, banks of clay you bite with the pickaxe to stop a fall, glossy ribs that throw a fast fall back (ricochets you can read), and lines of rings from one ring to the next with nothing under you. The rest of Deep Water (99 obstacles in all) comes next.
- **The opening can be skipped:** hold Space (or the controller's jump button) for 5 seconds. A small ring fills in the corner while you hold; nothing shows otherwise (Ruben, D-064).

## 0.7.1 (17 Dec 2026): fixes from Ruben's screenshots

- **Texts:** level 1 in French is now "Le Fond". The sign at 87 m says "Watch your step" / "Attention où tu mets les pieds" (it used to say you can't die).
- **437 m:** the background columns no longer stop at the floor line; they go on down into the pits and fade into the dark.
- **The flat band behind the miner** in the ring gallery (Gold Pillars) is now a beam of cut stone under the upper floor.
- **Hanging roots** at the start of Green Hollow hang from the real roof (the build measures it), each from a knot in the rock.
- **Warm-air mouths with no floor under them** are fed by an old iron steam pipe bolted to the nearest wall, never floating.
- **Spore wind** now reads at a glance: a soft edge where the air moves, streaks racing the way it pushes, and arrows on its edges.
- **Mushrooms:** every cap, stalk and jelly is drawn exactly on its hitbox, as a cap with gills (not a mossy slab with a dome on it). The Great Cap's stalk is a fibrous trunk, no longer a glowing beam.

## After 0.6.1, on the way to 0.7.0 (17 Dec 2026)

Decision D-060. Not in a build yet.

- **The pylon flyover.** Light a pylon for the first time and the miner stops, black bars close, and the level's number and name come up low on the left. The camera leaves him and runs the level ahead, wide and fast, from this pylon toward the next, stopping short of it so nothing is given away. It noses down into the dark, comes back above the pylon and lowers onto the miner as the picture returns. The name stays on screen the whole time. It plays once per pylon.
- **New level names,** two plain words each: Rock Bottom, Ashfall, Gold Pillars, Green Hollow, Glow Forest, Endless Rain, Deep Water, Singing Crystals, Ghost Mine, Iron Heart, Pitch Black, Wild Wind, Strange Pull, Salt and Bone, Frostbite, Blue Ice, Breaking Point, White Storm. In French: Le Fond du Trou, Sous la Cendre, Piliers d'Or, Le Creux Vert, La Forêt Lumineuse, Pluie sans Fin, Eaux Profondes, Cristaux Chantants, La Mine Fantôme, Cœur de Fer, Nuit Noire, Vent Fou, Force Étrange, Sel et Os, Grand Froid, Glace Bleue, Point de Rupture, Tempête Blanche.
- **Two new sounds** for the flyover: a low boom as the bars close, and moving air while the camera flies.
- **Builds are Windows only** from now on.
- The online part (accounts, banners, other players on the wall) is written into the project checklist so it is not forgotten. It is built after the 18 levels.

## Build 0.6.1: real water and a new start (17 Dec 2026)

Decision D-059. The first two of the final brief's "fix these first".

- **Water is real.** You fall into it and it stops you, with a splash as big as the fall. You float, swim left and right, dive with S, kick up with Space, and jump out at the surface. A dive first gives a higher jump out. Shallow water is waded and slows you. Water never hurts: no air meter, no drowning (falling is the only villain).
- **The start is rebuilt.** The steep slope is gone. The stream now runs out of a low dark mouth in the wall and falls four metres into a real pool. In the opening you slide out of the dark with the water, drop into the pool, go under, float on your back to the shallows, wake there and wade up the bank. Your gear lies on the bank, the Hearth pylon just past it.
- **The look of water:** darker with depth, light falling through it and moving on the bottom, a surface that never stops, rings where the stream lands and around you while you are in it, a swimming pose with kicking legs.
- **Sound:** splashes sized to the fall, a soft stroke under water.
- **The waterfall is redrawn** as a real fall: it drops steeply off the lip, a body of water with brighter threads running down it, a swell where it bends over, churned white water and thrown drops where it lands.
- **Fixed:** the glowing threads in the Hearth's back wall had flat kinks that looked like stray wires (one sat right behind the waterfall). They now run on smoothly.
- **The brief is in the project** (`docs/FINAL-BRIEF.md`) with a checklist of everything in it (`docs/PROGRESS.md`). Level names are short now (The Hearth, Ash, Columns, Moss ...) and the shaft is **the Sigh / le Soupir**.
- **Variety rule tightened:** something new every 5 minutes in each built level (checked by a tool).
- Not in this build yet: the "nothing floats" pass, the opening fall along the winding tunnel, level 5.

## Build 0.6.0: Level 4, Mossbed Hollows (17 Dec 2026)

Decision D-058.

- **A new level, 595 m to 810 m, green.** 67 obstacles in 15 stretches, all climbed by the recorded test run, bottom to top.
- **Kick off moss walls.** Jump into a mossy face and press jump again to kick away from it. A chimney of two moss walls is climbed by kicking from one to the other. No clinging, and never the same wall twice in a row. Wet rock in a wall gives no kick, so you have to read where the green is.
- **Wet rock.** Moss holds your feet; wet rock slides you on. The same jump stops in two different places.
- **Lean into the moss.** Hold the mouse button while falling beside moss and the pickaxe drags through it and slows you.
- **Long chains and old ropes.** The pickaxe bites them anywhere: low for a long, wide swing, high for a short one. Then the release: let go early for a short, low throw, at the front of the sway to fly high and far.
- **Places:** the Moss pylon in its cushion at the entrance, the Warm Spring Wall with its steaming falls, the Hollow's Throat, the old rope camp of 1913, the Hanging Garden, the Moth Lantern, the Root Cathedral, and the first glowing spores.
- **Sound:** the soft thump of a moss kick, the pick tearing through moss, old ropes creaking, warm water dripping somewhere in the dark.
- Fall budgets for the chimneys are a little higher than the first plan (5 to 10 m): a missed kick drops you back to the chimney floor.

## Build 0.5.2: the climb is 5 km (17 Dec 2026)

Decision D-057.

- **5,000 m instead of 4,050 m.** Every level is about a quarter taller and longer, about 20 hours in all.
- **40 new obstacles in levels 1 to 3**, so the extra height is climbed, not walked: dune runs, shelf stairs, gaps with islands, rubble across a gap, veins up a stair, stepping stones that fall away, the kiln's mouth, one more stack over the lava lake, see-saw ash shelves, glass ledges, a slow vent over glass, a second lift in the rising ash, a longer mirror slide, a longer song of organ pipes, a lift from a landing, rings at new lengths, and a longer finale chain before the Colonnade Launch.
- The pylons moved up with their levels (185 m and 385 m).

## Build 0.5.1: speed, pylons at the entrance, hold R, colours (17 Dec 2026)

Decisions D-055, D-056.

- **Faster on older PCs:** no more freezes when the next stretch of cave appears (worst frame from about 0.5 s to 0.015 s). Nothing looks different.
- **Pylons at the start of each level** (0 m, 152 m, 310 m).
- **Hold R:** a ring fills up, then you go back to the last pylon. A short hint teaches it at the first pylon and comes back if you look stuck.
- **Sliding only while holding S:** a crawl on the flat, a slow short slide on normal slopes, a real slide on glass.
- **Early ring misses are cheap:** a step beside each pad, so a miss is a short climb back.
- **New ring catch:** run off a high edge and catch the ring on the way down.
- **Fewer tips:** 15 repeated signs removed.
- **Colours:** the Cinder Terraces are now orange and the Basalt Colonnades gold. Every later level has its own colour, up to white at the top.

## Build 0.5.0: Biome 3, the Basalt Colonnades (17 Dec 2026)

Decisions D-053, D-054.

- **A third biome, 310 to 480 m:** 15 segments, 53 new obstacles, the Basalt pylon at 395 m, three set pieces (the Giant's Causeway, the First Ring, the Colonnade Launch) and the first moss at the end.
- **New things, one at a time:** landing on column tops, the stair rhythm (jump, jump, hop), columns that rise and sink slowly, a wave of columns to ride, fallen columns to slide down, then the red rings: hold the pickaxe on a ring, the swing runs by itself, let go to fly. Then where you let go decides where you land, rings to column tops, rings over crumbling ash, a ring onto a rising column, and one long launch over the great hall.
- **The Second Ring hall:** a tall hall where you swing leftward along a gallery and leave along the top.
- **Look:** slate-blue columns with bright edges, organ pipes, the causeway in the mist, a grand hall of pillars, light on the first ring, a dais under the pylon, falling ash, the moss in a crack. Stone grinding when columns move, a ring sound when you catch.
- **Fixed:** catching a ring from high up no longer freezes the miner for a second; the swing starts at once and settles.
- **Proof:** the recorded run climbs all three biomes to 480 m, through all 155 obstacles, every landing checked; 146 tests pass.
- **Not tested by a person:** all of biome 3 by hand, how the rings feel with a real mouse, a controller.

## Build 0.4.1: Ruben's notes on 0.4.0 (17 Dec 2026)

Decision D-052.

- **Black glass is slippery:** you slide on flat glass, standing on a glass slope slides you down, and walking up one is slow. Glass ledges are longer to leave room to stop.
- **Slides go less far** (top speed 12 m/s instead of 15).
- **Vents:** on is a tall bright column with sparks; one second before starting, the mouth flickers and hisses; off is a dark mouth with no column.
- **A tunnel back at 274 m:** from the ditch under the mirror wall, walk back up to the vent before it.
- **Fixed:** the invisible block next to the pylon after pressing R.
- **Arms:** elbows bend the natural way.
- **Opening:** the cable wires come out of the broken ends; new lines at the work site, no talk of pay, three workers in the background.
- **Proof:** the recorded run still climbs both biomes with every landing checked; 136 tests pass.
- **Not tested by a person:** the new glass feel, the vent warning in real time, a controller.

## Build 0.4.0: Biome 2, the Cinder Terraces (17 Dec 2026)

Decision D-051.

- **A second biome, 150 to 310 m:** 15 segments, 52 new obstacles, a checkpoint pylon at the Cinder Stone, three set pieces (the Ash Stair, Ember Breath with the great fumarole, the Obsidian Mirror).
- **Four new things, taught one at a time:** ash shelves that hold for a moment and then fall (they come back), narrow ledges of black glass to land and stop on, glass slopes to slide down for speed, and warm air vents that lift you while you hold jump. Some vents breathe on a rhythm: wait for the breath.
- **The Hearth blends into the Cinder Terraces** between 140 and 160 m: colours, light, backdrop, embers turning to falling ash.
- **Look:** vents glow, with heat and embers rising exactly as high as the air carries you; black glass is dark and glossy with one bright edge; the fumarole has a slag crater; the mirror wall shows a dim reflection of the miner.
- **Sound:** vent roar, the breath of a vent, boots on glass.
- **Name card** when you first climb into a new biome.
- **Proof:** the recorded run now climbs both biomes to 310 m, through all 102 obstacles, with every landing checked.
- **Not tested by a person:** all of biome 2 by hand, the vent timing as it feels, a controller.

## Build 0.3.2: controls, the chute, the cable (17 Dec 2026)

Decisions D-048 to D-050.

- **Controls screen:** keyboard, mouse and controller side by side, every binding changeable, no two actions on one button. Menus now work with a controller (A confirms, B goes back).
- **Controller:** one job per button. A jump, B pickaxe, Y pylon, LB look, Back fly, Start menu, left stick move, right stick aim.
- **Arrival:** the miner slides in from off screen down a hidden water chute and drops into the pool. The shaft above fades to black, even when looking around.
- **Falling:** arms wheel and legs kick in every fall, in the opening and in play.
- **Opening, work site:** the snow truck drives up and parks short of the camp; the cable drum (lot K-7) has a wrong-coloured strand; the boss waves it off. The gate opens, the miner clips on and is lowered.
- **Opening, the break:** close-ups of the steel cable. The red strand snaps at the first strike, the rest part at the third.
- **Ore:** short faceted gems with light inside, no flat glow disc.
- **Fixes from Ruben's screenshots:** the truck no longer drives into the tower, the miner no longer walks through the gangway rail, the ore glow is soft, the miner no longer pops out of the ceiling.
- **"Lou" is now "son".**
- **Video:** the whole opening and the wake-up, recorded from the game (`/mnt/project-files/videos/`).
- **Tests:** 121 pass (new: controller-only menus, one job per button, rebinding, saved bindings).
- **Not tested by a person:** a real controller (the workspace has none), the new sounds, the opening in real time on Windows.

## Build 0.3.1: Ruben's notes on 0.3.0 (16 Dec 2026)

Decisions D-045 to D-047.

- **Landing:** a stream of water and a pool. The miner drops out of the stream, the screen pulses red and black, and three clicks in time with the heartbeat wake them. They stand, walk to the helmet, the boots and the pickaxe, and pick each up. Dizziness fades over the first 45 seconds.
- **Opening:** a new scene inside the snow truck, a look down the hole ("4,050 metres down"), a slower descent with a winch slip, creaks and a flickering lamp, longer pauses between the strikes, a held breath after the snap. The helmet, the pickaxe and the boots are torn off during the fall. About 110 seconds now.
- **Miner:** never walks backwards, never holds the pickaxe behind the head, turns toward a strike.
- **Textures:** the back wall no longer cuts off in bands or at chunk seams. Pebbles and ash drifts no longer hang off ledge edges. Ore is bright from any side.
- **Level:** the first rubble cannot be jumped over any more. A real wall stands behind the landing.
- **Return to pylon (R):** only once a pylon is lit, then every 15 seconds, with a small indicator.
- **Controller:** sticks, A jump, B or X pickaxe, right stick aim, Y pylon, Start menu.
- **Sound:** a volume slider, starting at 50%. New heartbeat and splash sounds.
- **Texts:** hints rewritten in plainer words ("Jump on the small rock, then up").
- **Tests:** 114 pass (new: return rules, controller bindings, waking without gear).
- **Not tested by a person:** a real controller, how the new sounds sound, the timing feel of the heartbeat clicks, the full opening in real time on Windows.

## Build 0.3.0: the quality rebuild (16 Dec 2026)

Everything Ruben listed after playing 0.2.0 (D-040 to D-044).

- **Opening:** rebuilt as a real cutscene. It plays by itself, cannot be skipped, has eight short lines with mumbled voices, the miner at the right size, and the big ore right beside the cable. Waking up at the bottom happens in the real cave.
- **Rock:** one renderer for all rock, with lit tops, dark undersides and no texture spilling past its shape. Grain on the back walls. Stalactites, pebbles and ash drifts.
- **Miner:** redrawn with jointed arms and legs, both hands on the pickaxe, feet that follow slopes, straight legs when standing.
- **Vanishing things:** crumbling ledges and broken rubble fall apart and fade. A ledge fades back in, and never over the miner (the bug that sealed Ruben into a pit; now a test).
- **Sound:** steps, jump, landing, pickaxe, rubble, ore, checkpoint, recall, menus, cave and lava ambience. No music yet.
- **Interface:** real fonts, a title menu, a pause menu on Esc with the controls, an ore counter, a height readout, key-cap hints.
- **Recall:** R is now a short beam of light instead of an instant jump.
- **Flying:** Right Shift, for everyone, for now.
- **Texts:** every hint and name shortened, in English and French.
- **Saving:** the last checkpoint is remembered on this computer. The title shows Continue.
- **Crash hunt:** 60,000 frames of automated random play without a crash. Esc used to close the game at once, which may be what looked like a crash.
- **Not tested by a person:** how the sounds actually sound (I cannot hear), the feel of the recall beam and of flying, and the full cutscene in real time on Windows.

## Build 0.2.0: the real game begins (16 Dec 2026)

**Built:**
- A title screen. Then the opening cinematic (first draft), then the climb, in one flow with fades.
- Biome 1, The Hearth, as real content: 150 m of one tunnel from the warm ash bed to the cooling air, 14 sections and 50 registered obstacles, the Hearth stone checkpoint, and three set pieces:
  - the fallen bucket (picking it up gives you the pickaxe);
  - the crust that gives way (the gentle drop);
  - the Ember Lake vista, where the camera opens out over lava.
- The Kiln, a three-floor room where you climb back leftward.
- Loose rubble that the pickaxe breaks, so the pick has a job from the start (D-039).
- Bilingual signs that teach each idea where it first appears.
- A quiet in-game HUD (ember-quartz count, key line that fades) and a card at the end of the build.

**Proven automatically (105 tests):**
- One recorded run climbs the whole biome from the ash bed to the top, passing through every one of the 50 obstacles, and replays bit for bit.
- Every obstacle is unique (layout hash), within its section's fall budget, and only uses ideas taught before it.
- Rubble blocks until broken, stays broken through a recall, and comes back only on a full restart.

**Not tested yet:**
- How it feels to a first-time player, and how long the biome takes them.
- Frame time on a real PC.
- Music and sound (none yet).
- The opening's pacing in your hands.

## The swing, rebuilt for the mouse (16 Dec 2026)

**Built:** hold the left mouse button with the pickaxe aimed at a ring (or right by a chain) and it catches; the swing runs by itself and keys do nothing; let go of the button and you are flung forward and up, higher if you let go at the front of the sway. Rock in the arc turns the swing round instead of trapping you. In the air, lips up to 30 cm are stepped onto instead of snagged.

**Proven automatically (97 tests):** every sway reaches the same height for 12 seconds; keys change nothing while hanging; letting go at any of 220 moments of a sway always flings forward and upward; a wall in the arc never sticks the swing; the dotted hint is exact; a lip 20 cm up is stepped onto, 60 cm up is a wall.

**Not tested yet:** how it feels in your hand.

## Phase 1, milestone 1.8: one continuous world (16 Dec 2026)

**Built:** the world is now one continuous 4,050 m column, cut into 32 m pieces that are drawn as the camera nears them and freed behind it, with no loading and no seams. A floating origin keeps the numbers small at any height. A full-height test shaft holds all 18 biome beacons at their real checkpoint heights.

**Proven automatically (98 tests):** a scripted climber goes from the bottom to the top (4,046.7 m, about two hours of game time) through every beacon room; the top stretch replays bit for bit; at every height the drawn rock sits on the collision shape to a hundredth of a pixel; the miner is always on screen through every origin shift; never more than 5 pieces drawn at once.

**Not tested yet:** frame time on a real Windows PC while pieces are drawn (each piece is built in one frame).

## Phase 1, milestone 1.5: the camera (16 Dec 2026)

**Built:** a smooth spring camera that shows more above you while climbing and leads you down in a fall, looks ahead while running, widens with speed, gives a small kick on ricochets and big landings, glides after a recall, and lets you look around with Left Alt and the mouse. Every effect has a 0 to 1 setting for the options menu.

**Proven automatically (94 tests):** no camera lurch at 30, 60 or 144 frames per second over the whole recorded run; the miner always well inside the view; the simulation identical with every effect on or off; kicks small and short.

**Not tested yet:** how it feels in the hand.

## Phase 1, milestone 1.4: materials and falls (16 Dec 2026)

**Built**
- Seven materials (basalt, ash, wet rock, moss, ice, metal, crumbling ash) with their own grip, stopping, speed, softness and look.
- Falls: walls stop, deflect or ricochet you by speed and material; big landings stagger unless absorbed; the pickaxe scrapes soft walls; crumbling ledges tremble, fall and grow back.
- The test shaft's slide-jump landing is now a soft ash bed.

**Proven automatically (88 tests)**
- 2,000 seeded random falls: never more than 3 ricochets, never higher than the start, none from short drops, none from slow contacts.
- Jumps into walls never bounce; moss never throws you; scraping never lifts you; copies stepped ahead never disturb crumbling ledges.

**Not tested yet**
- How a ricochet feels and reads on screen: it needs the camera work (1.5) and real fall shafts (biome 1).

## Smooth hook, checkpoint beacons, three looks (16 Dec 2026), build 0.1.4

**You can play:** the same test shaft. Jump into the chain or the red ring and the pickaxe hooks it by itself, no click. The swing is slower and rounder, settles when left alone, and Space pushes off a little. The three rest points are now tall beacons that ignite when you reach them. Keys 1, 2 and 3 switch between three looks for the whole game.

**Changed because Ruben said so**
- Hooking without clicking, a soft catch, a calmer swing, a push-off on release, the body easing into the chain (D-031).
- Checkpoints are monuments, one design for each of the 18 biomes (D-032).

**Built**
- Three art directions (D-033): a new depth-layered backdrop and rock renderer. The rock rim, cap and sides are drawn only where they face open air.
- A gallery scene that shows all 18 beacons for review.

**Proven automatically (78 tests)**
- Grabs without a click in reach; standing under a chain or holding S never grabs; rock blocks it; the same chain is never re-grabbed until you land.
- A fast catch never whips over the top; a straight drop is a still catch; energy never grows without pumping.
- The recorded run climbs the shaft with the new rules (15.0 s), bit-identical at any frame rate.

**Not tested yet**
- How it feels: Ruben's call. The beacon's ignition was checked in still pictures only.

## Ruben's first feedback applied (16 Dec 2026), build 0.1.3

**You can play:** a rebuilt test shaft with no wall climbing at all. You get up by jumping from step to step, then by a hanging chain: jump toward it, aim at it, click, and the pickaxe grips it; W climbs, A and D swing, Space lets go. After that come the slide jump and the red ring crossing. Three small stones light as you pass and R returns to the last one.

**Changed because Ruben said so**
- Jump is less floaty: same height, shorter hang, faster fall (D-030).
- The wall pull-up is gone for good. Rock is never climbed; the only climb is the pickaxe on a ring, chain or rope (D-029).
- Chains can be gripped anywhere along their length, not only at the ring.
- The whole 18-biome plan was rewritten to this rule: "Ledge mantle" became "Shelf jumping", wall clinging became a plain wall-jump, ropes need the pickaxe.

**Proven automatically (74 tests)**
- Holding W against a wall or under an edge does nothing.
- The pickaxe grips a chain at any height; aimed away from it, it does not.
- The recorded run climbs the new shaft from the floor to the top (15.7 seconds) and is bit-identical at any frame rate.

**Not tested yet**
- Whether the jump now feels right, and whether the chain climb and the hook feel fair: Ruben's call.
- Veins still only fill the bucket. Their purpose (unlocks and story pieces) arrives with the real game.

## Phase 1, milestone 1.3: the hook (16 Dec 2026), build 0.1.2

**You can play:** the test shaft now continues past the old top. A red ring hangs under a rock shelf over a gap no jump can cross. Jump toward it, aim at it, click: the pickaxe catches the ring and you swing. A and D pump the swing, W and S climb and descend the chain, Space lets go. Faint dots show where you would fly if you let go now. Two small rest stones light up as you pass; R returns to the last one lit, so a fall never sends you back to the very start.

**Built**
- Hook rings in the exact simulation: a catch window (a click slightly early still catches), the catch turns your speed into the swing, a chain that pulls but never pushes, pumping with a limit so it cannot carry you over the ring, climbing between 0.9 m and the chain's length, release with all speed kept.
- The release hint runs the real simulation on a copy, so it is exact and stops where you would touch rock.
- The ring is always the same red ring with a short hanging chain, drawn unlit so it reads in any light. The miner's body lines up with the chain while hanging.

**Proven automatically (75 tests)**
- Catch: in reach and aimed catches; aimed away, out of reach or behind rock does not.
- Swing energy never grows without pumping over 20 seconds; the chain never stretches; each peak is no higher than the last. Pumping in rhythm widens the swing, pushing against it slows it.
- The real flight after letting go equals the predicted arc to the last bit.
- The recorded run now climbs the shaft and crosses on the hook (14.7 seconds), still bit-identical at any frame rate.

**Not tested yet**
- "Did the hook feel fair?" is Ruben's call: the catch size, the swing speed, the pump strength and the launch are first guesses.
- Hooks that move, crumble or shrink are later waves (biome 5 on).

## Phase 1, milestone 1.2: arms and pickaxe (16 Dec 2026), build 0.1.1

**You can play:** the same test shaft, now with seven glowing heartglass veins. Aim with the mouse, left click to swing; a vein takes 2 or 3 hits, then breaks and fills the bucket (counter at the top left). Veins glow warmer as you come near and go dark once mined, as in the story. Striking bare rock throws sparks. Mining is never needed to climb.

**Built**
- Both hands hold the pickaxe and ease toward the cursor; standing still, the miner turns to face it. The swing winds up, cuts through the aim line at the moment of impact and follows through.
- The strike is part of the exact simulation: it lands along the aimed line from the shoulder, 1.3 m reach, stopped by rock in the way.
- Aim angles use a direction table built from plain arithmetic, so an aimed action gives the same result on Windows, Mac and Linux. Hooks will use the same table.

**Proven automatically (62 tests)**
- A vein in reach is struck, one aimed away or out of reach or behind rock is not; the right number of hits breaks it; the strike lands at the set moment of the swing.
- Mining never changes where the miner moves. The aim is stored in replays: the same keys with a different aim give a different result, and a saved replay reproduces the full state.
- Two recorded runs (the climb and a mining run) are fingerprinted; any accidental change to movement or mining fails the build.

**Not tested yet**
- Whether the arms "feel alive" and the swing feels good: Ruben's call. No sound yet (1.10).

## Phase 1, milestone 1.1: first playable (16 Dec 2026), build 0.1.0 "movement test"

**You can play:** a small test shaft, about 12 m tall, with one station per basic move: run, jump and short hop, two gaps, pulling yourself up a wall, a higher wall, a slope to slide down and a slide jump, then a last climb. Hints appear near each station, in English or French, and show the keys as printed on your own keyboard. Falling never ends anything: you land lower and climb again. R returns to the start.

**Built**
- The miner's movement as its own exact simulation, 120 steps per second, separate from the picture: run with momentum, jump with variable height, coyote time, jump buffer, corner correction, mantle, slopes, sliding with momentum, kerbs, walls that can never be skipped through at any speed.
- All feel values in one file (`game/data/feel.tres`).
- A miner drawn in code with a mouse-aimed arm and a pickaxe swing (the swing does not hit anything yet: that is 1.2), a lamp light, dust on jumps and landings, a simple follow camera.
- Input recording format and a tool that turns a short script into a recorded run.

**Proven automatically (49 tests)**
- Every feel number: top speed and the time to reach it, stopping time, jump height and time to the top, short hop height, jump lengths, terminal fall speed, the exact coyote and buffer windows, corner correction limit, mantle reach, slope walking, slide speed.
- A recorded run climbs the whole shaft in 12.6 seconds, so the course is possible.
- That run gives the same positions to the last bit 100 times in a row, at 17, 30, 60, 144 and 240 frames per second, and with stuttering frames.

**Not tested yet**
- How it feels. Only Ruben can judge that; the numbers are first guesses from `GDD.md`.
- The Windows file on a real PC, the mouse aim with a real mouse, AZERTY key labels on a real French keyboard, a gamepad (not supported yet).
- The camera is a simple follow; look-ahead, scout look and fall effects are milestone 1.5. Sound is 1.10. The look is a test look; three art options come in 1.6.

## Phase 0: setup and plan (16 Dec 2026), build 0.0.1 "build check"

**You can run:** a single-screen "build check" for Windows (also Mac and Linux, untested on real machines). It shows the title, a cave drawn in code, a hook ring, and a lamp light that follows the mouse, in English or French. It proves the whole chain from code to a file on your PC, and that your PC handles the lighting. It is not the game.

**Set up**
- The `mine-climb` repository, with the brief split into a short rulebook (`CLAUDE.md`) and the unchanged full text (`docs/DESIGN-BIBLE.md`).
- A Godot 4.7.2 project (`game/`) with English and French text, the world scale (1 m = 80 px), and 8 automated tests.
- Build scripts that produce a single-file Windows `.exe` plus Mac and Linux builds, and GitHub workflows that run every check on every change and publish a download when a version is tagged.
- A way for me to take real screenshots of the game in the cloud and look at them.

**Planned (all in `docs/`)**
- The world: 4,050 m, 18 biomes, 15.75 hours expected before falls, 1,073 obstacles, budgets for how much a fall may cost everywhere (`GDD.md`, `BIOMES.md`).
- The curriculum: 83 skills and mechanics, each taught safely, then tested, twisted and examined, and brought back later (`CURRICULUM.md`).
- All 306 segments of the climb, each with one idea, including 56 one-off set pieces: the 30 from the brief and 26 new ones (`SEGMENTS.md`).
- The story: spine, cast, timeline, the opening and ending, every radio line, and all 126 collectibles (`LORE.md`), waiting for approval.
- The music plan with three production options and a recommendation (`MUSIC.md`), waiting for a decision.
- Data formats, milestones with acceptance tests, decisions and their reasons.

**Checked automatically on every change**
- No secrets in the repository. English and French always match.
- The plan obeys the brief: nothing is used before it is taught; every mechanic is taught, tested, twisted and examined and returns later; no more than 3 similar segments in a row; never 10 minutes without something new; 3 or more set pieces per biome; one checkpoint per biome; fall costs within budget; one continuous chain from the landing to the Rim.
- The validators themselves are tested (21 self-tests prove each rule fires when broken).

**Not tested yet**
- The Mac build on a real Mac. The Windows build on a real PC (Ruben's first job).
- A public GitHub Release. The workspace may not create one; Ruben can start it with a button when a build is worth publishing (D-018).
