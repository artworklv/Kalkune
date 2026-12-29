class_name WordButton
extends Button
## A button that is only its text (its key: the engine translates it). A list button has a brass mark, a page button a line.

var marked := false          ## the mark of the lists
var line := false            ## a line under the text of a chosen or a hovered one
var chosen := false:
	set(value):
		chosen = value
		if not pixel:
			add_theme_font_override("font", Glyphs.font(800 if value or heavy else 600))
		queue_redraw()
var heavy := false
var pixel := false           ## the letters of the first page


static func make(key: String, px: int, color := Glyphs.PAINT, weight := 600) -> WordButton:
	var b := WordButton.new()
	b.text = key
	b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	b.heavy = weight == 800
	b.size_flags_horizontal = SIZE_SHRINK_BEGIN
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	b.add_theme_font_override("font", Glyphs.font(weight))
	b.add_theme_font_size_override("font_size", px)
	for state: String in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(state, color)
	b.add_theme_color_override("font_disabled_color", Color(color, 0.4))
	for state: String in ["normal", "hover", "pressed", "disabled", "hover_pressed"]:
		b.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	b.add_theme_stylebox_override("focus", Stage.focus_box())
	return b


## In a list the mouse moves the focus: there is one mark.
func as_list() -> WordButton:
	marked = true
	add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	mouse_entered.connect(func() -> void:
		if not disabled and not get_viewport().gui_get_focus_owner() is LineEdit:
			grab_focus())
	return self


func as_pixel() -> WordButton:
	pixel = true
	add_theme_font_override("font", Glyphs.pixel_font())
	return self


func as_line() -> WordButton:
	line = true
	return self


func _notification(what: int) -> void:
	if what in [NOTIFICATION_FOCUS_ENTER, NOTIFICATION_FOCUS_EXIT, NOTIFICATION_MOUSE_ENTER, NOTIFICATION_MOUSE_EXIT]:
		queue_redraw()


func _draw() -> void:
	var px := float(get_theme_font_size("font_size"))
	var color := get_theme_color("font_color")
	if marked and not disabled and (has_focus() or is_hovered()):
		var k := 0.2 if px > 90.0 else 0.26
		var side := 2.4 * k * px
		Glyphs.stamp(self, "nav.pick", Vector2(-12.0 - side / 2.0, size.y / 2.0), side)
	if line and not disabled and (chosen or is_hovered()):
		draw_rect(Rect2(0, size.y - 1.0, size.x, 5.0), color)
