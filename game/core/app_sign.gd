class_name AppSign
extends CanvasLayer
## What the page tells the player with its own elements (web/src/loader.js `stop`), for a run without a page: the screen of a
## start that cannot go on, with a button that ends the app, and the lines about a part of the game that stopped.

signal ended                      ## the player took the button

const NIGHT := Color("0b1210")
const WIDE := 1200.0
const LINE := 1000.0

var stopped := false
var button: Button                ## of the stop screen
var words: Label                  ## … and its text

var _lines := VBoxContainer.new()
var _keys: Array[String] = []


func _init() -> void:
	layer = 120                   # over the menu and the sign of a test room
	_lines.position = Vector2(130, 24)      # over the title of the first page, beside its languages
	_lines.custom_minimum_size.x = LINE
	_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_lines)


## Nothing goes on: `text` over the whole window and the button that ends the app. The first text stays.
func stop(text: String) -> void:
	if stopped:
		return
	stopped = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var ground := ColorRect.new()
	ground.color = NIGHT
	ground.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(ground)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 36)
	ground.add_child(box)
	words = Glyphs.label(text, 36, 600, Stage.TEXT)
	words.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.custom_minimum_size.x = WIDE
	words.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(words)
	button = Button.new()
	button.text = "menu.quit"
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", Glyphs.font(600))
	button.add_theme_font_size_override("font_size", 36)
	for state: String in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(state, NIGHT)
	for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
		var plate := Stage.flat(Glyphs.BRASS if state == "normal" else Stage.TEXT)
		plate.content_margin_left = 42
		plate.content_margin_right = 42
		plate.content_margin_top = 14
		plate.content_margin_bottom = 14
		button.add_theme_stylebox_override(state, plate)
	button.add_theme_stylebox_override("focus", Stage.focus_box())
	button.pressed.connect(ended.emit)
	box.add_child(button)
	button.grab_focus.call_deferred()


## A line at the top left of the window that stays: `key` of a text, once.
func warn(key: String) -> void:
	if key in _keys:
		return
	_keys.append(key)
	var n := Glyphs.label(key, 32, 600, Color("ffb08f"), true)      # the engine translates a key, and again after a new language
	n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	n.custom_minimum_size.x = LINE
	_lines.add_child(n)


func warned() -> Array[String]:
	return _keys
