class_name PauseMenu
extends PanelContainer
## Pause/settings menu. Up/Down (or W/S) choose, Left/Right (or A/D) change a
## setting, Enter/Space runs an action, Esc resumes. On a touch screen: tap an
## action to run it, tap the left/right half of a setting to step it down/up.

signal closed

## Touch screens get finger-sized rows in two columns so they all fit.
var row_size := 28 if Lite.touch else 19

var _rows: Array[Dictionary] = []  # {label, value: Callable, change: Callable, action: Callable}
var _labels: Array[Label] = []
var _index := 0
var _list: Container
var _footer: Label
var _font := SystemFont.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_font.font_names = PackedStringArray(["Menlo", "Monaco", "Consolas", "DejaVu Sans Mono", "Courier New"])
	_font.font_weight = 600
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.03, 0.04, 0.86)
	sb.set_corner_radius_all(12)
	sb.set_content_margin_all(26)
	sb.border_color = Color(1, 1, 1, 0.12)
	sb.set_border_width_all(1)
	add_theme_stylebox_override("panel", sb)
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	add_child(box)
	var title := Label.new()
	title.text = "PAUSED"
	title.add_theme_font_override("font", _font)
	title.add_theme_font_size_override("font_size", 28)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	if Lite.touch:
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 40)
		grid.add_theme_constant_override("v_separation", 6)
		_list = grid
	else:
		_list = VBoxContainer.new()
		_list.custom_minimum_size = Vector2(560, 0)
	box.add_child(_list)
	_footer = Label.new()
	_footer.text = "Tap a row: left half -, right half +" if Lite.touch else "Up/Down choose   Left/Right change   Enter select   Esc resume"
	_footer.add_theme_font_override("font", _font)
	_footer.add_theme_font_size_override("font_size", 13)
	_footer.modulate = Color(1, 1, 1, 0.6)
	_footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_footer)


## A setting shown as "label   < value >".
func add_option(label: String, value: Callable, change: Callable) -> void:
	_add_row({"label": label, "value": value, "change": change})


## A command such as Resume or Quit.
func add_action(label: String, action: Callable) -> void:
	_add_row({"label": label, "action": action})


func open() -> void:
	visible = true
	_index = 0
	_refresh()


func close() -> void:
	visible = false
	closed.emit()


func _add_row(row: Dictionary) -> void:
	_rows.append(row)
	var l := Label.new()
	l.add_theme_font_override("font", _font)
	l.add_theme_font_size_override("font_size", row_size)
	_list.add_child(l)
	_labels.append(l)


func _refresh() -> void:
	for i in _rows.size():
		var row := _rows[i]
		var selected := i == _index
		var text: String = row.label
		if row.has("value"):
			text = "%-22s %s" % [row.label, ("<  %s  >" if selected else "   %s   ") % str(row.value.call())]
		_labels[i].text = ("> " if selected else "  ") + text
		_labels[i].modulate = Color(1, 0.85, 0.3) if selected else Color(1, 1, 1, 0.85)


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_tap((event as InputEventMouseButton).position)
		return
	if not (event is InputEventKey) or not event.pressed:
		return
	var key := (event as InputEventKey).physical_keycode
	var row := _rows[_index]
	match key:
		KEY_ESCAPE:
			close()
		KEY_UP, KEY_W, KEY_I:
			_index = posmod(_index - 1, _rows.size())
		KEY_DOWN, KEY_S, KEY_K:
			_index = posmod(_index + 1, _rows.size())
		KEY_LEFT, KEY_A, KEY_J:
			if row.has("change"):
				row.change.call(-1)
		KEY_RIGHT, KEY_D, KEY_L:
			if row.has("change"):
				row.change.call(1)
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			if row.has("action"):
				row.action.call()
			elif row.has("change"):
				row.change.call(1)
		_:
			return
	get_viewport().set_input_as_handled()
	if visible:
		_refresh()


func _tap(pos: Vector2) -> void:
	for i in _labels.size():
		var rect := _labels[i].get_global_rect()
		if not rect.grow_individual(0, 4, 0, 4).has_point(pos):
			continue
		_index = i
		var row := _rows[i]
		if row.has("action"):
			row.action.call()
		elif row.has("change"):
			row.change.call(1 if pos.x > rect.get_center().x else -1)
		get_viewport().set_input_as_handled()
		if visible:
			_refresh()
		return
