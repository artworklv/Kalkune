class_name WarsPage
extends Control
## The record of the wars (#162): the list at the left, the chosen one with its pictures in the style of the first page: what happened, who fought.

const HERO := Vector2(720, 408)
const TILE := Vector2(232, 131)
const SEEN := 60.0                ## s: a longer defence shows its minutes

var chosen := -1                  ## the number of a war

var _list := VBoxContainer.new()
var _sheet := Control.new()
var _buttons: Dictionary[int, Button] = {}


func _init() -> void:
	size = Stage.SIZE
	mouse_filter = MOUSE_FILTER_IGNORE
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 56)
	Stage.put(self, head, 80, 75)
	var back := Stage.back()
	back.name = "Back"
	head.add_child(back)
	head.add_child(Glyphs.label("menu.wars", 54, 800, Glyphs.DADO))
	_list.mouse_filter = MOUSE_FILTER_IGNORE
	_list.add_theme_constant_override("separation", 10)
	Stage.put(self, _list, 80, 236, 250)
	_sheet.mouse_filter = MOUSE_FILTER_IGNORE
	Stage.put(self, _sheet, 372, 236, 1468, 810)


## The newest war is open.
func open() -> void:
	chosen = int(Wars.list()[-1].n) if Wars.list() else -1
	render()


func render() -> void:
	if not Wars.ready():
		_load()
	for box: Control in [_list, _sheet]:
		PeopleUi.empty(box)
	_buttons.clear()
	var wars := Wars.list()
	if wars.is_empty():
		Stage.put(_sheet, PeopleUi.lines(I18n.text("wars.empty"), 40, 1200, Glyphs.CREAM), 0, 0)
		return
	for i in range(wars.size() - 1, -1, -1):
		var r: Dictionary = wars[i]
		var b := Button.new()
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.text = "%s\n%s" % [I18n.text("camp.war", {"n": int(r.n)}), Wars.date(r.end)]
		b.icon = Glyphs.texture("flag" if r.get("won", false) else "skull")
		b.add_theme_constant_override("icon_max_width", 36)
		b.add_theme_constant_override("h_separation", 14)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(250, 70)
		b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		b.toggle_mode = true
		b.add_theme_font_override("font", Glyphs.font())
		b.add_theme_font_size_override("font_size", 26)
		for state: Array in [["normal", Color(Glyphs.PAINT, 0.35), 3], ["hover", Glyphs.PAINT, 3], ["pressed", Glyphs.BRASS, 5], ["hover_pressed", Glyphs.BRASS, 5]]:
			var box := Stage.flat(StartPage.NIGHT, state[1], state[2], 4)
			box.content_margin_left = 16
			b.add_theme_stylebox_override(state[0], box)
		b.add_theme_stylebox_override("focus", Stage.focus_box())
		for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color", "icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_hover_pressed_color", "icon_focus_color"]:
			b.add_theme_color_override(state, Glyphs.CREAM)
		b.pressed.connect(choose.bind(int(r.n)))
		b.focus_entered.connect(choose.bind(int(r.n)))
		_list.add_child(b)
		_buttons[int(r.n)] = b
	choose(chosen if _buttons.has(chosen) else int(wars[-1].n))


func _load() -> void:
	await Wars.load_pictures()
	if Wars.ready() and is_visible_in_tree():
		render()


func choose(n: int) -> void:
	chosen = n
	for other in _buttons:
		_buttons[other].set_pressed_no_signal(other == n)
	PeopleUi.empty(_sheet)
	for r: Dictionary in Wars.list():
		if int(r.n) == n:
			_draw_record(r)


func _picture(id: String, side: Vector2) -> TextureRect:
	var n := Stage.picture(Wars.picture(id))
	n.custom_minimum_size = side
	n.set_meta("picture", id)
	return n


## The tiles: [picture, number, what it counts].
static func tiles(r: Dictionary) -> Array[Array]:
	var out: Array[Array] = []
	for row: Array in [["people", "freed"], ["stand", "held"], ["gate", "lost"], ["peace", "saved"], ["losses", "dead"], ["fallen", "commanders"]]:
		out.append([row[0], int(r.get(row[1], 0)), I18n.text("wars.%s" % row[1] if row[1] != "lost" else "wars.sectorsLost")])
	return out


## `place` gives the name of a sector by its id.
static func story(r: Dictionary) -> String:
	var hours := int(r.get("play", 0)) / 3600
	var out := I18n.plural("wars.days", Wars.days(r), {"h": hours, "a": Wars.date(r.start), "b": Wars.date(r.end)})
	if r.get("since"):
		out += " " + I18n.text("wars.since", {"a": Wars.date(r.since)})
	if r.get("gate"):
		out += " " + I18n.text("wars.gate", {"at": place(r.gate)})
		if int(r.get("tries", 0)):
			out += " " + I18n.text("wars.tries", {"n": int(r.tries)})
	var long: Variant = r.get("long")
	if long is Dictionary:
		out += " " + I18n.text("wars.long", {"at": place(long.sec), "t": Sectors.span(float(long.s))})
	return out


## The name of a sector: the first page has no server that tells it.
static func place(id: String) -> String:
	return I18n.text("sector.%s" % id) if I18n.has("sector.%s" % id) else id


func _draw_record(r: Dictionary) -> void:
	var won: bool = r.get("won", false)
	Stage.put(_sheet, _picture("won" if won else "lost", HERO), 0, 0, HERO.x, HERO.y)
	var shade := Stage.rect(_sheet, Color(StartPage.NIGHT, 0.72), 0, HERO.y - 86, HERO.x, 86)
	shade.name = "Shade"
	var title := PeopleUi.label(Wars.title(r), 46, 800, Color("f2cf7a") if won else Color("ff8a6b"))
	Stage.put(_sheet, title, 26, HERO.y - 74, HERO.x - 52, 60)
	Stage.put(_sheet, PeopleUi.lines(story(r), 32, HERO.x, Glyphs.CREAM), 0, HERO.y + 22, HERO.x)
	var i := 0
	for t in tiles(r):
		var at := Vector2(HERO.x + 28 + (i % 3) * (TILE.x + 12), (i / 3) * (TILE.y + 92))
		Stage.put(_sheet, _picture(t[0], TILE), at.x, at.y, TILE.x, TILE.y)
		var number := PeopleUi.label(str(t[1]), 50, 800, Glyphs.CREAM, true)
		Stage.put(_sheet, number, at.x + 12, at.y + TILE.y - 60)
		Stage.put(_sheet, PeopleUi.lines(t[2], 26, TILE.x, Glyphs.PAINT), at.x, at.y + TILE.y + 4, TILE.x)
		i += 1
	var y := 2.0 * (TILE.y + 92) + 4.0
	var names := PeopleUi.column(4)
	Stage.put(_sheet, names, HERO.x + 28, y, 3.0 * TILE.x + 24.0)
	for row: Array in [["wars.who", r.get("who", [])], ["wars.people", r.get("people", []).map(func(p: Variant) -> String: return p.get(I18n.language, p.get("en", "")) if p is Dictionary else str(p))]]:
		if row[1]:
			names.add_child(PeopleUi.bold(PeopleUi.label(I18n.text(row[0]), 29, 800, Glyphs.BRASS)))
			names.add_child(PeopleUi.lines(", ".join(row[1]), 28, 3.0 * TILE.x + 24.0, Glyphs.CREAM))


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_visible_in_tree():
		render()
