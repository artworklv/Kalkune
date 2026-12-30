class_name WeaponWheel
extends Control
## The weapon wheel (wheel.js; middle mouse button): a ring of sectors, one for each carried weapon, with its icon and the
## rounds in its magazine. The mouse moves a virtual pointer from the middle; the sector in its direction is picked.
## Press and hold, point, release: that weapon. A short click leaves the wheel open.

const R_IN := 92.0
const R_OUT := 262.0
const PICK := 28.0             ## px of travel before a sector follows the pointer
const REACH := 140.0
const GAP := 0.018
const ICON := Vector2(150, 62)
const LEAST := Vector2(552, 552)      ## px of the page

var open := false
var combat: Combat
var _list: Array[int] = []
var _hover := 0
var _pointer := Vector2.ZERO
var _travel := 0.0


func _init(weapons: Combat) -> void:
	combat = weapons
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func show_for(list: Array[int], current: int) -> void:
	_list = list
	_hover = maxi(0, list.find(current))
	_pointer = Vector2.ZERO
	_travel = 0.0
	Stage.fit_page(self, LEAST)
	open = true
	visible = true
	queue_redraw()


func close() -> void:
	open = false
	visible = false


func picked() -> int:
	return _list[_hover]


## The pointer went far enough to pick by its direction.
func moved() -> bool:
	return _travel >= PICK


func move(by: Vector2) -> void:
	_pointer += by
	_travel += by.length()
	if _pointer.length() >= PICK:
		_hover = posmod(roundi((_pointer.angle() + PI / 2.0) / (TAU / _list.size())), _list.size())
	_pointer = _pointer.limit_length(REACH)
	queue_redraw()


func _process(_delta: float) -> void:
	if open:
		queue_redraw()        # the magazine that reloads


func _draw() -> void:
	var c := size / 2.0
	var step := TAU / _list.size()
	var font := PageLook.font()
	for i in _list.size():
		var on := i == _hover
		var middle := i * step - PI / 2.0
		var outer := R_OUT + (10.0 if on else 0.0)
		var ring := PackedVector2Array()
		for k in 25:
			ring.append(c + Vector2.from_angle(lerpf(middle - step / 2.0 + GAP, middle + step / 2.0 - GAP, k / 24.0)) * outer)
		for k in 25:
			ring.append(c + Vector2.from_angle(lerpf(middle + step / 2.0 - GAP, middle - step / 2.0 + GAP, k / 24.0)) * R_IN)
		draw_colored_polygon(ring, Color(0.878, 0.706, 0.353, 0.34) if on else Color(0.047, 0.086, 0.059, 0.78))
		ring.append(ring[0])
		draw_polyline(ring, Color(0.94, 0.84, 0.59, 0.95) if on else Color(1, 1, 1, 0.18), 3.0 if on else 1.0, true)
		var at := c + Vector2.from_angle(middle) * ((R_IN + R_OUT) / 2.0 + (6.0 if on else 0.0))
		var w := _list[i]
		draw_texture_rect(combat.icons.of(w, combat.kit.m[w]), Rect2(at - ICON / 2.0 - Vector2(0, 12), ICON), false, Color(1, 1, 1, 1.0 if on else 0.8))
		_write(font, combat.mag_text(w), at + Vector2(0, 34), 20, Color.WHITE)
		_write(font, Binds.label("Digit%d" % (Arsenal.places(combat.kit, combat.own).find(w) + 1)), at - Vector2(0, ICON.y / 2.0 + 22), 16, Color(1, 1, 1, 0.55))
	draw_circle(c, R_IN - 8.0, Color(0.047, 0.086, 0.059, 0.84))
	_write(PageLook.font(800), combat.named(Arsenal.guns[picked()].name), c - Vector2(0, 10), 27, Color.WHITE, 2.0 * (R_IN - 16.0))
	_write(font, combat.mag_text(picked()), c + Vector2(0, 16), 19, Color(0.94, 0.84, 0.59, 0.95))


func _write(font: Font, words: String, at: Vector2, points: int, color: Color, most := 0.0) -> void:
	var wide := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x
	if most > 0.0 and wide > most:
		points = int(points * most / wide)
		wide = most
	draw_string(font, at + Vector2(-wide / 2.0, points * 0.36), words, HORIZONTAL_ALIGNMENT_LEFT, -1, points, color)
