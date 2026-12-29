class_name Rounds
extends Control
## One mark for each round of the magazine, a gap after each 10.

const GAP := 3.0
const TEN := 5.0
const EMPTY := Color(0.2, 0.22, 0.26, 0.55)
const PART := Rect2(16.0 / 48.0, 1.0 / 48.0, 16.0 / 48.0, 46.0 / 48.0)      ## the cartridge in its picture

var full := 0
var most := 0
var side := Vector2(7, 28)
var color := Color.WHITE


static func make(n: int, count: int, w: float, h: float, bad: bool) -> Rounds:
	var out := Rounds.new()
	out.full = n
	out.most = count
	out.side = Vector2(w, h)
	out.color = Color(1.0, 0.45, 0.38) if bad else Color.WHITE
	out.mouse_filter = MOUSE_FILTER_IGNORE
	out.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	out.custom_minimum_size = Vector2(count * (w + GAP) + floorf((count - 1) / 10.0) * TEN, h)
	out.size_flags_vertical = SIZE_SHRINK_CENTER
	return out


func _draw() -> void:
	var t := Glyphs.texture("bullet1")
	var part := Rect2(t.get_size() * PART.position, t.get_size() * PART.size)
	for i in most:
		var at := Rect2(Vector2(i * (side.x + GAP) + floorf(i / 10.0) * TEN - 0.5, 0), side + Vector2(1, 0))
		draw_texture_rect_region(t, at, part, color if i < full else EMPTY)
