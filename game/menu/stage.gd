class_name Stage
extends RefCounted
## The parts of a menu page: a page is a stage of 1920 × 1080, its controls have fixed places on it.

const SIZE := Vector2(1920, 1080)
const TEXT := Color("f6e9c6")


static func put(parent: Node, n: Control, x: float, y: float, w := 0.0, h := 0.0) -> Control:
	parent.add_child(n)
	n.position = Vector2(x, y)
	if w > 0.0 or h > 0.0:
		n.custom_minimum_size = Vector2(w, h)
		n.size = Vector2(w, h)
	return n


static func focus_box() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.draw_center = false
	box.border_color = Glyphs.BRASS
	box.set_border_width_all(4)
	box.set_corner_radius_all(4)
	box.set_expand_margin_all(10)
	return box


static func flat(color: Color, border := Color.TRANSPARENT, width := 0, radius := 0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.border_color = border
	box.set_border_width_all(width)
	box.set_corner_radius_all(radius)
	return box


static func rect(parent: Node, color: Color, x: float, y: float, w: float, h: float) -> ColorRect:
	var n := ColorRect.new()
	n.color = color
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	put(parent, n, x, y, w, h)
	return n


## A fixed text (its key) in the box of its lines.
static func word(parent: Node, key: String, px: int, x: float, y: float, w := 0.0, weight := 600, color := Glyphs.PAINT) -> Label:
	var n := Glyphs.label(key, px, weight, color)
	put(parent, n, x, y, w, px * 1.1)
	return n


## Two gradients of brass with the rivets in its corners.
static func plate(w: float, h: float, rivets: bool) -> TextureRect:
	var a := deg_to_rad(165.0)
	var way := Vector2(sin(a), -cos(a)) * (absf(w * sin(a)) + absf(h * cos(a))) / 2.0
	var p := Vector2(w, h) / 2.0 - way
	var q := Vector2(w, h) / 2.0 + way
	var body := "<defs><linearGradient id=\"g\" gradientUnits=\"userSpaceOnUse\" x1=\"%s\" y1=\"%s\" x2=\"%s\" y2=\"%s\"><stop offset=\"0\" stop-color=\"#c9a55c\"/><stop offset=\"0.32\" stop-color=\"#e6cb87\"/><stop offset=\"0.6\" stop-color=\"#b08a43\"/><stop offset=\"1\" stop-color=\"#8c6a2f\"/></linearGradient></defs>" % [p.x, p.y, q.x, q.y]
	body += "<rect x=\"1\" y=\"1\" width=\"%s\" height=\"%s\" rx=\"5\" fill=\"url(#g)\" stroke=\"#7c5c26\" stroke-width=\"2\"/>" % [w - 2, h - 2]
	body += "<rect x=\"5\" y=\"5\" width=\"%s\" height=\"%s\" rx=\"4\" fill=\"none\" stroke=\"#6b4d1c\" stroke-opacity=\"0.22\" stroke-width=\"8\"/>" % [w - 10, h - 10]
	if rivets:
		for at: Vector2 in [Vector2(15, 15), Vector2(w - 15, 15), Vector2(15, h - 15), Vector2(w - 15, h - 15)]:
			body += "<circle cx=\"%s\" cy=\"%s\" r=\"5.5\" fill=\"#3f2c0e\"/>" % [at.x, at.y]
	return picture(Glyphs.svg(body, Vector2(w, h)))


static func picture(texture: Texture2D) -> TextureRect:
	var n := TextureRect.new()
	n.texture = texture
	n.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	n.stretch_mode = TextureRect.STRETCH_SCALE
	n.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return n


## A field on a brass plate.
static func field(key: String, px: int, longest: int) -> LineEdit:
	var n := LineEdit.new()
	n.keep_editing_on_text_submit = true
	n.focus_entered.connect(func() -> void:      # else the first Enter only starts the editing
		(func() -> void:
			if is_instance_valid(n) and n.has_focus():
				n.edit()).call_deferred())
	n.placeholder_text = key
	n.max_length = longest
	n.alignment = HORIZONTAL_ALIGNMENT_CENTER
	n.context_menu_enabled = false
	n.caret_blink = true
	n.add_theme_font_override("font", Glyphs.font())
	n.add_theme_font_size_override("font_size", px)
	var ink := Color("2c1c08")
	for state: String in ["font_color", "font_uneditable_color", "caret_color"]:
		n.add_theme_color_override(state, ink)
	n.add_theme_color_override("font_placeholder_color", Color(ink, 0.62))
	n.add_theme_color_override("selection_color", Color(ink, 0.25))
	for state: String in ["normal", "read_only"]:
		n.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	n.add_theme_stylebox_override("focus", focus_box())
	return n


static func slider(lo: float, hi: float, step: float) -> HSlider:
	var n := HSlider.new()
	n.min_value = lo
	n.max_value = hi
	n.step = step
	n.scrollable = false
	var track := flat(Color(Glyphs.PAINT, 0.45), Color.TRANSPARENT, 0, 4)
	track.content_margin_top = 4
	track.content_margin_bottom = 4
	n.add_theme_stylebox_override("slider", track)
	n.add_theme_stylebox_override("grabber_area", StyleBoxEmpty.new())
	n.add_theme_stylebox_override("grabber_area_highlight", StyleBoxEmpty.new())
	var grab := Glyphs.svg("<rect x=\"0\" y=\"2\" width=\"20\" height=\"46\" rx=\"3\" fill=\"#0006\"/><rect width=\"20\" height=\"46\" rx=\"3\" fill=\"#f0e3bd\"/>", Vector2(20, 48), 1.0)
	for state: String in ["grabber", "grabber_highlight", "grabber_disabled"]:
		n.add_theme_icon_override(state, grab)
	n.add_theme_stylebox_override("focus", focus_box())
	n.focus_mode = Control.FOCUS_ALL
	n.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return n


## A text, the value and a slider below them; `output` is the Label of the value.
static func slide(key: String, input: HSlider, w: float) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 18)
	box.custom_minimum_size.x = w
	var row := HBoxContainer.new()
	var title := Glyphs.label(key, 42, 600, Glyphs.CREAM)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var output := Glyphs.label("", 42, 800, Glyphs.CREAM)
	output.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	row.add_child(title)
	row.add_child(output)
	input.custom_minimum_size.y = 46
	box.add_child(row)
	box.add_child(input)
	box.set_meta("output", output)
	return box


## A switch with its text: a pill whose dot goes to the right.
static func check(key: String, on: bool) -> CheckButton:
	var n := CheckButton.new()
	n.text = key
	n.button_pressed = on
	n.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	n.alignment = HORIZONTAL_ALIGNMENT_LEFT
	n.layout_direction = Control.LAYOUT_DIRECTION_RTL if key else Control.LAYOUT_DIRECTION_INHERITED      # the pill stands left of its text
	n.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	n.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	n.add_theme_font_override("font", Glyphs.font())
	n.add_theme_font_size_override("font_size", 42)
	n.add_theme_constant_override("h_separation", 26)
	for state: String in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		n.add_theme_color_override(state, Glyphs.CREAM)
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		n.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	n.add_theme_stylebox_override("focus", focus_box())
	for right: bool in [false, true]:
		var pill := "<rect x=\"2\" y=\"2\" width=\"88\" height=\"42\" rx=\"21\" fill=\"%s\" stroke=\"#f1ecdd\" stroke-width=\"4\"/><circle cx=\"%d\" cy=\"23\" r=\"14\" fill=\"#f1ecdd\"/>" % ["#2b6b45" if right else "none", 69 if right else 23]
		var name := "checked" if right else "unchecked"
		n.add_theme_icon_override(name, Glyphs.svg(pill, Vector2(92, 46), 1.0))
		n.add_theme_icon_override(name + "_mirrored", Glyphs.svg(pill, Vector2(92, 46), 1.0))
	return n


## The round button that goes back.
static func back() -> Button:
	var b := icon_button("left", 60, Glyphs.DADO)
	b.tooltip_text = "menu.back"
	return b


static func icon_button(name: String, side: int, color: Color) -> Button:
	var b := Button.new()
	b.icon = Glyphs.texture(name)
	b.expand_icon = true
	b.custom_minimum_size = Vector2(side, side)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for state: String in ["normal", "hover", "pressed", "disabled", "hover_pressed"]:
		b.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	for state: String in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color", "icon_hover_pressed_color"]:
		b.add_theme_color_override(state, color)
	b.add_theme_stylebox_override("focus", focus_box())
	return b


## The tabs of a page: `list` = [[id, icon or "", key]]. `pick` gets the id. Returns a Callable that sets the tab.
static func tabs(parent: Container, list: Array, pick: Callable) -> Callable:
	var nodes: Dictionary[String, Button] = {}
	var set_tab := func(id: String) -> void:
		for other: String in nodes:
			nodes[other].set_pressed_no_signal(other == id)
			nodes[other].add_theme_font_override("font", Glyphs.font(800 if other == id else 600))
		pick.call(id)
	for row: Array in list:
		var b := Button.new()
		b.toggle_mode = true
		b.text = row[2]
		if row[1]:
			b.icon = Glyphs.texture(row[1])
			b.add_theme_constant_override("icon_max_width", 54)
			b.add_theme_constant_override("h_separation", 14)
		b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.add_theme_font_override("font", Glyphs.font())
		b.add_theme_font_size_override("font_size", 54)
		for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
			var box := flat(Color.TRANSPARENT, Glyphs.DADO if "pressed" in state else Color.TRANSPARENT)
			box.border_width_bottom = 9
			box.content_margin_bottom = 12
			box.content_margin_top = 6
			b.add_theme_stylebox_override(state, box)
		b.add_theme_stylebox_override("focus", focus_box())
		for state: String in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color", "icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color", "icon_hover_pressed_color"]:
			b.add_theme_color_override(state, Glyphs.DADO)
		b.pressed.connect(set_tab.bind(row[0]))
		nodes[row[0]] = b
		parent.add_child(b)
	return set_tab


## A page that is not opaque: the HUD, the minimap and the list of the quests are away while it is open. `covered` = what it took away.
static func cover(world: World, page: Node, covered: Array[CanvasLayer], on: bool) -> void:
	if not on:
		for l in covered:
			l.visible = true
		covered.clear()
	elif covered.is_empty():
		for title: StringName in [&"hud", &"map", &"people"]:
			var module := world.module(title)
			for l: Node in module.get_children() if module else []:
				if l is CanvasLayer and l != page and l.visible:
					l.visible = false
					covered.append(l)
