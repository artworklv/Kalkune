class_name CreditsPage
extends Control
## The authors (#153): the engine, the letters and the data of the land by hand; the models and the sounds from the licence files of the model
## archive (tools/credits.mjs), so that a new model names its author without a change here. A row opens its source in a new tab.

const FILE := "models/ui/credits.json"
const WIDE := 1740.0
const HALF := 858.0
const TABS: Array[Array] = [["game", "", "credits.game"], ["models", "", "credits.models"], ["sounds", "", "credits.sounds"]]
## [text of the left column, [[name, licence, address], …], a sentence]
const GAME: Array[Array] = [
	["credits.engine", [["Godot Engine · Juan Linietsky, Ariel Manzur, Godot contributors", "MIT", "https://godotengine.org/license"]], ""],
	["credits.map", [["© OpenStreetMap contributors", "ODbL", "https://www.openstreetmap.org/copyright"], ["Latvijas Ģeotelpiskās informācijas aģentūra", "CC BY 4.0", "https://www.lgia.gov.lv"], ["Valsts zemes dienests", "", "https://www.vzd.gov.lv"]], "credits.mapWhat"],
	["credits.photos", [["Poly Haven", "CC0", "https://polyhaven.com"]], ""],
	["credits.people", [["MakeHuman", "CC0", "https://static.makehumancommunity.org"], ["Quaternius", "CC0", "https://quaternius.com"]], ""],
	["credits.fonts", [["Fira Sans · Mozilla Foundation, Telefonica S.A.", "OFL 1.1", "https://github.com/mozilla/Fira"], ["Press Start 2P · The Press Start 2P Project Authors", "OFL 1.1", "https://fonts.google.com/specimen/Press+Start+2P"]], ""],
	["credits.parts", [["meshoptimizer · Arseny Kapoulkine", "MIT", "https://github.com/zeux/meshoptimizer"], ["jpeg-js · Eugene Ware", "BSD-3-Clause", "https://github.com/jpeg-js/jpeg-js"]], ""],
	["credits.ai", [], "credits.aiWhat"],
]

var tab := "game"

var _data := {}                   ## {works, sounds, thanks, notes}, {} = not here yet
var _set_tab: Callable
var _scroll := ScrollContainer.new()
var _list := VBoxContainer.new()


func _init() -> void:
	size = Stage.SIZE
	mouse_filter = MOUSE_FILTER_IGNORE
	Stage.sheet(self)
	var head := Stage.head(self, "menu.credits")
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 44)
	head.add_child(tabs)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	var bar := _scroll.get_v_scroll_bar()
	for row: Array in [["scroll", Color(Glyphs.PAINT, 0.12)], ["grabber", Color(Glyphs.BRASS, 0.6)], ["grabber_highlight", Glyphs.BRASS], ["grabber_pressed", Glyphs.BRASS]]:
		var box := Stage.flat(row[1])
		box.content_margin_left = 6
		box.content_margin_right = 6
		bar.add_theme_stylebox_override(row[0], box)
	Stage.put(self, _scroll, 80, 232, WIDE + 24, 806)
	_list.add_theme_constant_override("separation", 14)
	_list.custom_minimum_size.x = WIDE
	_scroll.add_child(_list)
	_set_tab = Stage.tabs(tabs, TABS, func(id: String) -> void:
		tab = id
		_scroll.scroll_vertical = 0
		render())
	_set_tab.call("game")


func open() -> void:
	render()
	if _data.is_empty():
		var got: Variant = await Files.json(FILE)
		fill(got if got is Dictionary else {"works": [], "sounds": [], "thanks": [], "notes": []})


func fill(data: Dictionary) -> void:
	_data = data
	render()


func render() -> void:
	PeopleUi.empty(_list)
	match tab:
		"game":
			_game()
		"models":
			_cards(_data.get("works", []).map(func(w: Dictionary) -> Array: return [w.what, "“%s” · %s" % [w.title, w.by], w.licence, w.url]))
			_notes()
		"sounds":
			_cards(_data.get("sounds", []).map(func(s: Dictionary) -> Array: return [s.by, s.title, s.licence, s.url]))
			if _data.get("thanks"):
				_title("credits.thanks")
				_list.add_child(PeopleUi.lines(" · ".join(_data.thanks), 26, WIDE, Glyphs.PAINT))


func _game() -> void:
	for row: Array in GAME:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 30)
		var what := Glyphs.label(row[0], 34, 800, Glyphs.BRASS)
		what.custom_minimum_size.x = 440
		what.size_flags_vertical = SIZE_SHRINK_BEGIN
		line.add_child(what)
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 4)
		for source: Array in row[1]:
			column.add_child(_link("%s%s" % [source[0], "  ·  " + source[1] if source[1] else ""], source[2]))
		if row[2]:
			var words := PeopleUi.lines(I18n.text(row[2]), 30, WIDE - 470, Glyphs.PAINT)
			column.add_child(words)
		line.add_child(column)
		_list.add_child(line)
	_title("credits.free")
	_title("credits.license")
	_list.add_child(PeopleUi.lines(Engine.get_license_text().strip_edges(), 24, WIDE, Color(Glyphs.PAINT, 0.75)))


func _title(key: String) -> void:
	var n := Glyphs.label(key, 34, 800, Glyphs.BRASS)
	n.custom_minimum_size.y = 64
	n.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_list.add_child(n)


## Two columns of rows [what, words, licence, address].
func _cards(rows: Array) -> void:
	if rows.is_empty():
		if _data:
			_list.add_child(Glyphs.label("credits.failed", 34, 600, Color("ffb08f")))
		return
	_list.add_child(Glyphs.label("credits.open", 28, 600, Color(Glyphs.PAINT, 0.7)))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", int(WIDE - 2.0 * HALF))
	grid.add_theme_constant_override("v_separation", 12)
	for row: Array in rows:
		var b := _button(row[3])
		b.custom_minimum_size = Vector2(HALF, 92)
		b.tooltip_text = "%s\n%s" % [row[1], row[3]]
		var licence := PeopleUi.label(row[2], 22, 600, Color(Glyphs.BRASS, 0.95))
		licence.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		for part: Array in [[PeopleUi.label(row[0], 30, 800, Glyphs.CREAM), 10, 40, HALF - 220], [PeopleUi.label(row[1], 26, 600, Glyphs.PAINT), 48, 36, HALF - 44]]:
			(part[0] as Label).clip_text = true
			(part[0] as Label).text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			Stage.put(b, part[0], 22, part[1], part[3], part[2])
		Stage.put(b, licence, HALF - 192, 12, 170, 34)
		grid.add_child(b)
	_list.add_child(grid)


func _notes() -> void:
	if not _data.get("notes"):
		return
	_title("credits.notes")
	for text: String in _data.notes:
		_list.add_child(PeopleUi.lines(text, 24, WIDE, Color(Glyphs.PAINT, 0.75)))


func _button(address: String) -> Button:
	var b := Button.new()
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	b.add_theme_stylebox_override("normal", Stage.flat(Color(StartPage.NIGHT, 0.75), Color(Glyphs.PAINT, 0.28), 2, 4))
	for state: String in ["hover", "pressed"]:
		b.add_theme_stylebox_override(state, Stage.flat(Color("16241c"), Glyphs.BRASS, 2, 4))
	var ring := Stage.focus_box()
	ring.set_expand_margin_all(0)      # the scroll box cuts what is outside
	b.add_theme_stylebox_override("focus", ring)
	b.pressed.connect(OS.shell_open.bind(address))
	return b


func _link(text: String, address: String) -> WordButton:
	var b := WordButton.make(text, 32, Glyphs.CREAM).as_line()
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.pressed.connect(OS.shell_open.bind(address))
	return b


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_visible_in_tree():
		render()
