class_name Rounds
extends Control
## One mark for each round of the magazine, a gap after each 10.

const GAP := 3.0
const TEN := 5.0

var full := 0
var most := 0
var side := Vector2(7, 28)
var color := Glyphs.CREAM


static func make(n: int, count: int, w: float, h: float, bad: bool) -> Rounds:
	var out := Rounds.new()
	out.full = n
	out.most = count
	out.side = Vector2(w, h)
	out.color = Glyphs.RED if bad else Glyphs.CREAM
	out.mouse_filter = MOUSE_FILTER_IGNORE
	out.custom_minimum_size = Vector2(count * (w + GAP) + floorf((count - 1) / 10.0) * TEN, h)
	out.size_flags_vertical = SIZE_SHRINK_CENTER
	return out


func _draw() -> void:
	var w := side.x
	var h := side.y
	var shape := PackedVector2Array([Vector2(0, h), Vector2(0, h * 0.38)])
	for i in range(1, 6):      # the tip: two curves
		shape.append(Vector2(0, h * 0.38).bezier_interpolate(Vector2(0, h * 0.24), Vector2(w * 0.17, h * 0.1), Vector2(w / 2.0, 0), i / 5.0))
	for i in range(1, 6):
		shape.append(Vector2(w / 2.0, 0).bezier_interpolate(Vector2(w * 0.83, h * 0.1), Vector2(w, h * 0.24), Vector2(w, h * 0.38), i / 5.0))
	shape.append(Vector2(w, h))
	var line := shape.duplicate()
	line.append(shape[0])
	for i in most:
		draw_set_transform(Vector2(i * (w + GAP) + floorf(i / 10.0) * TEN, 0))
		if i < full:
			draw_polyline(line, Color(0, 0, 0, 0.5), 3.0)
			draw_colored_polygon(shape, color)
		else:
			draw_polyline(line, Color(color, 0.6), 1.2, true)
