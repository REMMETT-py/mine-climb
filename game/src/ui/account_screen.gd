class_name AccountScreen
extends CanvasLayer
## Sign in, create an account, sign out or delete it (D-075). A username and
## a password, nothing else: no email. Opened from the title's corner button.

signal closed

const VIEW := Vector2(1920, 1080)
const WIDTH := 640.0

var _heading: Label
var _status: Label
var _why: Label
var _name_label: Label
var _name: LineEdit
var _pass_label: Label
var _pass: LineEdit
var _hint: Label
var _form: VBoxContainer
var _signed: VBoxContainer
var _sign_in: Button
var _sign_up: Button
var _sign_out: Button
var _delete: Button
var _back: Button
var _message: Label
var _message_key := ""
var _message_name := ""
var _busy := false
var _delete_armed := false


func _ready() -> void:
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.01, 0.02, 0.96)
	shade.size = VIEW
	add_child(shade)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	column.position = Vector2((VIEW.x - WIDTH) * 0.5, 150)
	column.size = Vector2(WIDTH, 0)
	add_child(column)
	_heading = Ui.heading("", 84)
	_heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_heading)
	_status = Ui.label("", 32, Ui.EMBER, Ui.FONT_HEAD)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_status)
	_why = Ui.label("", 26, Ui.DIM)
	_why.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_why)
	_gap(column, 10)

	_form = VBoxContainer.new()
	_form.add_theme_constant_override("separation", 10)
	column.add_child(_form)
	_name_label = Ui.label("", 26, Ui.DIM, Ui.FONT_HEAD)
	_form.add_child(_name_label)
	_name = _field(false)
	_name.max_length = 16
	_form.add_child(_name)
	_pass_label = Ui.label("", 26, Ui.DIM, Ui.FONT_HEAD)
	_form.add_child(_pass_label)
	_pass = _field(true)
	_pass.max_length = 72
	_form.add_child(_pass)
	_hint = Ui.label("", 22, Ui.DIM)
	_form.add_child(_hint)
	_gap(_form, 6)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	_form.add_child(row)
	_sign_in = Ui.button("", 32)
	_sign_in.custom_minimum_size = Vector2((WIDTH - 16) * 0.5, 64)
	_sign_in.pressed.connect(_do_sign_in)
	row.add_child(_sign_in)
	_sign_up = Ui.button("", 32)
	_sign_up.custom_minimum_size = Vector2((WIDTH - 16) * 0.5, 64)
	_sign_up.pressed.connect(_do_sign_up)
	row.add_child(_sign_up)

	_signed = VBoxContainer.new()
	_signed.add_theme_constant_override("separation", 14)
	column.add_child(_signed)
	_sign_out = Ui.button("", 32)
	_sign_out.custom_minimum_size = Vector2(WIDTH, 64)
	_sign_out.pressed.connect(_do_sign_out)
	_signed.add_child(_sign_out)
	_delete = Ui.button("", 32)
	_delete.custom_minimum_size = Vector2(WIDTH, 64)
	_delete.pressed.connect(_do_delete)
	_signed.add_child(_delete)

	_message = Ui.label("", 28)
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.custom_minimum_size = Vector2(WIDTH, 44)
	column.add_child(_message)
	_back = Ui.button("", 32)
	_back.custom_minimum_size = Vector2(WIDTH, 64)
	_back.pressed.connect(close)
	column.add_child(_back)

	_name.text_submitted.connect(func(_t: String) -> void: _pass.grab_focus())
	_pass.text_submitted.connect(func(_t: String) -> void: _do_sign_in())
	Online.account_changed.connect(_refresh)
	Loc.language_changed.connect(func(_c: String) -> void: _refresh())
	_refresh()
	if Online.signed_in():
		_sign_out.grab_focus.call_deferred()
	else:
		_name.grab_focus.call_deferred()


func _gap(parent: Node, h: float) -> void:
	var g := Control.new()
	g.custom_minimum_size = Vector2(0, h)
	parent.add_child(g)


func _field(secret: bool) -> LineEdit:
	var e := LineEdit.new()
	e.secret = secret
	e.custom_minimum_size = Vector2(WIDTH, 60)
	e.add_theme_font_override("font", Ui.font(Ui.FONT_BODY))
	e.add_theme_font_size_override("font_size", 32)
	e.add_theme_color_override("font_color", Ui.PAPER)
	e.add_theme_color_override("caret_color", Ui.EMBER)
	e.add_theme_stylebox_override("normal", Ui.box(Color(0.1, 0.07, 0.08, 0.9), Ui.EDGE, 8, 18))
	var focus := Ui.box(Color(0.1, 0.07, 0.08, 0.9), Color(1.0, 0.85, 0.6), 8, 18)
	focus.set_border_width_all(3)
	e.add_theme_stylebox_override("focus", focus)
	return e


func _refresh() -> void:
	var on := Online.signed_in()
	_heading.text = tr("ACCOUNT_TITLE")
	_status.text = tr("ACCOUNT_SIGNED_IN_AS").format({"name": Online.username}) if on else tr("ACCOUNT_SIGNED_OUT")
	_why.text = tr("ACCOUNT_WHY")
	_why.visible = not on
	_form.visible = not on
	_signed.visible = on
	_name_label.text = tr("ACCOUNT_NAME")
	_pass_label.text = tr("ACCOUNT_PASSWORD")
	_hint.text = tr("ACCOUNT_HINT")
	_sign_in.text = tr("ACCOUNT_SIGN_IN")
	_sign_up.text = tr("ACCOUNT_SIGN_UP")
	_sign_out.text = tr("ACCOUNT_SIGN_OUT")
	_delete.text = tr("ACCOUNT_DELETE_SURE") if _delete_armed else tr("ACCOUNT_DELETE")
	_back.text = tr("ACCOUNT_BACK")
	_message.text = tr(_message_key).format({"name": _message_name}) if _message_key != "" else ""
	for b: Button in [_sign_in, _sign_up, _sign_out, _delete]:
		b.disabled = _busy


func _say(key: String, error := true) -> void:
	_message_key = key
	_message_name = Online.username
	_message.add_theme_color_override("font_color", Color(1.0, 0.55, 0.45) if error else Ui.PAPER)
	_refresh()


func _start() -> void:
	_busy = true
	_say("ACCOUNT_WORKING", false)


func _finish(ok: bool, error: String) -> void:
	_busy = false
	_pass.text = ""
	if ok:
		_say("ACCOUNT_WELCOME", false)
		_sign_out.grab_focus.call_deferred()
	else:
		_say(error)


func _do_sign_in() -> void:
	if _busy or Online.signed_in():
		return
	_start()
	Online.sign_in(_name.text.strip_edges(), _pass.text, _finish)


func _do_sign_up() -> void:
	if _busy or Online.signed_in():
		return
	_start()
	Online.sign_up(_name.text.strip_edges(), _pass.text, _finish)


func _do_sign_out() -> void:
	_delete_armed = false
	Online.sign_out()
	_message_key = ""
	_refresh()
	_name.grab_focus.call_deferred()


## Two presses: the first arms it (the button says so), the second deletes.
func _do_delete() -> void:
	if _busy:
		return
	if not _delete_armed:
		_delete_armed = true
		_refresh()
		return
	_delete_armed = false
	_start()
	Online.delete_account(func(ok: bool, error: String) -> void:
		_busy = false
		_say("ACCOUNT_DELETED" if ok else error, not ok)
		if ok:
			_name.grab_focus.call_deferred())


func close() -> void:
	closed.emit()
	queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()
