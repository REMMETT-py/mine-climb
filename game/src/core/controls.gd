extends Node
## Input actions, registered in code so they can be remapped later from one
## place. Keys are bound by physical position, so W A S D sit in the same
## place on every keyboard layout (Z Q S D on a French AZERTY keyboard).

const KEYS := {
	"move_left": [KEY_A, KEY_LEFT],
	"move_right": [KEY_D, KEY_RIGHT],
	"move_up": [KEY_W, KEY_UP],
	"move_down": [KEY_S, KEY_DOWN],
	"jump": [KEY_SPACE],
	"recall": [KEY_R],
	"scout": [KEY_ALT],
}
const MOUSE := {
	"swing": MOUSE_BUTTON_LEFT,
	"action": MOUSE_BUTTON_RIGHT,
}

## Controller: left stick or d-pad runs, A (Cross) jumps, B (Circle) or the
## right trigger swings the pickaxe, Y (Triangle) recalls, the right stick aims.
const PAD_BUTTONS := {
	"move_left": [JOY_BUTTON_DPAD_LEFT],
	"move_right": [JOY_BUTTON_DPAD_RIGHT],
	"move_up": [JOY_BUTTON_DPAD_UP],
	"move_down": [JOY_BUTTON_DPAD_DOWN],
	"jump": [JOY_BUTTON_A],
	"swing": [JOY_BUTTON_B, JOY_BUTTON_X],
	"recall": [JOY_BUTTON_Y],
	"scout": [JOY_BUTTON_LEFT_SHOULDER],
}
const PAD_AXES := {
	"move_left": [JOY_AXIS_LEFT_X, -1.0],
	"move_right": [JOY_AXIS_LEFT_X, 1.0],
	"move_up": [JOY_AXIS_LEFT_Y, -1.0],
	"move_down": [JOY_AXIS_LEFT_Y, 1.0],
	"swing": [JOY_AXIS_TRIGGER_RIGHT, 1.0],
}
const STICK_DEAD := 0.35

signal device_changed

const PAD_LABELS := {"jump": "A", "recall": "Y", "move_left": "Stick", "move_right": "Stick", "move_up": "Stick", "move_down": "Stick"}

var pad_active := false          # the last thing touched was a controller
var _pad_aim := Vector2.RIGHT
var _jump_latch := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for action: String in KEYS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for code: Key in KEYS[action]:
			var event := InputEventKey.new()
			event.physical_keycode = code
			InputMap.action_add_event(action, event)
	for action: String in MOUSE:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE[action]
		InputMap.action_add_event(action, event)
	for action: String in PAD_BUTTONS:
		for button: JoyButton in PAD_BUTTONS[action]:
			var event := InputEventJoypadButton.new()
			event.button_index = button
			InputMap.action_add_event(action, event)
	for action: String in PAD_AXES:
		var motion := InputEventJoypadMotion.new()
		motion.axis = PAD_AXES[action][0]
		motion.axis_value = PAD_AXES[action][1]
		InputMap.action_add_event(action, motion)
		InputMap.action_set_deadzone(action, 0.45)


func _input(event: InputEvent) -> void:
	# A very quick tap can start and end between two frames: remember it.
	if event.is_action_pressed("jump"):
		_jump_latch = true
	var was := pad_active
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.5):
		pad_active = true
	elif event is InputEventKey or event is InputEventMouseButton or (event is InputEventMouseMotion and (event as InputEventMouseMotion).relative.length() > 2.0):
		pad_active = false
	if was != pad_active:
		device_changed.emit()


## Where a controller aims: the right stick, else the left stick, else where it last pointed.
## Screen directions (y down). Only meaningful while pad_active.
func pad_aim() -> Vector2:
	var right := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	var left := Vector2(Input.get_joy_axis(0, JOY_AXIS_LEFT_X), Input.get_joy_axis(0, JOY_AXIS_LEFT_Y))
	if right.length() > STICK_DEAD:
		_pad_aim = right.normalized()
	elif left.length() > STICK_DEAD:
		_pad_aim = left.normalized()
	return _pad_aim


## The key bits for one simulation step (see Sim.IN_*).
func sample() -> int:
	var bits := 0
	if Input.is_action_pressed("move_left"):
		bits |= Sim.IN_LEFT
	if Input.is_action_pressed("move_right"):
		bits |= Sim.IN_RIGHT
	if Input.is_action_pressed("move_up"):
		bits |= Sim.IN_UP
	if Input.is_action_pressed("move_down"):
		bits |= Sim.IN_DOWN
	if Input.is_action_pressed("jump") or _jump_latch:
		bits |= Sim.IN_JUMP
	if Input.is_action_pressed("swing"):
		bits |= Sim.IN_SWING
	if Input.is_action_pressed("action"):
		bits |= Sim.IN_ACTION
	_jump_latch = false
	return bits


## What is printed on the player's own keyboard for an action ("Q" for
## move_left on AZERTY). Used in on-screen hints.
func key_label(action: String) -> String:
	if not KEYS.has(action):
		return ""
	if pad_active and PAD_LABELS.has(action):
		return PAD_LABELS[action]
	var physical: Key = KEYS[action][0]
	if physical == KEY_SPACE:
		return tr("KEY_SPACE")
	var label := physical
	if DisplayServer.get_name() != "headless":   # automated runs have no keyboard to ask
		var printed := DisplayServer.keyboard_get_label_from_physical(physical)
		if printed != KEY_NONE and printed != KEY_UNKNOWN:
			label = printed
	return OS.get_keycode_string(label)
