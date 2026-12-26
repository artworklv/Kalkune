class_name VehiclePlan
extends Control
## The own vehicle from above, the front up: tyres, engine, seats; of the BTR the turret and the view too.

const TYRES: Array[Rect2] = [Rect2(3, 48, 15, 34), Rect2(112, 48, 15, 34), Rect2(3, 172, 15, 34), Rect2(112, 172, 15, 34)]
const SEATS: Array[Rect2] = [Rect2(34, 98, 27, 27), Rect2(69, 98, 27, 27), Rect2(27, 150, 22, 27), Rect2(54, 150, 22, 27), Rect2(81, 150, 22, 27)]
const BTR_Y: Array[float] = [44, 82, 128, 166]
const BTR_SEATS: Array[Vector2] = [Vector2(46, 50), Vector2(84, 50), Vector2(65, 84), Vector2(53, 122), Vector2(77, 122), Vector2(53, 144), Vector2(77, 144), Vector2(53, 166)]
const EDGE := "stroke=\"#f1ecdd\" fill=\"none\""

var btr := false
var flat := 0                 ## bits: the tyres without air
var engine := 100.0
var taken: Array = []
var own := -1
var turret := 0.0
var look := 0.0


static func make(is_btr: bool) -> VehiclePlan:
	var n := VehiclePlan.new()
	n.btr = is_btr
	n.mouse_filter = MOUSE_FILTER_IGNORE
	n.custom_minimum_size = Vector2(158, 290) if is_btr else Vector2(146, 232)
	n.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return n


func _draw() -> void:
	var k := size.y / (290.0 if btr else 250.0)
	var at := Vector2(14, 44 if btr else 0) * k
	draw_set_transform(at, 0, Vector2(k, k))
	var cream := Glyphs.CREAM
	for i in 8 if btr else 4:
		var box := Rect2(6 if i % 2 == 0 else 110, BTR_Y[i >> 1], 14, 31) if btr else TYRES[i]
		var bad := (flat >> i) & 1 == 1
		draw_style_box(Stage.flat(Glyphs.RED if bad else cream, Color.TRANSPARENT, 0, 4), box.grow(3.5 if bad else 0.0))
	var hull := "M47 12h36l17 24v178l-10 16H40l-10-16V36z" if btr else "M36 10Q65 0 94 10q12 6 12 30v170q0 28-14 32-27 6-54 0-14-4-14-32V40q0-24 12-30z"
	var line := "M32 38h66" if btr else "M32 82q33-14 66 0"
	var fill := Color(16 / 255.0, 19 / 255.0, 24 / 255.0, 0.6)
	if btr:
		fill = Color(200 / 255.0, 40 / 255.0, 30 / 255.0, 0.75).lerp(fill, engine / 100.0)
	draw_texture_rect(Glyphs.svg("<path d=\"%s\" fill=\"#fff\"/>" % hull, Vector2(130, 250)), Rect2(0, 0, 130, 250), false, fill)
	draw_texture_rect(Glyphs.svg("<path d=\"%s\" stroke-width=\"4\" %s/><path d=\"%s\" stroke-width=\"3\" %s/>" % [hull, EDGE, line, EDGE], Vector2(130, 250)), Rect2(0, 0, 130, 250), false)
	if not btr:
		draw_style_box(Stage.flat(Color(cream, 0.22), Color.TRANSPARENT, 0, 4), Rect2(44, 26, 42, 36))
		var h := 36.0 * clampf(engine / 100.0, 0.0, 1.0)
		if h > 0.5:
			draw_style_box(Stage.flat(Glyphs.RED if engine < 35.0 else cream, Color.TRANSPARENT, 0, 4), Rect2(44, 62 - h, 42, h))
		for i in SEATS.size():
			var on: bool = i < taken.size() and taken[i]
			draw_style_box(Stage.flat(cream if on else Color.TRANSPARENT, cream, 3, 5), SEATS[i])
		return
	for i in BTR_SEATS.size():
		var on: bool = i < taken.size() and taken[i]
		var color := Glyphs.BRASS if i == own else cream
		if on or i == own:
			draw_circle(BTR_SEATS[i], 7.0, color)
		draw_arc(BTR_SEATS[i], 7.0, 0, TAU, 24, color, 2.5, true)
	var middle := Vector2(65, 84)
	draw_set_transform(at + middle * k, -look, Vector2(k, k))
	var cone := PackedVector2Array([Vector2.ZERO])
	for i in 9:
		cone.append(Vector2(0, -122).rotated(lerpf(-0.18, 0.18, i / 8.0)))
	draw_colored_polygon(cone, Color(Glyphs.BRASS, 0.3))
	draw_set_transform(at + middle * k, -turret, Vector2(k, k))
	draw_arc(Vector2.ZERO, 22.0, 0, TAU, 40, cream, 4.0, true)
	draw_rect(Rect2(-2.5, -92, 5, 70), cream)
	draw_rect(Rect2(7, -58, 3, 38), cream)
