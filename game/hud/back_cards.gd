class_name BackCards
extends Control
## The two places where a dead player can come back: the yard on the left, the front on the right (#112). It must be clear without reading: a
## house or the shield over the line of the front, the key beside each, a bright frame round the chosen one, and the camera flies there.

const CARD := Vector2(300, 214)
const GAP := 26.0
const KEY := 74.0                  ## px beside a card for its key

var words: Array[String] = []      ## for the tests
var home := true
var final := false                 ## too late to change it

var _seen := ""
var _sharp := 1.0                  ## 0..1: how far the frame of the chosen card is in
var _names: Array[Label] = []
var _ways: Array[Label] = []
var _keys: Array[Control] = []


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(2.0 * (CARD.x + KEY) + GAP, CARD.y)
	size = custom_minimum_size
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for i in 2:
		_names.append(_label(27, 800, Glyphs.CREAM, 142.0, i))
		_ways.append(_label(23, 600, Glyphs.BRASS, 176.0, i))


func _label(px: int, weight: int, color: Color, y: float, i: int) -> Label:
	var n := Glyphs.label("", px, weight, color, true)
	n.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	n.clip_text = true
	n.position = _corner(i) + Vector2(10, y)
	n.size = Vector2(CARD.x - 20.0, px * 1.35)
	add_child(n)
	return n


static func _corner(i: int) -> Vector2:
	return Vector2(KEY + i * (CARD.x + GAP), 0)


## `names`, `ways` = of the yard and of the front; `keys` = the labels of their keys.
func show_choice(names: Array[String], ways: Array[String], keys: Array[String], yard: bool, late: bool) -> void:
	visible = true
	var key := str(names, ways, keys, yard, late, I18n.language)
	if key == _seen:
		return
	if yard != home or _seen == "":
		_sharp = 0.0
	_seen = key
	home = yard
	final = late
	words = [names[0], ways[0], names[1], ways[1]]
	for n in _keys:
		n.queue_free()
	_keys.clear()
	for i in 2:
		_names[i].text = names[i]
		_ways[i].text = ways[i]
		var mine := (i == 0) == yard
		_names[i].modulate.a = 1.0 if mine else 0.6
		_ways[i].modulate.a = _names[i].modulate.a
		if not late:
			var cap := Glyphs.keycap(keys[i], 40, Glyphs.CREAM, true)
			cap.modulate.a = 0.45 if mine else 1.0      # the key that changes something
			add_child(cap)
			cap.size = cap.get_combined_minimum_size()
			cap.position = Vector2((KEY - 14.0 - cap.size.x) if i == 0 else size.x - KEY + 14.0, (CARD.y - cap.size.y) / 2.0)
			_keys.append(cap)
	queue_redraw()


func hide_choice() -> void:
	visible = false
	_seen = ""


func _process(delta: float) -> void:
	if visible and _sharp < 1.0:
		_sharp = minf(1.0, _sharp + delta / 0.16)
		queue_redraw()


func _draw() -> void:
	for i in 2:
		var mine := (i == 0) == home
		var box := Rect2(_corner(i), CARD)
		if mine:
			box = box.grow(8.0 * _sharp)
		elif final:
			continue
		var plate := StyleBoxFlat.new()
		plate.bg_color = Color(Glyphs.DADO, 0.92 if mine else 0.62)
		plate.set_corner_radius_all(10)
		plate.set_border_width_all(6 if mine else 2)
		plate.border_color = Glyphs.BRASS if mine else Color(Glyphs.CREAM, 0.3)
		plate.shadow_color = Color(0, 0, 0, 0.45)
		plate.shadow_size = 8
		draw_style_box(plate, box)
		var middle := _corner(i) + Vector2(CARD.x / 2.0, 74)
		var tint := Color(Glyphs.CREAM, 1.0 if mine else 0.6)
		if i == 0:
			_icon(&"tree", middle + Vector2(-78, 14), 62, Color(tint, 0.55 * tint.a))
			_icon(&"house", middle, 112, tint)
			_icon(&"tree", middle + Vector2(80, 8), 74, Color(tint, 0.55 * tint.a))
		else:
			_front(middle, tint.a)
		if mine:      # the hook: this one
			draw_circle(box.position + Vector2(box.size.x - 26, 26), 17.0, Glyphs.BRASS, true, -1.0, true)
			_icon(&"check", box.position + Vector2(box.size.x - 26, 26), 24, Glyphs.DADO)


func _icon(title: StringName, at: Vector2, side: float, tint: Color) -> void:
	draw_texture_rect(Glyphs.texture(title), Rect2(at - Vector2(side, side) / 2.0, Vector2(side, side)), false, tint)


## The shield of a free sector on our side of the front line, the skull of the dead behind it.
func _front(middle: Vector2, a: float) -> void:
	var line := middle.x + 44.0
	var land := FrontSigns.color("held")
	draw_rect(Rect2(line, 12, _corner(1).x + CARD.x - 14.0 - line, 122), Color(land, 0.34 * a))
	draw_line(Vector2(line, 12), Vector2(line, 134), Color(land, a), 5.0, true)
	for k in 5:
		var y := 24.0 + 24.5 * k
		draw_colored_polygon([Vector2(line, y - 8), Vector2(line - 13, y), Vector2(line, y + 8)], Color(land, a))
	_icon(&"skull", Vector2(line + 47, middle.y), 54, Color(Glyphs.CREAM, 0.55 * a))
	draw_set_transform(middle + Vector2(-42, 0))
	FrontSigns.sign(self, "free", Vector2.ZERO, 50.0, 100)
	draw_set_transform(Vector2.ZERO)
	if a < 1.0:
		draw_circle(middle + Vector2(-42, 0), 58.0, Color(Glyphs.DADO, 0.4), true, -1.0, true)
