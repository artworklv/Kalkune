class_name PageLook
## Colours, boxes and letters of the wheel and the inventory (style.css of the old game). The font is that of the HUD.

const CREAM := Color("f1ecdd")
const BRASS := Color("e0b45a")
const PALE := Color("c3bfa9")
const EDGE := Color("53604f")
const GOOD := Color("74d680")
const BAD := Color("f0876b")
const GREEN := Color("2b6b45")

static var _boxes: Dictionary[String, StyleBoxFlat] = {}


static func font(weight := 600) -> Font:
	var path := "res://hud/glyphs.gd"
	if ResourceLoader.exists(path):
		return load(path).font(weight)
	return ThemeDB.fallback_font


static func box(fill: Color, edge := Color.TRANSPARENT, pad := Vector2(8, 4), radius := 6) -> StyleBoxFlat:
	var key := "%s|%s|%s|%d" % [fill, edge, pad, radius]
	if not _boxes.has(key):
		var b := StyleBoxFlat.new()
		b.bg_color = fill
		b.border_color = edge
		b.set_border_width_all(1 if edge.a > 0.0 else 0)
		b.set_corner_radius_all(radius)
		b.content_margin_left = pad.x
		b.content_margin_right = pad.x
		b.content_margin_top = pad.y
		b.content_margin_bottom = pad.y
		_boxes[key] = b
	return _boxes[key]


static func label(words: String, size := 18, color := CREAM, weight := 600) -> Label:
	var out := Label.new()
	out.text = words
	out.add_theme_font_override("font", font(weight))
	out.add_theme_font_size_override("font_size", size)
	out.add_theme_color_override("font_color", color)
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return out


## A button whose content is `inside` (a control that does not take the mouse).
static func button(inside: Control, press: Callable, on := false, fill := Color(0.078, 0.125, 0.094, 0.88), pad := Vector2(8, 4)) -> Button:
	var out := Button.new()
	out.focus_mode = Control.FOCUS_ALL
	var normal := box(Color(BRASS, 0.22) if on else fill, BRASS if on else EDGE, pad)
	out.add_theme_stylebox_override("normal", normal)
	out.add_theme_stylebox_override("disabled", box(Color(fill, 0.5), Color(EDGE, 0.55), pad))
	out.add_theme_stylebox_override("hover", box(Color(BRASS, 0.22) if on else fill, BRASS, pad))
	out.add_theme_stylebox_override("pressed", box(Color(BRASS, 0.3), BRASS, pad))
	out.add_theme_stylebox_override("focus", box(Color.TRANSPARENT, BRASS, pad))
	out.pressed.connect(press)
	inside.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inside.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	inside.offset_left = pad.x
	inside.offset_right = -pad.x
	inside.offset_top = pad.y
	inside.offset_bottom = -pad.y
	out.add_child(inside)
	var fit := func() -> void: out.custom_minimum_size.y = inside.get_combined_minimum_size().y + 2.0 * pad.y
	inside.minimum_size_changed.connect(fit)
	fit.call()
	return out
