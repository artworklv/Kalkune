class_name Ring
extends Control
## A pictogram or a number in a ring that empties: `part` = 0..1.

var part := 1.0:
	set(value):
		part = clampf(value, 0.0, 1.0)
		queue_redraw()
var color := Glyphs.CREAM:
	set(value):
		color = value
		queue_redraw()
var stroke := 7.0            ## of a ring of 100
var inner: Control


static func make(side: float, icon := "", cls := "", text_px := 0) -> Ring:
	var n := Ring.new()
	n.mouse_filter = MOUSE_FILTER_IGNORE
	n.custom_minimum_size = Vector2(side, side)
	n.size = n.custom_minimum_size
	n.size_flags_vertical = SIZE_SHRINK_CENTER
	n.color = Glyphs.RED if "bad" in cls else Glyphs.CREAM
	if icon:
		n.inner = Glyphs.icon(icon, side * 0.5, cls, true)
	elif text_px:
		n.inner = Glyphs.label("", text_px, 800, n.color, true)
		n.inner.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		(n.inner as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if n.inner:
		n.add_child(n.inner)
		if icon:
			n.inner.position = n.size * 0.25
		else:
			n.inner.set_anchors_preset(PRESET_FULL_RECT)
	return n


func _draw() -> void:
	var r := size.x * 0.44
	var w := stroke * size.x / 100.0
	draw_arc(size / 2.0, r, 0.0, TAU, 64, Color(0, 0, 0, 0.35), w + 3.0, true)
	draw_arc(size / 2.0, r, 0.0, TAU, 64, Color(color, 0.28), w, true)
	if part > 0.002:
		draw_arc(size / 2.0, r, -PI / 2.0, -PI / 2.0 + TAU * part, 64, color, w, true)
