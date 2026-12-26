class_name EnvPage
extends Control
## The time of day and the weather, for all players.

signal choose(change: Dictionary)      ## {hour} of the day, or {weather} = its number

const HOURS: Array[Array] = [["dawn", "env.dawn", 7.25], ["clear", "env.morning", 9.0], ["clear", "env.day", 13.0], ["dusk", "env.dusk", 16.5], ["moon", "env.evening", 18.5], ["moon", "env.night", 23.0]]
const WEATHERS: Array[String] = ["clear", "cloudy", "overcast", "drizzle", "rain", "fog", "sleet"]

var _hour: HSlider
var _clock: Label
var _picks: Array[Button] = []
var _weather: Array[Button] = []
var _note: Label
var _drag := false


func _init() -> void:
	size = Stage.SIZE
	mouse_filter = MOUSE_FILTER_IGNORE
	var back := Stage.back()
	back.name = "Back"
	for state: String in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color"]:
		back.add_theme_color_override(state, Glyphs.PAINT)
	Stage.put(self, back, 80, 84, 60, 60)
	Stage.word(self, "menu.env", 60, 196, 81, 0, 800)
	_hour = Stage.slider(0, 23.75, 0.25)
	var slide := Stage.slide("env.hour", _hour, 700)
	_clock = slide.get_meta("output")
	Stage.put(self, slide, 80, 226)
	_hour.drag_started.connect(func() -> void: _drag = true)
	_hour.drag_ended.connect(func(_changed: bool) -> void:
		_drag = false
		choose.emit({"hour": _hour.value}))
	_hour.value_changed.connect(func(v: float) -> void:
		_clock.text = clock_text(v)
		if not _drag:      # a key or a click on the track
			choose.emit({"hour": v}))
	var hours := _grid(386)
	for h: Array in HOURS:
		var b := _pick(hours, h[0], h[1])
		b.pressed.connect(func() -> void:
			_hour.set_value_no_signal(h[2])
			_clock.text = clock_text(h[2])
			choose.emit({"hour": h[2]}))
	var kinds := _grid(686)
	for i in WEATHERS.size():
		var b := _pick(kinds, Glyphs.WEATHER[WEATHERS[i]], "weather.%s" % WEATHERS[i])
		b.toggle_mode = true
		_weather.append(b)
		b.pressed.connect(func() -> void:
			show_weather(WEATHERS[i])
			choose.emit({"weather": i}))
	_note = Stage.word(self, "env.note", 34, 80, 980, 0, 600, Color("ffb08f"))


static func clock_text(hour: float) -> String:
	return "%02d:%02d" % [floori(hour), roundi(fposmod(hour, 1.0) * 60.0)]


func _grid(y: float) -> HFlowContainer:
	var n := HFlowContainer.new()
	n.add_theme_constant_override("h_separation", 14)
	n.add_theme_constant_override("v_separation", 14)
	Stage.put(self, n, 80, y, 720, 10)
	return n


func _pick(box: Container, pic: String, key: String) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(168, 126)
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	b.tooltip_text = key
	var column := VBoxContainer.new()
	column.mouse_filter = MOUSE_FILTER_IGNORE
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 4)
	column.set_anchors_preset(PRESET_FULL_RECT)
	var icon := Glyphs.icon(pic, 58)
	icon.size_flags_horizontal = SIZE_SHRINK_CENTER
	var word := Glyphs.label("", 28)
	word.set_meta("key", key)
	word.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(icon)
	column.add_child(word)
	b.add_child(column)
	var light := Color("e8d9ae")
	var dark := Stage.flat(Color(8 / 255.0, 20 / 255.0, 12 / 255.0, 0.6), Color(Glyphs.PAINT, 0.5), 3, 8)
	var bright := Stage.flat(light, light, 3, 8)
	for state: String in ["normal", "disabled"]:
		b.add_theme_stylebox_override(state, dark)
	for state: String in ["hover", "pressed", "hover_pressed"]:
		b.add_theme_stylebox_override(state, bright)
	b.add_theme_stylebox_override("focus", Stage.focus_box())
	var ink := func() -> void:
		var on := not b.disabled and (b.is_hovered() or b.button_pressed)
		icon.tint = Glyphs.DADO if on else Glyphs.PAINT
		word.add_theme_color_override("font_color", icon.tint)
		column.modulate.a = 0.4 if b.disabled else 1.0
	b.draw.connect(ink)
	box.add_child(b)
	_picks.append(b)
	return b


func show_weather(id: String) -> void:
	for i in _weather.size():
		_weather[i].set_pressed_no_signal(WEATHERS[i] == id)
		_weather[i].queue_redraw()


## The clock and the weather of this moment; `can` = the player may change them.
func sync(hour: float, weather: String, can: bool) -> void:
	_translate()
	_hour.set_value_no_signal(floorf(hour * 4.0) / 4.0)
	_clock.text = clock_text(hour) if fposmod(hour, 1.0) * 60.0 < 59.5 else clock_text(floorf(hour))
	show_weather(weather)
	_hour.editable = can
	_hour.modulate.a = 1.0 if can else 0.4
	for b in _picks:
		b.disabled = not can
		b.queue_redraw()
	_note.visible = not can


## While the clock runs to the chosen hour, the page runs with it (not under the finger on the slider).
func run(hour: float) -> void:
	if not _drag:
		_hour.set_value_no_signal(hour)
		_clock.text = clock_text(minf(hour, 23.99))


func _translate() -> void:
	for b in _picks:
		var word: Label = b.get_child(0).get_child(1)
		var s := I18n.text(word.get_meta("key"))
		word.text = s[0].to_upper() + s.substr(1)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _note:
		_translate()
