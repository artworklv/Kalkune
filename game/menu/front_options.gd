class_name FrontOptions
extends VBoxContainer
## The options of the front: its colours with a sample, the far warnings, the voice of the horde, less motion.

signal changed

var _own: Array[Control] = []
var _sample := Control.new()


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 44)
	_choice("war.palette", "palette", 3)
	for row: Array in [["war.ownFree", "freeColor"], ["war.ownHeld", "heldColor"]]:
		_own.append(_colors(row[0], row[1]))
	_sample.custom_minimum_size = Vector2(500, 70)
	_sample.mouse_filter = MOUSE_FILTER_IGNORE
	_sample.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_sample.draw.connect(func() -> void:
		var i := 0
		for st in FrontSigns.SHAPES:
			var box := Rect2(i * 100, 0, 100, 70)
			_sample.draw_rect(box, Color("4a5a3c"))
			_sample.draw_rect(box, FrontSigns.area(st))
			FrontSigns.sign(_sample, st, box.get_center(), 22.0)
			i += 1)
	add_child(_sample)
	_choice("war.far", "farWarn", 3)
	_choice("war.voice", "hordeVoice", 3)
	var still := Pill.make("war.still", Options.opts.still)
	still.toggled.connect(func(on: bool) -> void: _pick("still", on))
	add_child(still)
	_show()


func _pick(option: String, value: Variant) -> void:
	Options.opts[option] = value
	_show()
	changed.emit()


func _show() -> void:
	for n in _own:
		n.visible = Options.opts.palette == 2
	_sample.queue_redraw()


func _row(key: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 50)
	var title := Glyphs.label(key, 42)
	title.custom_minimum_size.x = 520
	row.add_child(title)
	add_child(row)
	return row


func _choice(key: String, option: String, count: int) -> void:
	var row := _row(key)
	var buttons: Array[WordButton] = []
	for i in count:
		var b := WordButton.make("%s.%d" % [key, i], 42, Glyphs.CREAM).as_line()
		b.chosen = Options.opts[option] == i
		buttons.append(b)
		b.pressed.connect(func() -> void:
			for other in buttons:
				other.chosen = other == b
			_pick(option, i))
		row.add_child(b)


func _colors(key: String, option: String) -> Control:
	var row := _row(key)
	row.add_theme_constant_override("separation", 22)
	for i in FrontSigns.OWN.size():
		var b := Button.new()
		b.custom_minimum_size = Vector2(56, 56)
		b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		b.toggle_mode = true
		b.button_group = row.get_meta("group") if row.has_meta("group") else ButtonGroup.new()
		row.set_meta("group", b.button_group)
		b.button_pressed = Options.opts[option] == i
		for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
			b.add_theme_stylebox_override(state, Stage.flat(FrontSigns.OWN[i], Glyphs.CREAM if "pressed" in state else Color.TRANSPARENT, 6, 6))
		b.add_theme_stylebox_override("focus", Stage.focus_box())
		b.pressed.connect(func() -> void: _pick(option, i))
		row.add_child(b)
	return row
