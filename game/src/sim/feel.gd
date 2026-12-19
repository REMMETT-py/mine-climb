class_name Feel
extends Resource
## Every movement feel value in one place (bible section 4, GDD section 3).
## The game loads res://data/feel.tres; tuning means changing numbers there.
## Distances in metres, times in seconds, speeds in metres per second.

@export_group("Body")
@export var half_width: float = 0.28
@export var height: float = 1.6

@export_group("Running")
@export var run_speed: float = 6.5
@export var ground_accel_time: float = 0.22   ## standstill to top speed
@export var ground_decel_time: float = 0.16   ## top speed to standstill
@export var overspeed_decel: float = 10.0     ## how fast speed above top speed bleeds off on the ground
@export var step_up: float = 0.15             ## kerbs this low are walked over

@export_group("Air")
@export var air_control: float = 0.65         ## share of ground acceleration available in the air
@export var air_idle_decel: float = 6.0       ## slowing down in the air with no key held
@export var air_overspeed_decel: float = 1.5  ## momentum above top speed fades slowly in the air
@export var terminal_speed: float = 26.0

@export_group("Jump")
@export var jump_height: float = 2.3
@export var jump_apex_time: float = 0.36
@export var short_hop_height: float = 0.9
@export var fall_gravity_factor: float = 1.6
@export var coyote_time: float = 0.10
@export var jump_buffer_time: float = 0.12
@export var corner_correction: float = 0.25
@export var air_lip: float = 0.3              ## in the air, a ledge whose top is this close above the feet is stepped onto instead of bumped (no snagging on lips)

@export_group("Slopes and sliding")
@export var max_walk_slope: float = 1.2       ## rise over run; steeper always slides
@export var slide_gravity: float = 22.0
@export var slide_friction: float = 2.5
@export var slide_max_speed: float = 12.0
@export var flat_slide_decel: float = 5.0
@export var flat_slide_min_speed: float = 2.0
@export var slide_friction_rough: float = 9.0   ## a slide on ordinary rock slows fast (Ruben: "barely slide")
@export var slide_max_rough: float = 2.5        ## and never gets faster than this on its own
@export var crawl_speed: float = 1.6            ## holding S on the flat: a crawl
@export var crawl_accel: float = 14.0
@export var slick_slip: float = 0.5            ## a slope whose material slips below this gives no footing
@export var slick_uphill: float = 0.35         ## uphill speed on the slickest slope, as a share of running
@export var ground_snap: float = 0.3
@export var chute_accel: float = 30.0          ## a drain's gutter brings you to its speed this fast (m/s^2, D-076)

@export_group("Warm air")
@export var vent_idle_share: float = 0.3      ## share of a vent's lift you get without holding jump

@export_group("Pickaxe")
@export var swing_time: float = 0.28
@export var swing_impact: float = 0.5        ## share of the swing after which the pick lands
@export var shoulder_height: float = 1.3
@export var pick_reach: float = 1.3          ## shoulder to pick tip
@export var pick_bite: float = 0.15          ## how far the tip sinks into rock
@export var vein_margin: float = 0.2         ## forgiveness around a vein


func ground_accel() -> float:
	return run_speed / ground_accel_time


func ground_decel() -> float:
	return run_speed / ground_decel_time


## Launch speed that reaches jump_height in jump_apex_time.
func jump_speed() -> float:
	return 2.0 * jump_height / jump_apex_time


func rise_gravity() -> float:
	return jump_speed() / jump_apex_time


func fall_gravity() -> float:
	return rise_gravity() * fall_gravity_factor


## Upward speed left after releasing the jump key early, chosen so that the
## shortest possible tap still rises short_hop_height.
func jump_cut_speed() -> float:
	var first_step := jump_speed() * Sim.DT
	return sqrt(2.0 * rise_gravity() * maxf(short_hop_height - first_step, 0.05))

@export_group("Falls")
## Fall physics (D-034). Bands are by speed at the moment of contact.
@export var fall_ricochet_drop: float = 2.5   ## a wall can only throw you back after a fall this long: jumps into walls never bounce
@export var wall_absorb_speed: float = 6.0    ## slower than this: you just stop against the wall
@export var wall_deflect_speed: float = 14.0  ## up to this: a soft deflection
@export var wall_deflect_keep: float = 0.2    ## share of sideways speed a soft deflection keeps
@export var ricochet_min: float = 0.25        ## restitution of a fast fall off hard rock ...
@export var ricochet_gain: float = 0.02       ## ... rising this much per m/s over the deflect speed ...
@export var ricochet_max: float = 0.45        ## ... up to this cap
@export var max_bounces: int = 3              ## after this many ricochets in one fall, walls only stop you
@export var stagger_speed: float = 25.0       ## landing faster than this on hard ground staggers you (a fall of about 5.5 m or more; jumping down a step never does)
@export var stagger_time: float = 0.3         ## no jumping and weak steering while staggered
@export var stagger_control: float = 0.4
@export var soft_land_window: float = 0.15    ## pressing S this soon before touching down cancels the stagger
@export var down_fall: float = 6.0            ## a hard landing after a fall this high knocks the miner down (D-068) ...
@export var down_fall_far: float = 20.0       ## ... longer the further, up to a fall this high
@export var down_time_min: float = 0.6        ## seconds down after the shortest such fall ...
@export var down_time_max: float = 1.5        ## ... and after the longest. Keys do nothing until he is up
@export var scrape_speed: float = 4.0         ## dragging the pickaxe on a soft wall slows a fall to this ...
@export var scrape_decel: float = 100.0       ## ... shedding speed this fast (more than gravity). It never holds you: no climbing

@export_group("Water")
## Real water (final brief §6.2). Shares are of the body's height under water.
@export var float_line := 0.72         # at rest you float this deep: head and shoulders out
@export var swim_depth := 0.5          # deeper than this you swim; shallower you wade or fall through
@export var swim_speed := 3.2          # m/s
@export var swim_accel := 14.0         # m/s^2
@export var buoyancy := 16.0           # m/s^2 up when fully under
@export var water_damp := 3.0          # 1/s: still water takes speed away
@export var water_drag := 0.45         # 1/m: and takes it faster the faster you go (stops a fall)
@export var swim_dive := 24.0          # m/s^2 down while S is held: more than buoyancy, so a dive goes down and down
@export var swim_stroke := 3.4         # m/s one stroke adds under water
@export var swim_stroke_time := 0.34   # s between strokes
@export var breach_speed := 9.6        # m/s: Space at the surface throws you out of the water
@export var breach_carry := 1.2        # times your rising speed added to it (dive, rise, jump: higher)
@export var breach_depth_gain := 2.2   # m/s more for every metre the dive went under the float line (Deep Water)
@export var breach_depth_max := 3.0    # metres of dive that count: deeper than this adds nothing
@export var geyser_min_time := 0.15    # s: S held alone under water at least this long winds up the geyser spin (D-068) ...
@export var geyser_full_time := 1.5    # s: ... fully wound after this long
@export var geyser_top := 4.24         # m over the surface the feet reach from a full wind-up: the deepest dive's breach, exactly as high
@export var wade_slow := 0.55          # share of run speed lost when wading at the float line

@export_group("Wall kick")
## Moss walls (D-058): jump into one and press jump to kick off it, away and up.
## There is no clinging, and the same wall never twice in a row: a single wall
## is never climbed, only a chimney of two.
@export var wall_kick_height: float = 1.55    ## how high a kick lifts you
@export var wall_kick_speed: float = 5.2      ## how fast it throws you away from the wall
@export var wall_kick_lock: float = 0.13      ## no steering for this long after a kick
@export var wall_kick_grace: float = 0.08     ## a kick still counts this long after leaving the wall

@export_group("Hook")
## The pickaxe hooks a ring or a chain by itself when the hands come within reach
## in the air: no click, no aiming (D-031). Hold S to fall past without grabbing.
@export var hook_grab_reach: float = 0.75     ## from the hands to a chain, in metres
@export var hook_ring_reach: float = 2.0      ## the pickaxe reaches a ring this far along the aim (shrinks across the game)
@export var hook_grab_margin: float = 0.15    ## a small fixed margin on every grab reach, chain and ring (D-068)
@export var hook_aim_cone: float = 0.55       ## cosine of the widest angle between the aim and a ring that still catches (0.55 is about 57 degrees)
@export var hook_grip_height: float = 1.5     ## where the miner hangs from, above the feet
@export var hook_gravity: float = 24.0        ## the swing's gravity: sets how long one sway takes
@export var hook_swing_rise: float = 0.5      ## every swing reaches this share of the chain's length above its lowest point (0.5 is 60 degrees each side)
@export var hook_swing_rise_max: float = 0.6  ## a catch already higher than the usual swing keeps its height, up to this (0.6 is about 66 degrees)
@export var hook_settle_rate: float = 1.2     ## caught higher still, the sways come down to that height this fast (metres a second, on the way up)
@export var hook_min_length: float = 0.9
@export var hook_fling_speed: float = 7.0     ## letting go flings you this fast in the swing's direction
@export var hook_fling_up_min: float = 6.5    ## upward speed when letting go at the back of the swing
@export var hook_fling_up_max: float = 12.5   ## ... and at the front, high on the upswing (about a full jump)
@export var hook_late_release: float = 0.12  ## for this long after the swing turns round at the top, letting go still throws the way it was going
@export var hook_water_slow: float = 0.55    ## a ring under water (Deep Water): the swing runs at this share of its speed, slow and heavy
@export var hook_climb_speed: float = 1.0     ## hanging, Up or Down moves the grip along the chain this fast (Ruben, 0.7.4) ...
@export var hook_climb_range: float = 0.6     ## ... at most this far either way from where it was caught
@export var hook_regrab_time: float = 0.2     ## after letting go, another hook can be caught this soon; the same one only after landing


@export_group("Bounce caps")
## Glow Forest (biome 5): a fungal cap never lets you stand on it. Touch its top
## and it throws you up a fixed height: the same every time, higher with Space
## held as you touch it (the material's "bounce" scales both).
@export var cap_bounce_low: float = 1.4       ## metres a cap throws you without Space
@export var cap_bounce_high: float = 4.0      ## ... and with Space held
## Momentum stacking: a bounce taken while pushing the way you are already
## going adds speed; chained bounces build it up to a cap. Nothing else adds speed.
@export var stack_min: float = 6.0            ## you must already be going about running speed (m/s) for a bounce to add speed
@export var stack_gain: float = 2.0           ## m/s each such bounce adds
@export var stack_max: float = 11.0           ## the most speed bounces build up to

@export_group("Swaying rings")
## A ring that sways on its own (Hook Wave 3): letting go, its own sideways
## speed is added to the fling, this share of it, never turning the fling back.
@export var sway_carry: float = 1.0
## Hanging from a swaying ring (Ruben, 0.7.4): the ring carries the body, and
## its swing is a real pendulum hung from a moving point, driven only by the
## ring. Its own sway dies away this fast (per second), so what is left is the
## swing the ring gives: wider, the way the ring is going, never against it.
@export var sway_hang_damp: float = 1.5


@export_group("Drips and clay")
## Endless Rain (biome 6). A heavy drop falls from a stalactite on a fixed,
## visible schedule (SimWorld drips). One that hits the miner shoves him the
## way its stalactite leans, once per drop: off his feet if he stands, down
## and aside if he is in the air. A ring holds him: drops never shake a grip.
@export var drip_shove: float = 4.0           ## m/s sideways a drop gives
@export var drip_down: float = 5.0            ## m/s downward at least, in the air
@export var drip_knock: float = 4.5           ## m/s up, standing: knocked off your feet (a stumble, about 0.3 m)
@export var drip_lock: float = 0.22           ## no steering for this long after a hit (as long as the stumble)
## Pick-catch: the pickaxe swung into clay while falling bites. The fall stops
## dead, the miner hangs while he prises it free, then drops from rest. Never
## a climb: there is no jump from a bite.
@export var bite_time: float = 0.45
## After it comes free the pick cannot bite again for this long: every new
## bite is a little lower than the last, so a bank is never a place to wait.
@export var bite_rest: float = 0.1

@export_group("Machines")
## Ghost Mine (biome 8, D-071). A piston throws whoever stands on it at the
## top of its stroke, the same height every time (the machine's "throw"); with
## Space pressed a moment before (within the jump buffer) it throws higher.
@export var piston_high: float = 1.55         ## the early press throws this many times higher
## A stamper never crushes: coming down on the miner it shoves him out from
## under it, the way it is set to, and knocks him off his feet.
@export var stamp_shove: float = 5.0          ## m/s sideways
@export var stamp_knock: float = 3.5          ## m/s up at least: a stumble
@export var stamp_lock: float = 0.25          ## no steering for this long after a shove


func wall_kick_speed_up() -> float:
	return sqrt(2.0 * rise_gravity() * wall_kick_height)
