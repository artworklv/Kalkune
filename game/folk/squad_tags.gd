class_name SquadTags
extends Control
## The names and the lines over the heads of a squad, as text of the HUD: a Label3D needs a render pipeline of its own (docs/modules.md,
## "Rules of the shaders"). A ray tells whether a wall hides them.

const WIDTH := 460.0               ## of a line, in the pixels of its font size
const RIM := 12                    ## px of the dark edge at the font size
const LOOK := 0.1                  ## s between two rays to one head
const SIZES: Array[int] = [11, 16, 22, 32, 48]      ## px: the letters are made in these sizes only

class Tag:
	extends RefCounted
	var text := ""
	var font_size := 22
	var modulate := Color.WHITE
	var position := Vector3.ZERO     ## in the world: over the head
	var far := 0.0                   ## m from the eye to the person
	var visible := false             ## it wants to show; part_tags says no for one that lies under other words
	var seen := false                ## no wall is before it
	var next := 0                    ## ms: the next ray

	## m in the world for one pixel of the font: the letters have the same size on the screen from 2 m on.
	func per_px() -> float:
		return 1.2 / 256.0 * maxf(2.0, far) / 6.0

var all: Dictionary[int, Tag] = {}

var _drawn: Array = []             ## [text, font size, colour, box]


func _init() -> void:
	name = "SquadTags"
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_preset(PRESET_FULL_RECT)


## Does the eye see the head? Asked 10 times in a second for each.
func look(tag: Tag, world: World, eye: Vector3) -> void:
	var now := Time.get_ticks_msec()
	if now >= tag.next:
		tag.next = now + int(LOOK * 1000.0)
		tag.seen = world.touch(eye, tag.position).is_empty()


## Where the words are on a view of this size.
static func box_of(tag: Tag, camera: Camera3D, view: Vector2) -> Rect2:
	var p := camera.global_transform.affine_inverse() * tag.position
	var per_m := view.y / (2.0 * maxf(-p.z, 0.1) * tan(deg_to_rad(camera.fov) / 2.0))
	var at := view / 2.0 + Vector2(p.x, -p.y) * per_m
	var k := tag.per_px() * per_m
	var size := Glyphs.font(800).get_multiline_string_size(tag.text, HORIZONTAL_ALIGNMENT_CENTER, WIDTH, tag.font_size) * k
	return Rect2(at.x - size.x / 2.0, at.y - tag.font_size * 0.5 * k - size.y, size.x, size.y)


## The size of the letters for `wanted` px on the screen: the next larger one, and the largest for a head at the eye.
static func size_for(wanted: float) -> int:
	for size in SIZES:
		if size >= wanted:
			return size
	return SIZES[-1]


## The tags of this frame: [tag, its box].
func show_tags(list: Array) -> void:
	if list.is_empty() and _drawn.is_empty():
		return
	_drawn = list
	queue_redraw()


func _draw() -> void:
	var font := Glyphs.font(800)
	for row in _drawn:
		var tag: Tag = row[0]
		var box: Rect2 = row[1]
		var k := box.size.y / font.get_multiline_string_size(tag.text, HORIZONTAL_ALIGNMENT_CENTER, WIDTH, tag.font_size).y
		# a few sizes only: each new one makes a new atlas of letters, and a head at the eye filled the memory with them
		var wanted := tag.font_size * k
		var size := size_for(wanted)
		var wide := WIDTH * size / tag.font_size
		var scale_to := wanted / size
		var from := Vector2(box.get_center().x - wide * scale_to / 2.0, box.position.y + font.get_ascent(size) * scale_to)
		draw_set_transform(from, 0.0, Vector2.ONE * scale_to)
		draw_multiline_string_outline(font, Vector2.ZERO, tag.text, HORIZONTAL_ALIGNMENT_CENTER, wide, size, -1, maxi(1, roundi(float(RIM) * size / tag.font_size)), Color(0, 0, 0, tag.modulate.a))
		draw_multiline_string(font, Vector2.ZERO, tag.text, HORIZONTAL_ALIGNMENT_CENTER, wide, size, -1, tag.modulate)
	draw_set_transform(Vector2.ZERO)
