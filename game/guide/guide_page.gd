class_name GuidePage
extends Control
## The page "Guide" of the menu: all cards with the keys that the player has now, the chosen one large, and the switch of the hints.

signal changed                    ## an option of `Options.opts`

const THUMB := Vector2(240, 136)
const LARGE := Vector2(600, 340)
const COLUMNS := 4
const STEP := Vector2(262, 176)

var chosen := "walk"
var steps: FirstSteps               ## of the game that runs, null = the first page

var _grid := Control.new()
var _large := VBoxContainer.new()
var _switch: Pill
var _again: WordButton              ## the first evening: skip it, or repeat it
var _buttons: Dictionary[String, Button] = {}


func _init() -> void:
	size = Stage.SIZE
	mouse_filter = MOUSE_FILTER_IGNORE
	Stage.sheet(self)
	Stage.head(self, "menu.guide")
	_grid.mouse_filter = MOUSE_FILTER_IGNORE
	Stage.put(self, _grid, 80, 236)
	_large.mouse_filter = MOUSE_FILTER_IGNORE
	_large.add_theme_constant_override("separation", 20)
	Stage.put(self, _large, 1220, 236, LARGE.x)
	_switch = Pill.make("set.hints", Options.opts.hints)
	var foot := VBoxContainer.new()      # its text decides how wide the switch is: a container keeps its left edge
	foot.add_theme_constant_override("separation", 14)
	_again = WordButton.make("evening.repeat", 34).as_line()
	foot.add_child(_again)
	foot.add_child(_switch)
	_again.pressed.connect(func() -> void:
		if steps.evening.on:
			steps.skip_evening()
		else:
			steps.repeat_evening()
		_mark())
	Stage.put(self, foot, 1220, 920)
	_switch.toggled.connect(func(on: bool) -> void:
		if Options.opts.hints != on:
			Options.opts.hints = on
			changed.emit())


func _mark() -> void:
	_switch.button_pressed = Options.opts.hints
	_again.visible = steps != null and steps.can_repeat()
	if _again.visible:
		_again.text = "evening.skip" if steps.evening.on else "evening.repeat"


## Draws all again: other keys, another language, the pictures came.
func render() -> void:
	_mark()
	if not Guide.ready():
		_load()
	var known := Prefs.table(FirstSteps.STORE)
	var focus := _buttons.has(chosen) and _buttons[chosen].has_focus()
	for n in _grid.get_children():
		_grid.remove_child(n)
		n.queue_free()
	_buttons.clear()
	var i := 0
	for id in Guide.CARDS:
		var b := Button.new()
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.tooltip_text = Guide.title(id)
		b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		b.toggle_mode = true
		b.set_pressed_no_signal(id == chosen)
		b.add_theme_stylebox_override("normal", Stage.flat(StartPage.NIGHT, Color(Glyphs.PAINT, 0.35), 3, 4))
		b.add_theme_stylebox_override("hover", Stage.flat(StartPage.NIGHT, Glyphs.PAINT, 3, 4))
		for state: String in ["pressed", "hover_pressed"]:
			b.add_theme_stylebox_override(state, Stage.flat(StartPage.NIGHT, Glyphs.BRASS, 5, 4))
		b.add_theme_stylebox_override("focus", Stage.focus_box())
		Stage.put(_grid, b, STEP.x * (i % COLUMNS), 164.0 * (i / COLUMNS), THUMB.x, 156)
		var pic := Guide.image_rect(id, Vector2(THUMB.x - 8, 118))
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		Stage.put(b, pic, 4, 4, THUMB.x - 8, 118)
		var title := PeopleUi.label(Guide.title(id), 21, 600, Glyphs.CREAM)
		title.clip_text = true
		title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		Stage.put(b, title, 8, 123, THUMB.x - 16, 28)
		if known.has(id):                # he did it already
			var hook := Glyphs.icon("check", 34, "", true)
			hook.tint = Color("8fdc8f")
			Stage.put(b, hook, THUMB.x - 44, 8)
		b.pressed.connect(choose.bind(id))
		b.focus_entered.connect(choose.bind(id))
		_buttons[id] = b
		i += 1
	if focus:
		_buttons[chosen].grab_focus.call_deferred()
	_draw_large()


func _load() -> void:
	await Guide.load_pictures()
	if Guide.ready() and is_visible_in_tree():
		render()


func choose(id: String) -> void:
	chosen = id
	for other in _buttons:
		_buttons[other].set_pressed_no_signal(other == id)
	_draw_large()


func _draw_large() -> void:
	for n in _large.get_children():
		_large.remove_child(n)
		n.queue_free()
	_large.add_child(Guide.image_rect(chosen, LARGE))
	var title := PeopleUi.bold(PeopleUi.lines(Guide.title(chosen), 52, LARGE.x, Glyphs.CREAM))
	_large.add_child(title)
	var row := PeopleUi.row(12)
	for n in Guide.keycaps(chosen, 44):
		row.add_child(n)
	_large.add_child(row)
	_large.add_child(PeopleUi.lines(Guide.words(chosen), 36, LARGE.x, Glyphs.PAINT))


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_visible_in_tree():
		render()
