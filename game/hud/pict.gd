class_name Pict
extends Control
## An icon, a pixel picture in its own colours that may move, or the silhouette of a gun in the colour `tint`. Both with the marks of the HUD.

const RED := Color("ff5a3c")
const RED_LIGHT := Color(1.0, 0.62, 0.54)      ## over the colours of a picture
## px: the dark copies behind a silhouette, readable on a white door too. An icon has its own outline.
const EDGE: Array[Vector2] = [Vector2(-2.5, 0), Vector2(2.5, 0), Vector2(0, -2.5), Vector2(0, 3), Vector2(-1.8, -1.8), Vector2(1.8, -1.8), Vector2(-1.8, 2), Vector2(1.8, 2)]

var icon := "":                 ## its name in icons.json, "" = the silhouette `texture`
	set(value):
		icon = value
		_wake()
		_frame = Glyphs.rest(value) if value else 0
		_born = -1
		queue_redraw()
var texture: Texture2D:
	set(value):
		texture = value
		queue_redraw()
var tint := Color.WHITE:        ## an icon takes only its alpha
	set(value):
		tint = value
		queue_redraw()
var moves := true               ## false = the still picture
var bad := false                ## a red edge
var ban := false                ## struck out
var over := false               ## upside down
var shadow := false             ## an edge: readable on each picture, dark round a silhouette, pale round an icon, whose own outline is dark

var _frame := 0
var _born := -1                 ## ms: it shows since then


## `cls`: the words ban, bad (red), dim, over, off, on.
func mark(cls: String) -> Pict:
	var words := cls.split(" ", false)
	ban = "ban" in words
	over = "over" in words
	bad = "bad" in words
	tint = Color(RED if bad else tint, 0.4 if "dim" in words else 0.28 if "off" in words else 1.0)
	queue_redraw()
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
	var picture := texture if icon == "" else Glyphs.rimmed(icon, _frame) if shadow and not bad else Glyphs.texture(icon, _frame)
	if picture == null:
		return
	var box := Rect2(Vector2.ZERO, size)
	if over:
		draw_set_transform(size, PI)
	if icon and bad:
		var edge := Glyphs.mask(icon, _frame)
		for at in EDGE:
			draw_texture_rect(edge, Rect2(at * size.y / 46.0, size), false, Color(RED, tint.a))
	elif shadow and not icon:
		for at in EDGE:
			draw_texture_rect(picture, Rect2(at, size), false, Color(0, 0, 0, 0.6 * tint.a))
	draw_texture_rect(picture, box, false, (Color(RED_LIGHT, tint.a) if bad else Color(1, 1, 1, tint.a)) if icon else tint)
	if ban:
		draw_set_transform(size / 2.0, -PI / 4.0)
		draw_rect(Rect2(-size.x * 0.58, -size.y * 0.09, size.x * 1.16, size.y * 0.18), Color(0, 0, 0, 0.5))
		draw_rect(Rect2(-size.x * 0.58, -size.y * 0.05, size.x * 1.16, size.y * 0.1), RED)
