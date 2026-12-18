class_name CameraRig
extends RefCounted
## The one camera (bible §8B). Render only: it reads the miner, it never writes
## to the simulation, so replays are identical with every effect on or off.
## All distances in metres, y up; the caller converts to pixels.
##   - spring follow (critically damped, never a jump cut)
##   - look-ahead: up while climbing, down while falling, ahead while running
##   - scout look: hold Left Alt to look toward the mouse, a little zoomed out
##   - dynamic zoom: out with speed, back in when calm
##   - fall effects: a slow widening on long falls, a short kick on ricochets
##     and big landings. Each has a setting; nothing ever flashes.

# --- settings (the options menu edits these; 0 turns an effect off) ---
var look_ahead := 1.0         # share of the look-ahead distances below
var zoom_effects := 1.0       # share of dynamic zoom
var shake := 1.0              # share of kicks on ricochets and landings
var scout_reach := 7.0        # how far Left Alt can look, metres

# --- tuning ---
const FOLLOW_HZ := 2.6        # spring stiffness: higher follows tighter
const CLIMB_LOOK_UP := 1.6    # standing or climbing, see more above than below
const FALL_LOOK_DOWN := 4.5   # at terminal speed, the view leads the fall by this
const RUN_LOOK_AHEAD := 2.2
const ZOOM_FAST := 0.84       # zoom at terminal fall speed (1.0 = normal)
const ZOOM_SCOUT := 0.86
const KICK_DECAY := 9.0

# --- state ---
var position := Vector2.ZERO  # where the camera looks, metres
var zoom := 1.0
var area_zoom := 1.0           # set by the world: < 1 opens the view out over a vista, > 1 draws it in (the dark walk)
var _area_eased := 1.0
var area_look := 0.0           # set by the world: metres the view leans up (+) or down (-) over a vista
var _velocity := Vector2.ZERO
var _look := Vector2.ZERO
var _kick := 0.0
var _kick_time := 0.0
var _travel := 0.0            # seconds left of a free glide (after a recall)
var _lead := Vector2.ZERO     # smoothed miner velocity, so the spring does not trail behind
var _bounds := Rect2(-1e6, -1e6, 2e6, 2e6)
# A scene is driving the camera (the pylon flyover): it sets where to look and
# how wide; the rig only keeps it inside the world. Render only, like the rest.
var cine := false
var cine_position := Vector2.ZERO
var cine_zoom := 1.0
var _view := Vector2(Units.VIEW_W_M, Units.VIEW_H_M)


## The area the camera may show, metres, y up (x0, y0 = bottom left).
func set_bounds(bounds: Rect2) -> void:
	_bounds = bounds


## Where the camera comes to rest over a miner standing still: a scene that
## hands the camera back ends exactly here, so the handover is not seen.
func rest(miner: Vector2) -> Vector2:
	return _clamp(miner + Vector2(0.0, 0.9 + CLIMB_LOOK_UP * look_ahead + area_look), rest_zoom())


func rest_zoom() -> float:
	return minf(1.0, _area_eased)


func snap_to(miner: Vector2) -> void:
	position = _clamp(miner + Vector2(0.0, CLIMB_LOOK_UP * look_ahead), zoom)
	_velocity = Vector2.ZERO
	_look = Vector2(0.0, CLIMB_LOOK_UP * look_ahead)


## After a recall the camera glides to the new place instead of cutting.
func glide(seconds: float = 0.9) -> void:
	_travel = seconds


## A short, decaying kick: ricochets, big landings. Strength in m/s of impact.
func kick(impact_speed: float) -> void:
	_kick = maxf(_kick, clampf(impact_speed / 26.0, 0.0, 1.0) * 0.18 * shake)
	_kick_time = 0.0


## miner: interpolated feet position. speed: velocity, m/s. scout: Left Alt
## held. scout_dir: direction toward the mouse (any length).
func update(delta: float, miner: Vector2, speed: Vector2, grounded: bool, hooked: bool,
		scout: bool, scout_dir: Vector2) -> void:
	delta = minf(delta, 0.1)
	if cine:
		zoom = cine_zoom
		position = _clamp(cine_position, zoom)
		_velocity = Vector2.ZERO
		_lead = Vector2.ZERO
		_look = Vector2(0.0, CLIMB_LOOK_UP * look_ahead + area_look)
		_kick *= exp(-KICK_DECAY * delta)
		return
	var look := Vector2.ZERO
	if scout:
		look = scout_dir.limit_length(1.0) * scout_reach
	else:
		# Up while climbing; down in proportion to fall speed; ahead while running.
		var fall := clampf(-speed.y / 26.0, 0.0, 1.0)
		look.y = lerpf(CLIMB_LOOK_UP, -FALL_LOOK_DOWN, fall)
		if hooked:
			look.x = clampf(speed.x * 0.25, -RUN_LOOK_AHEAD, RUN_LOOK_AHEAD)
		elif grounded or absf(speed.x) > 1.0:
			look.x = clampf(speed.x * 0.34, -RUN_LOOK_AHEAD, RUN_LOOK_AHEAD)
		look *= look_ahead
		look.y += area_look
	# The look-ahead itself eases, so a change of direction never swings the view.
	_look = _look.lerp(look, 1.0 - exp(-(3.0 if scout else 2.2) * delta))
	var w := TAU * FOLLOW_HZ * 0.5
	# A spring chasing a moving target trails it by 2v/w; leading the target by
	# the same amount cancels that, so a long fall is not seen from above.
	_lead = _lead.lerp(speed, 1.0 - exp(-4.0 * delta))
	var target := miner + Vector2(0.0, 0.9) + _look + _lead * (2.0 / w)
	# The level's edges bound the target, not the camera: it eases up to an
	# edge instead of hitting it.
	target = _clamp(target, zoom)

	# Critically damped spring toward the target: smooth, no overshoot.
	var offset := position - target
	var accel := -w * w * offset - 2.0 * w * _velocity
	_velocity += accel * delta
	position += _velocity * delta
	# Never let the miner leave the middle 70 % of the view (except while gliding).
	if _travel > 0.0:
		_travel -= delta
	else:
		# Past 55 % of the way to the edge, a firm but smooth pull; at 75 % a hard stop.
		var centre := miner + Vector2(0.0, 0.8)
		var soft := _view * 0.275 / zoom
		var hard := _view * 0.375 / zoom
		var rel := position - centre
		var excess := Vector2(
			signf(rel.x) * maxf(absf(rel.x) - soft.x, 0.0),
			signf(rel.y) * maxf(absf(rel.y) - soft.y, 0.0))
		position -= excess * (1.0 - exp(-10.0 * delta))
		position.x = clampf(position.x, centre.x - hard.x, centre.x + hard.x)
		position.y = clampf(position.y, centre.y - hard.y, centre.y + hard.y)

	var wanted := 1.0
	var speed_share := clampf((speed.length() - 8.0) / 18.0, 0.0, 1.0)
	wanted = lerpf(1.0, ZOOM_FAST, speed_share * zoom_effects)
	_area_eased = lerpf(_area_eased, area_zoom, 1.0 - exp(-0.8 * delta))   # a vista opens slowly
	if _area_eased > 1.0:
		wanted *= lerpf(1.0, _area_eased, zoom_effects)   # a close, dark passage draws the view in
	else:
		wanted = minf(wanted, _area_eased)
	if scout:
		wanted = minf(wanted, lerpf(1.0, ZOOM_SCOUT, zoom_effects))
	zoom = lerpf(zoom, wanted, 1.0 - exp(-1.6 * delta))
	position = _clamp(position, zoom)

	_kick_time += delta
	_kick *= exp(-KICK_DECAY * delta)


## The render-only kick offset to add to the camera this frame (metres).
## A smooth, low-frequency wobble that dies away: never a jitter, never a flash.
func kick_offset() -> Vector2:
	if _kick < 0.001:
		return Vector2.ZERO
	return Vector2(sin(_kick_time * 31.0), cos(_kick_time * 23.0) * 0.6) * _kick


func _clamp(p: Vector2, z: float) -> Vector2:
	var half := _view * 0.5 / z
	var lo := _bounds.position + half
	var hi := _bounds.end - half
	if lo.x > hi.x:
		p.x = _bounds.get_center().x
	else:
		p.x = clampf(p.x, lo.x, hi.x)
	if lo.y > hi.y:
		p.y = _bounds.get_center().y
	else:
		p.y = clampf(p.y, lo.y, hi.y)
	return p
