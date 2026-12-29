class_name SeatWheel
extends Control
## The wheel of the seats (wheel.js, icons.js): one sector for each seat with its picture and the name of who sits there. The
## mouse moves a virtual pointer from the middle; the sector in its direction is picked.

const R_IN := 92.0
const R_OUT := 262.0
const PICK := 28.0                 ## px of travel before a sector follows the pointer
const REACH := 140.0
const GAP := 0.018
const ICON := Vector2(150, 62)
const LEAST := Vector2(552, 552)      ## px of the page
const GOLD := Color(0.94, 0.84, 0.59, 0.95)
## Seats of the car in its frame: x forward, y to the right (m).
const CAR_SEATS: Array[Rect2] = [Rect2(0.05, -0.62, 0.57, 0.54), Rect2(0.05, 0.08, 0.57, 0.54), Rect2(-0.95, -0.66, 0.55, 0.42), Rect2(-0.95, -0.21, 0.55, 0.42), Rect2(-0.95, 0.24, 0.55, 0.42)]
const BTR_SEATS: Array[Vector2] = [Vector2(1.93, -0.36), Vector2(1.93, 0.34), Vector2(0.80, -0.1), Vector2(-0.1, 0.3), Vector2(-0.1, -0.3), Vector2(-0.6, 0.3), Vector2(-0.6, -0.3), Vector2(-1.1, 0.3)]

var open := false
var hover := 0
var _names: Array[String] = []
var _who: Array[String] = []
var _kind := 0
var _pointer := Vector2.ZERO
var _travel := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func show_for(names: Array[String], who: Array[String], kind: int, first: int) -> void:
	_names = names
	_who = who
	_kind = kind
	hover = first
	_pointer = Vector2.ZERO
	_travel = 0.0
	Stage.fit_page(self, LEAST)
	open = true
	visible = true
	queue_redraw()


func names_of(who: Array[String]) -> void:
	_who = who
	queue_redraw()


func close() -> void:
	open = false
	visible = false


## The pointer went far enough to pick by its direction.
func moved() -> bool:
	return _travel >= PICK


func move(by: Vector2) -> void:
	_pointer += by
	_travel += by.length()
	if _pointer.length() >= PICK:
		hover = posmod(roundi((_pointer.angle() + PI / 2.0) / (TAU / _names.size())), _names.size())
	_pointer = _pointer.limit_length(REACH)
	queue_redraw()


func _draw() -> void:
	if _names.is_empty():
		return
	var c := size / 2.0
	var part := TAU / _names.size()
	for i in _names.size():
		var on := i == hover
		var middle := i * part - PI / 2.0
		var ring := PackedVector2Array()
		for k in 25:
			ring.append(c + Vector2.from_angle(lerpf(middle - part / 2.0 + GAP, middle + part / 2.0 - GAP, k / 24.0)) * (R_OUT + (10.0 if on else 0.0)))
		for k in 25:
			ring.append(c + Vector2.from_angle(lerpf(middle + part / 2.0 - GAP, middle - part / 2.0 + GAP, k / 24.0)) * R_IN)
		draw_colored_polygon(ring, Color(0.878, 0.706, 0.353, 0.34) if on else Color(0.047, 0.086, 0.059, 0.78))
		ring.append(ring[0])
		draw_polyline(ring, GOLD if on else Color(1, 1, 1, 0.18), 3.0 if on else 1.0, true)
		var at := c + Vector2.from_angle(middle) * ((R_IN + R_OUT) / 2.0 + (6.0 if on else 0.0))
		_icon(at - Vector2(0, 12), i, (0.72 if _names.size() > 5 else 1.0), 1.0 if on else 0.8)
		_write(_who[i], at + Vector2(0, 34), 20, Color.WHITE, 130.0)
		_write(_key(i), at - Vector2(0, ICON.y / 2.0 + 22), 16, Color(1, 1, 1, 0.55))
	draw_circle(c, R_IN - 8.0, Color(0.047, 0.086, 0.059, 0.84), true, -1.0, true)
	_write(_names[hover], c - Vector2(0, 10), 27, Color.WHITE, 2.0 * (R_IN - 16.0))
	_write(_who[hover], c + Vector2(0, 16), 19, GOLD, 2.0 * (R_IN - 20.0))


func _key(i: int) -> String:
	return str(i + 1)


# the vehicle from above with this seat in red, its front to the right
func _icon(at: Vector2, seat: int, scale_: float, alpha: float) -> void:
	var size_m := Vector2(7.64, 2.9) if _kind else Vector2(4.165, 1.55)
	var k := minf(ICON.x / size_m.x, ICON.y / size_m.y) * scale_
	var hull := StyleBoxFlat.new()
	hull.bg_color = Color(0.157, 0.173, 0.18, 0.85 * alpha)
	hull.border_color = Color(0.86, 0.88, 0.89, 0.9 * alpha)
	hull.set_border_width_all(1)
	hull.set_corner_radius_all(roundi(0.3 * k))
	draw_style_box(hull, Rect2(at - size_m * k / 2.0, size_m * k))
	var plain := Color(0.59, 0.61, 0.63, 0.9 * alpha)
	var red := Color(0.784, 0.208, 0.173, alpha)
	if _kind:
		draw_arc(at + Vector2(0.95, 0) * k, 0.65 * k, 0, TAU, 32, Color(0.86, 0.88, 0.89, 0.7 * alpha), 1.5, true)
		draw_line(at + Vector2(1.6, 0) * k, at + Vector2(2.9, 0) * k, Color(0.86, 0.88, 0.89, 0.7 * alpha), 2.0, true)
		for i in BTR_SEATS.size():
			draw_circle(at + BTR_SEATS[i] * k, (0.3 if i == seat else 0.22) * k, red if i == seat else plain, true, -1.0, true)
		return
	draw_line(at + Vector2(0.95, -0.62) * k, at + Vector2(0.95, 0.62) * k, Color(0.86, 0.88, 0.89, 0.9 * alpha), 1.2)
	draw_line(at + Vector2(-1.95, -0.6) * k, at + Vector2(-1.95, 0.6) * k, Color(0.86, 0.88, 0.89, 0.9 * alpha), 1.2)
	for i in CAR_SEATS.size():
		var r := Rect2(at + CAR_SEATS[i].position * k, CAR_SEATS[i].size * k)
		draw_rect(r, red if i == seat else plain)
		if i == seat:
			draw_rect(r, Color(1, 1, 1, alpha), false, 2.0)
	draw_arc(at + Vector2(0.78, -0.35) * k, 0.18 * k, 0, TAU, 20, Color(0.91, 0.91, 0.91, alpha), 1.5, true)


func _write(words: String, at: Vector2, points: int, color: Color, most := 0.0) -> void:
	if words.is_empty():
		return
	var path := "res://hud/glyphs.gd"
	var font: Font = load(path).font(600) if ResourceLoader.exists(path) else ThemeDB.fallback_font
	var wide := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x
	if most > 0.0 and wide > most:
		points = int(points * most / wide)
		wide = most
	draw_string(font, at + Vector2(-wide / 2.0, points * 0.36), words, HORIZONTAL_ALIGNMENT_LEFT, -1, points, color)
