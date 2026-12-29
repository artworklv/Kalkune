class_name Breaker
extends Button
## A circuit breaker of the stair panel: one option of the graphics.

const PLATE := Color("d9d4c2")

const GO := 0.1                  ## s: the lever goes to the other end

var _pic: Pict
var _at := 0.0                   ## of the lever: 0 = off, 1 = on


static func make(key: String, pic: String) -> Breaker:
	var b := Breaker.new()
	b.toggle_mode = true
	b.tooltip_text = key
	b.custom_minimum_size = Vector2(148, 318)
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		b.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	b.add_theme_stylebox_override("focus", Stage.focus_box())
	b._pic = Glyphs.icon(pic, 56)
	b._pic.tint = Color("23261f")
	b.add_child(b._pic)
	b._pic.position = Vector2(46, 14)
	var title := Glyphs.label(key, 28, 600, Color("fbf6e4"))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.add_theme_constant_override("line_spacing", -6)
	Stage.put(b, title, 0, 250, 148, 62)
	return b


func _notification(what: int) -> void:
	if what in [NOTIFICATION_MOUSE_ENTER, NOTIFICATION_MOUSE_EXIT]:
		queue_redraw()


func _ready() -> void:
	_at = float(button_pressed)


func _process(delta: float) -> void:
	var to := float(button_pressed)
	if _at != to:
		_at = move_toward(_at, to, delta / GO)
		queue_redraw()


func _draw() -> void:
	var box := Stage.flat(PLATE.lightened(0.25) if is_hovered() else PLATE, Color.TRANSPARENT, 0, 5)
	box.shadow_color = Color(0, 0, 0, 0.35)
	box.shadow_size = 5
	draw_style_box(box, Rect2(0, 0, 148, 246))
	draw_style_box(Stage.flat(Color("1b1c19"), Color.TRANSPARENT, 0, 6), Rect2(42, 84, 64, 142))
	draw_style_box(Stage.flat(Color("2a2c28"), Color.TRANSPARENT, 0, 6), Rect2(44, 90, 60, 134))
	var top := lerpf(146.0, 92.0, smoothstep(0.0, 1.0, _at))
	draw_style_box(Stage.flat(Color(0, 0, 0, 0.5), Color.TRANSPARENT, 0, 5), Rect2(51, top + 4, 46, 72))
	draw_style_box(Stage.flat(Color("216b41") if button_pressed else Color("4a4d45"), Color.TRANSPARENT, 0, 5), Rect2(51, top, 46, 72))
	if button_pressed:
		draw_rect(Rect2(71, top + 18, 6, 36), Color("f3ecd4"))
	else:
		draw_arc(Vector2(74, top + 36), 11.0, 0.0, TAU, 32, Color("b9b5a4"), 5.0, true)
