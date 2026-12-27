class_name PeopleUi
extends RefCounted
## The small parts of the pages of the people: labels with the font of the game, pictograms, plates.

const CREAM := Color("e8d9ae")
const TEXT := Color("f1ecdd")
const PAPER := Color("e6dfcb")
const INK := Color("1c1a16")
const BRASS := Color("e8b84a")
const RED := Color("ff5a3d")
const GREEN := Color("8fc36a")
const DARK := Color(16 / 255.0, 20 / 255.0, 17 / 255.0, 0.88)


static func label(text: String, px: int, weight := 600, color := TEXT, shadow := false) -> Label:
	var n := Glyphs.label(text, px, weight, color, shadow)
	n.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED      # a text of the server is no key
	return n


## A text that breaks into lines of the width `wide`.
static func lines(text: String, px: int, wide: float, color := TEXT, shadow := false) -> Label:
	var n := label(text, px, 600, color, shadow)
	n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	n.custom_minimum_size.x = wide
	return n


## The same text in the heavy weight: a heading, the name of who speaks.
static func bold(n: Label) -> Label:
	n.add_theme_font_override("font", Glyphs.font(800))
	return n


static func icon(title: String, side: float, color := TEXT) -> Control:
	var n := Glyphs.icon(title, side)
	n.modulate = color
	return n


static func gun(w: int, height: float, color := TEXT) -> Control:
	var n := Glyphs.gun(w, height)
	n.modulate = color
	return n


static func plate(color: Color, edge := Color.TRANSPARENT, side := SIDE_LEFT, wide := 5, margins := Vector4(16, 0, 0, 0)) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.border_color = edge
	if edge.a > 0.0:
		box.set_border_width(side, wide)
	box.content_margin_left = margins.x
	box.content_margin_top = margins.y
	box.content_margin_right = margins.z
	box.content_margin_bottom = margins.w
	return box


static func panel(box: StyleBox, inner: Control) -> PanelContainer:
	var n := PanelContainer.new()
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	n.add_theme_stylebox_override("panel", box)
	n.add_child(inner)
	return n


static func column(gap := 8) -> VBoxContainer:
	var n := VBoxContainer.new()
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	n.add_theme_constant_override("separation", gap)
	return n


static func row(gap := 14) -> HBoxContainer:
	var n := HBoxContainer.new()
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	n.add_theme_constant_override("separation", gap)
	return n


static func empty(box: Node) -> void:
	for n in box.get_children():
		box.remove_child(n)
		n.queue_free()


static func clock(s: float) -> String:
	var n := maxi(0, floori(s))
	return "%d:%02d" % [n / 60, n % 60]
