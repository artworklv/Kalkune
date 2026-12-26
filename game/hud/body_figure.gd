class_name BodyFigure
extends Control
## The own body: the figure of the stance, filled to the level of the health; the vest on it, filled by the armor.

const SIDE := 146.0
const TORSO: Dictionary[String, Array] = {"stand": [24.0, 31.0, 24.0, 15.5], "crouch": [18.5, 32.5, 26.5, 21.0], "prone": [17.0, 37.3, 32.0, 33.7]}
const SPAN: Dictionary[String, Array] = {"stand": [1.0, 47.0], "crouch": [8.0, 47.0], "prone": [22.0, 44.0]}      ## top and bottom of the figure

var stance := "stand"
var hp := 100
var armor := 0
var low := false


func _init() -> void:
	custom_minimum_size = Vector2(SIDE, SIDE)
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func _draw() -> void:
	var t := Glyphs.texture(stance)
	var k := SIDE / Glyphs.GRID
	var box := Rect2(0, 0, SIDE, SIDE)
	for at: Vector2 in [Vector2(-1.5, 0), Vector2(1.5, 0), Vector2(0, -1.5), Vector2(0, 3)]:
		draw_texture_rect(t, Rect2(at, box.size), false, Color(0, 0, 0, 0.45))
	draw_texture_rect(t, box, false, Color(Glyphs.CREAM, 0.28))
	var top: float = SPAN[stance][0]
	var bottom: float = SPAN[stance][1]
	var y := bottom - (bottom - top) * hp / 100.0
	var s := t.get_width() / Glyphs.GRID
	draw_texture_rect_region(t, Rect2(0, y * k, SIDE, SIDE - y * k), Rect2(0, y * s, t.get_width(), t.get_height() - y * s), Glyphs.RED if low else Glyphs.CREAM)
	if armor > 0:
		var p := Vector2(TORSO[stance][0], TORSO[stance][1]) * k
		var q := Vector2(TORSO[stance][2], TORSO[stance][3]) * k
		draw_line(p, q, Color("141b16"), 16.0 * k)
		var in_line := (q - p).normalized() * 1.6 * k
		draw_line(p + in_line, q - in_line, Color("5b6b49"), 12.5 * k)
		draw_line(p + in_line, p + in_line + (q - p - 2.0 * in_line) * armor / 100.0, Color("b4cf86"), 12.5 * k)
