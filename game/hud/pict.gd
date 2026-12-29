class_name Pict
extends Control
## A pictogram or the silhouette of a gun: one texture in the colour `tint`, with the marks of the HUD.

const RED := Color("ff5a3c")
## px: the dark copies behind a pictogram, readable on a white door too.
const EDGE: Array[Vector2] = [Vector2(-2.5, 0), Vector2(2.5, 0), Vector2(0, -2.5), Vector2(0, 3), Vector2(-1.8, -1.8), Vector2(1.8, -1.8), Vector2(-1.8, 2), Vector2(1.8, 2)]

var texture: Texture2D:
	set(value):
		texture = value
		queue_redraw()
var tint := Color.WHITE:
	set(value):
		tint = value
		queue_redraw()
var ban := false          ## struck out
var over := false         ## upside down
var shadow := false       ## a dark edge: readable on each picture


## `cls`: the words ban, bad (red), dim, over, off, on.
func mark(cls: String) -> Pict:
	var words := cls.split(" ", false)
	ban = "ban" in words
	over = "over" in words
	tint = Color(RED if "bad" in words else tint, 0.4 if "dim" in words else 0.28 if "off" in words else 1.0)
	queue_redraw()
	return self


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func _draw() -> void:
	if texture == null:
		return
	var box := Rect2(Vector2.ZERO, size)
	if over:
		draw_set_transform(size, PI)
	if shadow:
		for at: Vector2 in EDGE:
			draw_texture_rect(texture, Rect2(at, size), false, Color(0, 0, 0, 0.6 * tint.a))
	draw_texture_rect(texture, box, false, tint)
	if ban:
		draw_set_transform(size / 2.0, -PI / 4.0)
		draw_rect(Rect2(-size.x * 0.58, -size.y * 0.09, size.x * 1.16, size.y * 0.18), Color(0, 0, 0, 0.5))
		draw_rect(Rect2(-size.x * 0.58, -size.y * 0.05, size.x * 1.16, size.y * 0.1), RED)
