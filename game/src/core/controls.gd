extends Node
## Every input of the game, in one place. Each action has one keyboard-or-mouse
## binding and one controller binding, both changeable on the Controls screen
## and remembered in the settings. A few inputs are fixed: the arrow keys also
## run, the left stick runs, the right stick aims, Esc and Start open the menu.
## Keys are bound by physical position, so W A S D sit in the same place on
## every layout (Z Q S D on a French AZERTY keyboard).
##
## A binding is a short string: "key:<physical keycode>" (":R" or ":L" for a
## right or left modifier), "mouse:<button>", "pad:<button>", "axis:<axis>"
## (a trigger, pulled).

signal device_changed
signal bindings_changed

## The actions a player can change, in the order the Controls screen lists them.
const ACTIONS := ["move_left", "move_right", "move_up", "move_down", "jump", "swing", "recall", "scout", "fly"]
## Shown on the screen with these names.
const NAMES := {
	"move_left": "ACT_LEFT", "move_right": "ACT_RIGHT", "move_up": "ACT_UP", "move_down": "ACT_DOWN",
	"jump": "ACT_JUMP", "swing": "ACT_PICK", "recall": "ACT_RECALL", "scout": "ACT_LOOK", "fly": "ACT_FLY",
}
const DEFAULT_KEYS := {
	"move_left": "key:65", "move_right": "key:68", "move_up": "key:87", "move_down": "key:83",
	"jump": "key:32", "swing": "mouse:1", "recall": "key:82", "scout": "key:4194328:L", "fly": "key:4194325:R",
}
## One button, one job (Xbox names; PlayStation: A Cross, B Circle, X Square, Y Triangle).
const DEFAULT_PAD := {
	"jump": "pad:0", "swing": "pad:1", "recall": "pad:3", "scout": "pad:9", "fly": "pad:4",
}
## Run with the stick on a controller: not a button, so not changeable.
const STICK_ACTIONS := {"move_left": [JOY_AXIS_LEFT_X, -1.0], "move_right": [JOY_AXIS_LEFT_X, 1.0],
	"move_up": [JOY_AXIS_LEFT_Y, -1.0], "move_down": [JOY_AXIS_LEFT_Y, 1.0]}
const SLIDE_PAD := JOY_BUTTON_RIGHT_SHOULDER   # slide (and dive) on RB as well as the stick
const ARROWS := {"move_left": KEY_LEFT, "move_right": KEY_RIGHT, "move_up": KEY_UP, "move_down": KEY_DOWN}
const PAD_NAMES := {
	JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
	JOY_BUTTON_BACK: "View", JOY_BUTTON_GUIDE: "Home", JOY_BUTTON_START: "Menu",
	JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3",
	JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB",
	JOY_BUTTON_DPAD_UP: "PAD_D_UP", JOY_BUTTON_DPAD_DOWN: "PAD_D_DOWN", JOY_BUTTON_DPAD_LEFT: "PAD_D_LEFT", JOY_BUTTON_DPAD_RIGHT: "PAD_D_RIGHT",
}
const STICK_DEAD := 0.35
## The admin's own inputs (Admin Mode, D-092): fixed, not on the Controls
## screen, each on a key and a controller button: F9 or the right stick's
## click turns Admin Mode on and off; Right Ctrl or RB held flies in it.
const ADMIN_ACTIONS := ["admin_mode", "admin_fly"]

var keys := {}                   # action -> binding string (keyboard or mouse)
var pads := {}                   # action -> binding string (controller)
var pad_active := false          # the last thing touched was a controller
var _pad_aim := Vector2.RIGHT
var _jump_latch := false
var _swing_latch := false      # a click that starts and ends between two steps still swings (Ruben, 0.7.4)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	keys = DEFAULT_KEYS.duplicate()
	pads = DEFAULT_PAD.duplicate()
	for action: String in ACTIONS + ["action"]:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
	for action: String in ADMIN_ACTIONS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		InputMap.action_erase_events(action)
		for binding: String in admin_bindings(action):
			_add_binding(action, binding)
	# Menus: A presses, B goes back (the engine only maps the keyboard).
	_add_pad_button("ui_accept", JOY_BUTTON_A)
	_add_pad_button("ui_cancel", JOY_BUTTON_B)
	apply()


## The fixed key and controller button of an admin action.
static func admin_bindings(action: String) -> PackedStringArray:
	match action:
		"admin_mode":
			return PackedStringArray(["key:%d" % KEY_F9, "pad:%d" % JOY_BUTTON_RIGHT_STICK])
		"admin_fly":
			return PackedStringArray(["key:%d:R" % KEY_CTRL, "pad:%d" % JOY_BUTTON_DPAD_UP])
	return PackedStringArray()


func _add_pad_button(action: String, button: JoyButton) -> void:
	for e in InputMap.action_get_events(action):
		if e is InputEventJoypadButton and (e as InputEventJoypadButton).button_index == button:
			return
	var event := InputEventJoypadButton.new()
	event.button_index = button
	InputMap.action_add_event(action, event)


## Rebuilds the input map from the current bindings.
func apply() -> void:
	for action: String in ACTIONS:
		InputMap.action_erase_events(action)
		_add_binding(action, str(keys.get(action, "")))
		if ARROWS.has(action):
			var arrow := InputEventKey.new()
			arrow.physical_keycode = ARROWS[action]
			InputMap.action_add_event(action, arrow)
		if STICK_ACTIONS.has(action):
			var motion := InputEventJoypadMotion.new()
			motion.axis = STICK_ACTIONS[action][0]
			motion.axis_value = STICK_ACTIONS[action][1]
			InputMap.action_add_event(action, motion)
			if action == "move_down":
				# Sliding has its own shoulder button (Ruben, 0.7.9: "a separate button for sliding like RB").
				var slide := InputEventJoypadButton.new()
				slide.button_index = SLIDE_PAD
				InputMap.action_add_event(action, slide)
		else:
			_add_binding(action, str(pads.get(action, "")))
		InputMap.action_set_deadzone(action, 0.45)
	InputMap.action_erase_events("action")
	_add_binding("action", "mouse:2")
	bindings_changed.emit()


func _add_binding(action: String, binding: String) -> void:
	var event := event_for(binding)
	if event != null:
		InputMap.action_add_event(action, event)


## The input event a binding string stands for, or null.
static func event_for(binding: String) -> InputEvent:
	var parts := binding.split(":")
	if parts.size() < 2:
		return null
	var code := int(parts[1])
	match parts[0]:
		"key":
			var e := InputEventKey.new()
			e.physical_keycode = code as Key
			if parts.size() > 2:
				e.location = KEY_LOCATION_RIGHT if parts[2] == "R" else KEY_LOCATION_LEFT
			return e
		"mouse":
			var m := InputEventMouseButton.new()
			m.button_index = code as MouseButton
			return m
		"pad":
			var b := InputEventJoypadButton.new()
			b.button_index = code as JoyButton
			return b
		"axis":
			var a := InputEventJoypadMotion.new()
			a.axis = code as JoyAxis
			a.axis_value = 1.0
			return a
	return null


## The binding string for an event a player just pressed, or "" if it cannot be bound.
## pad_side: reading the controller column. Keys never drive the pickaxe (D-037).
static func binding_for(event: InputEvent, action: String, pad_side: bool) -> String:
	if pad_side:
		if event is InputEventJoypadButton and event.pressed:
			var button := (event as InputEventJoypadButton).button_index
			if button == JOY_BUTTON_START or button == JOY_BUTTON_GUIDE:
				return ""   # Start opens the menu; the guide button belongs to the system
			return "pad:%d" % button
		if event is InputEventJoypadMotion:
			var motion := event as InputEventJoypadMotion
			if (motion.axis == JOY_AXIS_TRIGGER_LEFT or motion.axis == JOY_AXIS_TRIGGER_RIGHT) and motion.axis_value > 0.6:
				return "axis:%d" % motion.axis
		return ""
	if event is InputEventMouseButton and event.pressed:
		var mb := (event as InputEventMouseButton).button_index
		if mb in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_XBUTTON1, MOUSE_BUTTON_XBUTTON2]:
			return "mouse:%d" % mb
		return ""
	if event is InputEventKey and event.pressed and not event.echo and action != "swing":
		var key: InputEventKey = event
		var physical := key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
		if physical == KEY_ESCAPE or physical == KEY_NONE:
			return ""
		var side := ""
		if physical in [KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META]:
			side = ":R" if key.location == KEY_LOCATION_RIGHT else ":L"
		return "key:%d%s" % [physical, side]
	return ""


## Sets one binding. If another action had it, the two swap, so every input
## keeps exactly one job.
func set_binding(action: String, pad_side: bool, binding: String) -> void:
	var table: Dictionary = pads if pad_side else keys
	var before := str(table.get(action, ""))
	for other: String in table:
		if other != action and str(table[other]) == binding:
			if pad_side or other != "swing" or before.begins_with("mouse:"):
				table[other] = before
	table[action] = binding
	apply()


func reset() -> void:
	keys = DEFAULT_KEYS.duplicate()
	pads = DEFAULT_PAD.duplicate()
	apply()


func to_dict() -> Dictionary:
	return {"keys": keys.duplicate(), "pads": pads.duplicate()}


## Loads remembered bindings; anything missing or unreadable keeps its default.
func from_dict(data: Dictionary) -> void:
	for side: String in ["keys", "pads"]:
		var stored: Variant = data.get(side, {})
		if stored is Dictionary:
			var table: Dictionary = keys if side == "keys" else pads
			for action: String in (stored as Dictionary):
				if table.has(action) and event_for(str(stored[action])) != null:
					table[action] = str(stored[action])
	apply()


func _input(event: InputEvent) -> void:
	# A very quick tap can start and end between two frames: remember it.
	if event.is_action_pressed("jump"):
		_jump_latch = true
	if event.is_action_pressed("swing"):
		_swing_latch = true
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
	if Input.is_action_pressed("swing") or _swing_latch:
		bits |= Sim.IN_SWING
	if Input.is_action_pressed("action"):
		bits |= Sim.IN_ACTION
	_jump_latch = false
	_swing_latch = false
	return bits


## What to print for an action in hints: the player's own key ("Q" for
## move_left on AZERTY), or the controller button once a controller is in use.
func key_label(action: String) -> String:
	if action == "menu":
		return "Menu" if pad_active else tr("KEY_ESC")
	if action in ADMIN_ACTIONS:
		return label_for(admin_bindings(action)[1 if pad_active else 0])
	if pad_active:
		if action == "move_down":
			return PAD_NAMES[SLIDE_PAD]
		if STICK_ACTIONS.has(action):
			return tr("PAD_STICK")
		return label_for(str(pads.get(action, "")))
	return label_for(str(keys.get(action, "")))


## A binding as the player would name it.
func label_for(binding: String) -> String:
	var parts := binding.split(":")
	if parts.size() < 2:
		return "?"
	var code := int(parts[1])
	match parts[0]:
		"mouse":
			match code:
				MOUSE_BUTTON_LEFT:
					return tr("KEY_CLICK")
				MOUSE_BUTTON_RIGHT:
					return tr("KEY_RCLICK")
				MOUSE_BUTTON_MIDDLE:
					return tr("KEY_MCLICK")
			return tr("KEY_MOUSE_N").format({"n": code})
		"pad":
			return tr(str(PAD_NAMES.get(code, "%d" % code)))
		"axis":
			return "LT" if code == JOY_AXIS_TRIGGER_LEFT else "RT"
		"key":
			if code == KEY_SPACE:
				return tr("KEY_SPACE")
			var label := code
			if DisplayServer.get_name() != "headless":   # automated runs have no keyboard to ask
				var printed := DisplayServer.keyboard_get_label_from_physical(code as Key)
				if printed != KEY_NONE and printed != KEY_UNKNOWN:
					label = printed
			var name := OS.get_keycode_string(label as Key)
			if parts.size() > 2:
				return tr("KEY_RIGHT_X" if parts[2] == "R" else "KEY_LEFT_X").format({"key": tr("KEY_" + name.to_upper()) if TranslationServer.translate("KEY_" + name.to_upper()) != "KEY_" + name.to_upper() else name})
			return name
	return "?"
