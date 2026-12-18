"""Authored catalogue: every skill, physics rule and mechanic the game teaches,
the obstacle modifiers, and the mechanic families used by the variety rules.

Edit here, then run `python3 tools/build_plan.py`. Never edit generated files.

Item kinds
  move / concept / optional / technique : must be taught before use, then reused
  mechanic / hook / physics             : must also be tested, twisted and examined
"""

# (id, kind, family, biome taught, name, one-line description)
ITEMS = [
    # B01 The Hearth
    ("run_momentum", "move", "jump", 1, "Run and momentum", "A/D with acceleration and deceleration curves; a running start carries you farther, the same way every time."),
    ("ledge_hop", "move", "ledge", 1, "Shelf jumping", "Rock is never climbed: a shelf is reached by jumping, so it must be lower than the jump."),
    ("run_gap", "move", "jump", 1, "Running jump", "Space at speed: the learnable, repeatable arc the whole game is built on."),
    ("aim_pick", "move", "tool", 1, "Mouse-aimed pickaxe", "Hands and pickaxe always point at the cursor; left click swings."),
    ("short_hop", "move", "jump", 1, "Short hop", "Tap Space for a low hop, hold for full height."),
    ("safe_fall", "concept", "fall", 1, "Falling is not dying", "A fall costs height and time, nothing else. Catch ledges keep early mistakes to seconds."),
    # B02 Cinder Terraces
    ("crumble_ledge", "mechanic", "crumble", 2, "Crumbling ledges", "Ash shelves sag, then drop a beat after you land: commit or leave."),
    ("edge_landing", "move", "jump", 2, "Edge-landing precision", "Land on narrow lips and corners; corner correction is generous but honest."),
    ("slope_slide", "move", "slide", 2, "Slope slide", "Hold S on a slope to slide and carry the speed into a jump."),
    ("ember_updraft", "mechanic", "lift", 2, "Ember updrafts", "Small warm vents lengthen a held jump."),
    # B03 Basalt Colonnades
    ("column_steps", "mechanic", "jump", 3, "Precise stepping", "Hexagonal column tops: small, exact platforms at exact heights."),
    ("stair_rhythm", "move", "jump", 3, "Slope and stair rhythm", "Runs of steps and slopes taken in a steady cadence."),
    ("moving_platform", "mechanic", "machine", 3, "Moving platforms", "Slow rising and sinking columns; later lifts, plates and drums."),
    ("hook_static", "hook", "hook", 3, "Hook basics", "Aim at the red ring, click to throw the pick, hang."),
    ("release_launch", "hook", "hook", 3, "Release launch", "Let go of the mouse button: the swing flings you the way it is going, never straight down."),
    # B04 Mossbed Hollows
    ("slick_rock", "physics", "slide", 4, "Grip versus slick", "Moss grips, bare wet rock slides. Same jump, different stop."),
    ("moss_wall", "move", "climb", 4, "Wall-jump", "Jump into a soft wall and kick off it at once. There is no clinging."),
    ("scrape", "move", "fall", 4, "Wall scrape", "Lean into a soft wall while falling to shed speed."),
    ("chain_grip", "hook", "climb", 4, "Chain and rope grip", "Catch a hanging chain or rope at any height with the pickaxe: where it bites sets how long and wide the swing is. Never with bare hands."),
    ("swing_timing", "hook", "hook", 4, "Swing timing", "The swing runs by itself; let go at the front for a high fling, at the back for a low, long one."),
    # B05 Fungal Gardens
    ("bounce_cap", "mechanic", "bounce", 5, "Bounce caps", "Fungal caps throw you up; hold Space for height, chain them for distance."),
    ("spore_drift", "mechanic", "gust", 5, "Spore drift", "Slow clouds push you sideways in the air; steer against them."),
    ("momentum_stack", "technique", "jump", 5, "Momentum stacking", "Carry speed through consecutive jumps and bounces. Optional here."),
    ("hook_moving", "hook", "hook", 5, "Moving hooks", "Rings that sway: throw where the ring will be."),
    # B06 Singing Crystals
    ("lamp_platform", "mechanic", "light", 6, "Lamp-triggered platforms", "Crystal turns solid while your lamp light touches it."),
    ("resonance_note", "mechanic", "timing", 6, "Resonance platforms", "Strike a crystal: its platform holds while the note sustains."),
    ("beam_redirect", "mechanic", "light", 6, "Redirecting light beams", "Strike a prism to turn a beam onto a dormant platform."),
    ("hook_shatter", "hook", "hook", 6, "Shatter hooks", "Crystal rings that break after a single use."),
    # B07 Deep Water: rain caverns
    ("wet_slick", "physics", "slide", 7, "Wet limestone", "Slick stone keeps your speed. Stop early or use it."),
    ("drip_timing", "mechanic", "timing", 7, "Telegraphed drips", "A heavy drop gathers, falls and shoves you down a step."),
    ("pick_catch", "move", "fall", 7, "Pick-catch", "Stick the pick into soft rock mid-fall to arrest it, at a cost."),
    ("ricochet_read", "concept", "fall", 7, "Reading ricochet walls", "Glossy hard ribs bounce a fast fall; matte soft banks absorb it."),
    ("swing_transfer", "hook", "hook", 7, "Swing-to-swing transfers", "Release from one ring into reach of the next."),
    # B07 Deep Water: the drowned galleries
    ("swim", "move", "water", 7, "Swimming and buoyancy", "Water carries you; you always float up."),
    ("dive_breach", "move", "water", 7, "Dive and breach", "Dive deep, rise fast, leap out higher than a jump."),
    ("current_ride", "mechanic", "water", 7, "Current riding", "Currents carry you; leave them at the right moment."),
    ("hook_underwater", "hook", "hook", 7, "Underwater hooks", "A slow pendulum below the surface, a strong launch out of it."),
    # B08 Ghost Mine: the old workings
    ("timber_collapse", "mechanic", "crumble", 8, "Collapsing timber", "Old scaffold creaks, then falls: commit jumps."),
    ("winch_counterweight", "mechanic", "machine", 8, "Winches and counterweights", "Strike a lever; the platform rises as the weight falls."),
    ("cart_ride", "mechanic", "machine", 8, "Cart riding", "Ride rail carts; jump-switches change the track."),
    ("hook_crumbling", "hook", "hook", 8, "Crumbling hooks", "Ring bolts that pull out seconds after they take your weight."),
    # B08 Ghost Mine: the iron engines
    ("rhythm_gate", "mechanic", "timing", 8, "Rhythm timing", "Stampers and shutters on a strict beat. They push, never crush."),
    ("conveyor", "mechanic", "machine", 8, "Conveyor momentum", "Belts add or steal speed; jump with them or against them."),
    ("piston_launch", "mechanic", "bounce", 8, "Piston launches", "Step on at the bottom of the stroke and be thrown."),
    ("bounce_buffer", "technique", "bounce", 8, "Bounce buffering", "Press just before contact for the strongest launch. Optional here."),
    ("hook_gear", "hook", "hook", 8, "Hooks on gears", "Rings riding the rims of great slow wheels."),
    # B09 Pitch Black
    ("light_thread", "mechanic", "guide", 9, "Light threads", "Heartglass threads brighten near you and show where the climb goes."),
    ("sonar_ping", "mechanic", "sound", 9, "Sonar ping", "Right click sends a pulse; the terrain's outline glows for a moment."),
    ("lamp_dim", "mechanic", "light", 9, "Lamp-dim navigation", "In the thickest dark the lamp gutters to a small glow. It never goes out."),
    ("hook_chime", "hook", "hook", 9, "Chime-cued hooks", "Hidden rings chime as your aim sweeps past them."),
    # B10 Wild Wind
    ("gust_read", "mechanic", "gust", 10, "Gust reading", "Dust streaks announce a side gust a beat before it pushes."),
    ("updraft_glide", "move", "lift", 10, "Updraft gliding", "Hold Space in a strong updraft to glide and rise."),
    ("downdraft", "mechanic", "gust", 10, "Downdraft counters", "Heavy air shortens jumps: jump early, stay near walls."),
    ("hook_wind", "hook", "hook", 10, "Wind-pushed hooks", "Rings that lean with the gusts."),
    ("hook_cancel", "technique", "hook", 10, "Hook-cancel", "Release and re-hook in one motion. Optional here, required near the top."),
    # B10 Wild Wind: iron and aurora (was Strange Pull, D-070)
    ("polarity_flip", "mechanic", "magnet", 10, "Polarity flip", "Right click flips your pick's polarity: blue pulls, violet pushes."),
    ("curved_arc", "physics", "magnet", 10, "Curved trajectories", "Fields bend your jump. Aim wide and let it bring you in."),
    ("hook_magnetic", "hook", "hook", 10, "Magnetic hooks", "Matched polarity draws the pick in from farther; opposed, it refuses."),
    ("hook_aim_around", "hook", "hook", 10, "Aiming around obstacles", "Rings behind outcrops: find the angle, or bend the throw."),
    # B11 Blue Ice: salt and rime (was Salt and Bone, D-070)
    ("brittle_platform", "mechanic", "crumble", 11, "Brittle platforms", "Salt crust breaks under a hard landing and holds under a soft one."),
    ("soft_landing", "move", "fall", 9, "Soft landing", "Tap S just before impact to absorb it."),
    ("hook_weight", "hook", "hook", 11, "Weight-limited hooks", "Salt rings hold for a breath: one or two sways, then let go."),
    ("double_release", "technique", "hook", 11, "Double-release", "Let go and re-hook the same ring on the back-swing for extra height. Optional here."),
    # B11 Blue Ice: first frost
    ("grip_patch", "physics", "slide", 11, "Grip loss and regain", "Black ice takes your grip; bare rock gives it back."),
    ("frost_spread", "mechanic", "timing", 11, "Keep-moving frost", "Frost creeps over whatever you stand on. Once it is white, it is ice."),
    ("tight_window", "mechanic", "timing", 11, "Tight timing windows", "Warm vents open brief safe moments."),
    ("hook_shrinking", "hook", "hook", 11, "Shrinking hooks", "Rime closes the ring. Hit it early."),
    ("release_timing", "hook", "hook", 11, "Release-timing launches", "Only one moment of the swing clears the gap, and nothing draws the arc for you."),
    # B11 Blue Ice: the glacier
    ("ice_slide", "physics", "slide", 11, "Ice sliding", "On blue ice you keep all your speed."),
    ("ice_bank", "physics", "slide", 11, "Banked ice", "Curved ice carries speed up and around."),
    ("icicle_fall", "mechanic", "timing", 11, "Icicle timing", "Icicles shiver, then drop, and knock you down a step."),
    ("pick_ice_wall", "mechanic", "climb", 11, "Pick-in-ice climbing", "Swing the pick into ice walls to climb while a grip meter drains."),
    # B12 White Storm: the breaking ice (was Breaking Point, D-070)
    ("moving_plate", "mechanic", "machine", 12, "Moving ice plates", "House-sized plates drift and grind. Ride them, step off in time."),
    ("snow_slide", "physics", "slide", 12, "Snow slides", "Loose snow carries you down unless you run and jump clear."),
    ("hook_plate", "hook", "hook", 12, "Hooks on moving plates", "Rings that travel with the ice."),
    ("hook_relay", "hook", "hook", 12, "Multi-hook relays", "Three, five, seven rings with no ground between."),
    ("avalanche_run", "mechanic", "chase", 12, "Avalanche running", "Snow pours past as you climb through it. It shoves you back, it never buries you."),
    # B12 White Storm: the storm
    ("whiteout_vis", "mechanic", "guide", 12, "Whiteout visibility", "The world shrinks to the lamp zone and silhouettes. Hooks and hazards stay self-lit."),
    ("guide_pole", "mechanic", "guide", 12, "Guide poles", "Poles that chime and glow mark the single way on."),
    ("storm_gust", "mechanic", "gust", 12, "Storm gusts", "The roar and the streaks come first, then the shove."),
    ("hook_gauntlet", "hook", "hook", 12, "Hook gauntlets", "Long mixed runs of every ring type under gusts."),
    ("frame_chain", "technique", "jump", 12, "Expert chains", "Cancel, double-release and buffer strung together without ground."),
]

FULL_CHAIN_KINDS = {"mechanic", "hook", "physics"}

# Mechanic families, for the "no more than 3 in a row" variety rule.
FAMILIES = {
    "jump": "Jumps and footwork",
    "ledge": "Ledges and shelves",
    "tool": "The pickaxe",
    "fall": "Falling well",
    "crumble": "Things that give way",
    "gust": "Winds that push",
    "lift": "Air that carries",
    "slide": "Grip and sliding",
    "hook": "Hooks and swings",
    "climb": "Climbing",
    "bounce": "Bounces and launches",
    "timing": "Timing and rhythm",
    "water": "Water",
    "light": "Lamp and beams",
    "sound": "Sound",
    "guide": "Guiding lights",
    "machine": "Moving structures",
    "magnet": "Magnetism",
    "chase": "Chases",
    "rest": "Rest and story",
}

# Obstacle modifiers (bible section 6). Base mechanic x modifiers = obstacle set-up.
MODIFIERS = {
    "wide": "Wider or longer than the taught version",
    "narrow": "Smaller landing or hit area",
    "fast": "Faster cycle or movement",
    "slow": "Slower, longer commitment",
    "offset": "Timing offset between two elements",
    "chain": "Two or more in a row without a rest",
    "mirror": "Mirrored direction (leftward where it was rightward)",
    "dark": "Lit only by the lamp zone and self-lit cues",
    "wind": "A telegraphed gust is part of the set-up",
    "moving": "The target or the footing moves",
    "crumble": "The footing or anchor gives way after use",
    "rhythm": "Locked to a repeating beat",
    "combo": "Combines two mechanics taught earlier",
    "blind_start": "The start is cramped or low; the goal is still visible",
    "high": "Gains more height than the taught version",
    "low": "Under a low ceiling",
    "drop_in": "Caught on the way down, running off a high edge without a jump",
}

# Planning weights per segment purpose: share of the biome's time, height and
# obstacle budget, and position on the difficulty sawtooth.
PURPOSES = {
    #          time  height  obstacles  difficulty offset
    "teach":  (0.80, 0.85, 3, -4),
    "test":   (1.00, 1.00, 4, 0),
    "twist":  (1.15, 1.05, 4, 3),
    "exam":   (1.50, 1.30, 5, 7),
    "set":    (1.30, 1.25, 5, 2),
    "rest":   (0.45, 0.55, 1, -8),
}
