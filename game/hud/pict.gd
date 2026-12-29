class_name Pict
extends Control
## An icon or a gun: a pixel picture in its own colours that may move, with the marks of the HUD.

const RED := Color("ff5a3c")
const RED_LIGHT := Color(1.0, 0.62, 0.54)      ## over the colours of a picture
## px of a picture 46 px high: the red copies behind a bad one.
const EDGE: Array[Vector2] = [Vector2(-2.5, 0), Vector2(2.5, 0), Vector2(0, -2.5), Vector2(0, 3), Vector2(-1.8, -1.8), Vector2(1.8, -1.8), Vector2(-1.8, 2), Vector2(1.8, 2)]

var icon := "":                 ## its name in icons.json
	set(value):
		icon = value
		_wake()
		_frame = Glyphs.rest(value) if value else 0
		_born = -1
		queue_redraw()
var alpha := 1.0:
	set(value):
		alpha = value
		queue_redraw()
var moves := true               ## false = the still picture
var bad := false                ## a red edge
var ban := false                ## struck out
var over := false               ## upside down

var _frame := 0
var _born := -1                 ## ms: it shows since then


## `cls`: the words ban, bad (red), dim, over, off, on.
func mark(cls: String) -> Pict:
	var words := cls.split(" ", false)
	ban = "ban" in words
	over = "over" in words
	bad = "bad" in words
	alpha = 0.4 if "dim" in words else 0.28 if "off" in words else 1.0
	return self


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func _ready() -> void:
	_wake()      # the engine turns each `_process` on here


func _wake() -> void:
	set_process(icon != "" and Glyphs.frames(icon) > 1)


func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		_born = -1
		return
	var now := Time.get_ticks_msec()
	if _born < 0:
		_born = now
	var next := Glyphs.frame_at(icon, now, now - _born) if moves and not Options.opts.still else Glyphs.rest(icon)
	if next != _frame:
		_frame = next
		queue_redraw()


func _draw() -> void:
	var picture := Glyphs.texture(icon, _frame) if icon else null
	if picture == null:
		return
	if over:
		draw_set_transform(size, PI)
	if bad:
		var edge := Glyphs.mask(icon, _frame)
		for at in EDGE:
			draw_texture_rect(edge, Rect2(at * size.y / 46.0, size), false, Color(RED, alpha))
	draw_texture_rect(picture, Rect2(Vector2.ZERO, size), false, Color(RED_LIGHT if bad else Color.WHITE, alpha))
	if ban:
		draw_set_transform(size / 2.0, -PI / 4.0)
		draw_rect(Rect2(-size.x * 0.58, -size.y * 0.09, size.x * 1.16, size.y * 0.18), Color(0, 0, 0, 0.5))
		draw_rect(Rect2(-size.x * 0.58, -size.y * 0.05, size.x * 1.16, size.y * 0.1), RED)
