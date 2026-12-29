class_name TurretHud
extends VBoxContainer
## The own turrets at the right rim: pictogram, rounds, health and the direction, one line for each. A word or a form tells each state, not only a colour.
## `Turrets` gives the rows only when something is wrong or the sector fights.

const LINE := 30.0
const BLINK := 0.5                ## s

var words: Array[String] = []     ## what the lines say, for the tests

var _rows: Array[Dictionary] = []
var _seen := ""
var _lines: Array[Control] = []
var _clock := 0.0


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 7)


func show_rows(rows: Array[Dictionary]) -> void:
	var key := "%s %s" % [rows, I18n.language]
	if key == _seen:
		return
	_seen = key
	_rows = rows
	words.clear()
	for n in get_children():
		remove_child(n)
		n.queue_free()
	_lines.clear()
	for r in rows:
		var state := I18n.text("turret.hud.wreck") if r.wreck else I18n.text("turret.hud.empty") if r.empty else str(r.n)
		words.append(state)
		var line := HBoxContainer.new()
		line.mouse_filter = MOUSE_FILTER_IGNORE
		line.alignment = BoxContainer.ALIGNMENT_END
		line.add_theme_constant_override("separation", 9)
		if r.bad and not r.wreck:
			line.add_child(Glyphs.icon("fix", LINE * 0.8, "bad", true))
		var n := Glyphs.label(state, 28, 800, Glyphs.RED if r.low or r.wreck else Glyphs.CREAM, true)
		n.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		n.set_meta("blinks", r.low and not r.empty and not r.wreck)
		line.add_child(n)
		line.add_child(Glyphs.icon(["tur_sg", "tur_mg", "tur_mk"][r.k], LINE, "bad" if r.wreck else "", true))
		line.add_child(_dial(r))
		add_child(line)
		_lines.append(n)


## A ring for the health with an arrow to the turret.
func _dial(r: Dictionary) -> Control:
	var n := Control.new()
	n.mouse_filter = MOUSE_FILTER_IGNORE
	n.custom_minimum_size = Vector2(LINE, LINE)
	n.size_flags_vertical = SIZE_SHRINK_CENTER
	n.draw.connect(func() -> void:
		var c := Vector2(LINE, LINE) / 2.0
		n.draw_arc(c, 12.0, 0, TAU, 28, Color(0, 0, 0, 0.5), 5.0, true)
		if r.health > 0.0:
			n.draw_arc(c, 12.0, -PI / 2.0, -PI / 2.0 + TAU * r.health, 28, Glyphs.RED if r.health < 0.4 else Glyphs.CREAM, 3.0, true)
		var shape := PackedVector2Array()
		for p: Vector2 in [Vector2(0, -7.5), Vector2(4.6, 5), Vector2(0, 2.4), Vector2(-4.6, 5)]:
			shape.append(c + p.rotated(-r.turn))
		n.draw_colored_polygon(shape, Glyphs.CREAM))
	return n


func _process(delta: float) -> void:
	if _lines.is_empty():
		return
	_clock += delta
	for n in _lines:
		if n.get_meta("blinks"):
			n.modulate.a = 1.0 if fmod(_clock, 2.0 * BLINK) < BLINK else 0.25
