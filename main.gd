extends Control
## The one screen: connection status on top, two large shift buttons, and a grid with the others.
## Each button shows icons/<its name in snake_case>.svg.

var _buttons := {}  # id -> Button

@onready var link: Link = $Link
@onready var _grid: GridContainer = %Grid


func _ready() -> void:
	for id: int in Obc.BUTTONS:
		var button: Button = {Obc.SHIFT_UP: %ShiftUp, Obc.SHIFT_DOWN: %ShiftDown}.get(id)
		if button == null:
			button = Button.new()
			button.text = Obc.BUTTONS[id]
			button.autowrap_mode = TextServer.AUTOWRAP_WORD
			button.size_flags_horizontal = SIZE_EXPAND_FILL
			button.size_flags_vertical = SIZE_EXPAND_FILL
			_grid.add_child(button)
		button.icon = load("res://icons/%s.svg" % Obc.BUTTONS[id].to_snake_case())
		button.expand_icon = true
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		button.button_down.connect(link.press.bind(id))
		button.button_up.connect(link.release.bind(id))  # also sent when a held button is hidden
		_buttons[id] = button
	%Retry.pressed.connect(link.start)
	link.changed.connect(_refresh)
	resized.connect(_keep_clear_of_cutouts)
	_refresh()
	_keep_clear_of_cutouts()


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED] and is_node_ready():
		link.release_all()


func _refresh() -> void:
	var names := link.app_names()
	if names.is_empty():
		%Status.text = tr("Choose “OBC Remote” in your indoor app")
	else:
		%Status.text = tr("Connected to %s") % ", ".join(names.map(func(n: String) -> String: return n if n else tr("an app")))
	var bluetooth := tr("starting…")
	if link.bluetooth_error:
		bluetooth = _translate_error(link.bluetooth_error)
	elif link.bluetooth_name == "OBC Remote":
		bluetooth = tr("ready")
	elif link.bluetooth_name:
		bluetooth = tr("ready, may be listed as “%s”") % link.bluetooth_name
	%Bluetooth.text = tr("Bluetooth: %s") % bluetooth
	%Network.text = tr("Network: %s") % (_translate_error(link.network_error) if link.network_error else tr("ready"))
	%Retry.visible = link.bluetooth_error != "" or link.network_error != ""

	for id: int in _buttons:
		_buttons[id].visible = link.supports(id)
	var shown := _grid.get_children().filter(func(b: Button) -> bool: return b.visible).size()
	_grid.visible = shown > 0
	_grid.columns = clampi(ceili(sqrt(shown)), 1, 4)
	# Rows share the height evenly, and the shift buttons take that of two.
	_grid.size_flags_stretch_ratio = ceilf(shown / float(_grid.columns)) / 2.0
	%Shift.visible = %ShiftUp.visible or %ShiftDown.visible


## The number in an error, such as a code or port, is "%s" in the translation files.
func _translate_error(error: String) -> String:
	var number := "".join(Array(error.split()).filter(func(c: String) -> bool: return c.is_valid_int()))
	return tr(error.replace(number, "%s")) % number if number else tr(error)


func _keep_clear_of_cutouts() -> void:
	if not OS.has_feature("mobile"):
		return  # elsewhere the safe area is the desktop's, not the window's
	var window := Vector2(get_window().size)
	var safe := Rect2(DisplayServer.get_display_safe_area())
	var to_ui := size / window
	var margins: MarginContainer = $Margins
	margins.offset_left = maxf(safe.position.x, 0) * to_ui.x
	margins.offset_top = maxf(safe.position.y, 0) * to_ui.y
	margins.offset_right = -maxf(window.x - safe.end.x, 0) * to_ui.x
	margins.offset_bottom = -maxf(window.y - safe.end.y, 0) * to_ui.y
