class_name Pill
extends CheckButton
## A switch with its text: a pill whose dot goes to the other side in 0.12 s.

const SIDE := Vector2(92, 46)
const GO := 0.12                 ## s
const ENDS: Array[float] = [23.0, 69.0]

var _at := 0.0                   ## of the dot, 0..1


## `choice` = both sides are a choice: the pill is not green on the right.
static func make(key: String, on: bool, choice := false) -> Pill:
	var n := Pill.new()
	n.text = key
	n.button_pressed = on
	n.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	n.alignment = HORIZONTAL_ALIGNMENT_LEFT
	n.layout_direction = Control.LAYOUT_DIRECTION_RTL if key else Control.LAYOUT_DIRECTION_INHERITED      # the pill stands left of its text
	n.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	n.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	n.add_theme_font_override("font", Glyphs.font())
	n.add_theme_font_size_override("font_size", 42)
	n.add_theme_constant_override("h_separation", 26)
	for state: String in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		n.add_theme_color_override(state, Glyphs.CREAM)
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		n.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	n.add_theme_stylebox_override("focus", Stage.focus_box())
	for state: String in ["checked", "unchecked"]:
		var pill := Glyphs.svg("<rect x=\"2\" y=\"2\" width=\"88\" height=\"42\" rx=\"21\" fill=\"%s\" stroke=\"#f1ecdd\" stroke-width=\"4\"/>" % ("#2b6b45" if state == "checked" and not choice else "none"), SIDE, 1.0)
		n.add_theme_icon_override(state, pill)
		n.add_theme_icon_override(state + "_mirrored", pill)
	return n


func _ready() -> void:
	_at = float(button_pressed)


func _process(delta: float) -> void:
	var to := float(button_pressed)
	if _at != to:
		_at = move_toward(_at, to, delta / GO)
		queue_redraw()


func _draw() -> void:
	draw_circle(Vector2(0.0 if is_layout_rtl() else size.x - SIDE.x, (size.y - SIDE.y) / 2.0) + Vector2(lerpf(ENDS[0], ENDS[1], smoothstep(0.0, 1.0, _at)), 23.0), 14.0, Glyphs.CREAM, true, -1.0, true)
