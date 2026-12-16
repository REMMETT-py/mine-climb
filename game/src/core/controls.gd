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


func _input(event: InputEvent) -> void:
	# A very quick tap can start and end between two frames: remember it.
	if event.is_action_pressed("jump"):
		_jump_latch = true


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
	var physical: Key = KEYS[action][0]
	if physical == KEY_SPACE:
		return tr("KEY_SPACE")
	var label := physical
	if DisplayServer.get_name() != "headless":   # automated runs have no keyboard to ask
		var printed := DisplayServer.keyboard_get_label_from_physical(physical)
		if printed != KEY_NONE and printed != KEY_UNKNOWN:
			label = printed
	return OS.get_keycode_string(label)
