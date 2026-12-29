class_name BodyFigure
extends Control
## The own body: the figure of the stance, in colour up to the level of the health; the vest on it, in colour up to the armor.

const SIDE := 146.0
const EMPTY := Color(0.24, 0.28, 0.36)      ## what is lost: dark and cold

var stance := "stand"
var hp := 100
var armor := 0
var low := false


func _init() -> void:
	custom_minimum_size = Vector2(SIDE, SIDE)
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func _draw() -> void:
	var body := "body." + stance
	draw_texture_rect(Glyphs.rimmed(body), Rect2(0, 0, SIDE, SIDE), false)
	_fill(body, hp / 100.0, Color(1.0, 0.45, 0.38) if low else Color.WHITE)
	if armor > 0:
		_fill(body + ".vest", armor / 100.0, Color(1.12, 1.16, 1.0))


## The picture `name`: its lower `part` in `color`, the rest empty. `box` in icons.json = its first row and the row below it.
func _fill(name: String, part: float, color: Color) -> void:
	var t := Glyphs.texture(name)
	var box: Array = Glyphs.info(name).box
	var rows: float = Glyphs.info(name).size[1]
	draw_texture_rect(t, Rect2(0, 0, SIDE, SIDE), false, EMPTY)
	var y := roundf(lerpf(box[1], box[0], clampf(part, 0.0, 1.0))) / rows      # whole px of the picture
	draw_texture_rect_region(t, Rect2(0, y * SIDE, SIDE, SIDE - y * SIDE), Rect2(0, y * t.get_height(), t.get_width(), (1.0 - y) * t.get_height()), color)
