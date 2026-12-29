class_name TurretAims
extends Control
## The warning of a turret that aims at the own player (#143): an arrow round the middle of the view toward it, a ring that empties until it fires, and
## its name with the seconds in words. Black and cream alone tell it: the form, the number and the word change, not only a colour.

const R := 150.0                  ## px from the middle to the arrow
const MOST := 3
const TOP := 0.25                 ## part of the height: the first line of words
const LINE := 54.0

var words: Array[String] = []     ## for the tests
var look := func() -> float: return 0.0

var _rows: Array[Dictionary] = []
var _clock := 0.0


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_preset(PRESET_FULL_RECT)
	visible = false


## Rows of {k, who, yaw, left}, the nearest first.
func show_rows(rows: Array[Dictionary]) -> void:
	_rows = rows.slice(0, MOST)
	visible = not _rows.is_empty()
	words.clear()
	for r in _rows:
		words.append("%s · %s" % [r.who, tail(r.left)])
	if visible:
		queue_redraw()


static func tail(left: float) -> String:
	return I18n.text("turret.fires") if left <= 0.0 else I18n.text("turret.in", {"s": I18n.number(left, 1)})


func _process(delta: float) -> void:
	_clock += delta


func _draw() -> void:
	var middle := size / 2.0
	for i in _rows.size():
		var r := _rows[i]
		_arrow(middle, wrapf(r.yaw - look.call(), -PI, PI), r.left)
		_plate(Vector2(middle.x, size.y * TOP + i * LINE), r)


func _arrow(middle: Vector2, turn: float, left: float) -> void:
	var out := Vector2(0, -1).rotated(-turn)
	var at := middle + out * R
	var fires := left <= 0.0
	# the ring is full at the start of the warning and gone at the first burst
	var half := 0.5 * clampf(left / 1.5, 0.0, 1.0)
	var mid := out.angle()
	draw_arc(middle, R - 26.0, mid - 0.52, mid + 0.52, 32, Color(0, 0, 0, 0.55), 11.0, true)
	if half > 0.01:
		draw_arc(middle, R - 26.0, mid - half, mid + half, 32, Glyphs.CREAM, 6.0, true)
	elif fmod(_clock, 0.3) < 0.17:                         # it blinks: a gun fires from there
		draw_arc(middle, R - 26.0, mid - 0.5, mid + 0.5, 32, Glyphs.CREAM, 6.0, true)
	var big := 1.35 if fires else 1.0
	var shape := PackedVector2Array()
	for p: Vector2 in [Vector2(0, -26), Vector2(23, 14), Vector2(0, 4), Vector2(-23, 14)]:
		shape.append(at + (p * big).rotated(-turn))
	var line := shape.duplicate()
	line.append_array([shape[0], shape[1]])
	draw_polyline(line, Color(0, 0, 0, 0.85), 10.0, true)
	draw_colored_polygon(shape, Glyphs.CREAM)


func _plate(at: Vector2, r: Dictionary) -> void:
	var font := Glyphs.font(800)
	var fires: bool = r.left <= 0.0
	var text: String = "%s   %s" % [r.who, tail(r.left)]
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x
	var box := Rect2(at.x - (wide + 118.0) / 2.0, at.y - 23.0, wide + 118.0, 46.0)
	var ink := Color("14180f") if fires else Glyphs.CREAM
	draw_rect(box, Glyphs.CREAM if fires else Color(0.04, 0.06, 0.04, 0.82))
	draw_rect(box, Color(0, 0, 0, 0.9) if fires else Glyphs.CREAM, false, 3.0)
	draw_texture_rect(Glyphs.texture("warning"), Rect2(box.position + Vector2(10, 5), Vector2(36, 36)), false, ink)
	draw_texture_rect(Glyphs.texture(["tur_sg", "tur_mg", "tur_mk"][r.k]), Rect2(box.position + Vector2(52, 5), Vector2(36, 36)), false, ink)
	draw_string(font, box.position + Vector2(100, 34), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, ink)
