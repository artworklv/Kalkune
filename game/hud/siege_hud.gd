class_name SiegeHud
extends Lines
## The siege: the countdown to a horde with the way it comes from, the wave, what is left of it, the shared lives, the
## bosses. A raid has the same countdown; two at once come from two sides.

const LAST := 10            ## s: the number beats

signal beat                 ## one heartbeat of the last seconds

var state := {"st": "idle"}
var raids: Array[Dictionary] = []      ## {id, p: [x, y, z], left}
var bosses: Array = []      ## [{name, hp, max}]

var _here := true           ## the horde is at this player, not at others
var _left := 0.0
var _last := -1
var _what: Label
var _digits: Label
var _ways := Control.new()
var _angles: Array[float] = []
var _wave: Label
var _bar: Control
var _info: Label
var _rows := VBoxContainer.new()
var _beat_at := 0.0


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	gap = 8
	centre = true
	_what = _word(32)
	_what.set_meta("line", 32 * 1.1 - 6)
	_digits = _word(92, 800)
	_digits.set_meta("line", 92 - 6)
	_ways.custom_minimum_size = Vector2(74, 74)
	_ways.size_flags_horizontal = SIZE_SHRINK_CENTER
	_ways.mouse_filter = MOUSE_FILTER_IGNORE
	_ways.draw.connect(_draw_ways)
	add_child(_ways)
	_wave = _word(42, 800)
	_bar = _track(Vector2(420, 8), Glyphs.CREAM)
	add_child(_bar)
	_info = _word(26)
	_rows.add_theme_constant_override("separation", 8)
	_rows.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_rows)
	visible = false


func _word(px: int, weight := 600) -> Label:
	var n := Glyphs.label("", px, weight, Glyphs.CREAM, true)
	n.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	n.size_flags_horizontal = SIZE_SHRINK_CENTER
	n.set_meta("line", px * 1.1)
	add_child(n)
	return n


func _track(side: Vector2, color: Color) -> Control:
	var n := Control.new()
	n.custom_minimum_size = side
	n.size_flags_horizontal = SIZE_SHRINK_CENTER
	n.mouse_filter = MOUSE_FILTER_IGNORE
	n.set_meta("part", 0.0)
	n.draw.connect(func() -> void:
		n.draw_rect(Rect2(Vector2.ZERO, side).grow(1.5), Color(0, 0, 0, 0.35))
		n.draw_rect(Rect2(Vector2.ZERO, side), Color(0, 0, 0, 0.7))
		n.draw_rect(Rect2(0, 0, side.x * clampf(n.get_meta("part"), 0, 1), side.y), color))
	return n


## A bar goes to its new length in a quarter of a second.
static func _slide(bar: CanvasItem, delta: float) -> void:
	var part: float = bar.get_meta("part")
	var want: float = bar.get_meta("want", part)
	if part != want:
		bar.set_meta("part", want if absf(want - part) < 0.002 else lerpf(part, want, 1.0 - exp(-14.0 * delta)))
		bar.queue_redraw()


func waits() -> bool:
	return state.st in ["prep", "rest"]


## `event` = the event `siege` of the server: st, next (s), wave, waves, left, total, lives, from.
func show_state(event: Dictionary) -> void:
	state = event
	_left = event.get("next", 0.0) if event.get("next") != null else 0.0
	if state.st != "wave":
		bosses = []
	_line()


## The bosses of the wave with their health, each frame.
func show_bosses(list: Array) -> void:
	bosses = list


## `left` = 0: it is here.
func show_raid(event: Dictionary) -> void:
	raids = raids.filter(func(r: Dictionary) -> bool: return r.get("id") != event.get("id"))
	if event.left > 0.0:
		raids.append(event.duplicate())
	_line()


## `near` = the horde is at this player; `feet`, `yaw`: the arrows show where it comes from.
func tick(delta: float, feet: Vector3, yaw: float, near := true) -> void:
	_here = near and not state.has("sec")      # an assault on a sector has its own block (SectorHud)
	if waits():
		_left -= delta
	for r in raids:
		r.left -= delta
	raids = raids.filter(func(r: Dictionary) -> bool: return r.left >= -2.0)
	_line()
	if not visible:
		return
	_angles.clear()
	for p: Array in (state.get("from", []) if waits() else raids.map(func(r: Dictionary) -> Array: return r.p)):
		_angles.append(yaw - atan2(-(p[0] - feet.x), -(p[2] - feet.z)))      # 0 = straight ahead, clockwise
	_ways.queue_redraw()
	_slide(_bar, delta)
	for row in _rows.get_children():
		_slide(row.get_child(1), delta)
	_beat_at = maxf(0.0, _beat_at - delta)
	var k := 1.0 + 0.16 * maxf(0.0, sin(clampf((1.0 - _beat_at) / 0.28, 0, 1) * PI)) if _last <= LAST and _last > 0 else 1.0
	_digits.pivot_offset = _digits.size / 2.0
	_digits.scale = Vector2(k, k)


func _line() -> void:
	var waiting := waits()
	var down: float = _left if waiting else raids[0].left if raids else NAN
	visible = (_here and (waiting or state.st == "wave")) or not raids.is_empty()
	if not visible:
		return
	var counts := not is_nan(down)
	for n: Control in [_what, _digits, _ways]:
		n.visible = counts
	if counts:
		var s := maxi(0, ceili(down))
		_what.text = I18n.text("siege.raid") if not waiting else I18n.text("siege.horde") if state.st == "prep" else I18n.text("siege.next", {"n": int(state.get("wave", 0)) + 1})
		_digits.text = "%d:%02d" % [s / 60, s % 60]
		_digits.add_theme_color_override("font_color", Color("ff5a3d") if s <= LAST else Glyphs.CREAM)
		if s <= LAST and s > 0 and s != _last:
			beat.emit()
			_beat_at = 1.0
		_last = s
	var wave: bool = state.st == "wave"
	_wave.visible = wave
	_bar.visible = wave
	_info.visible = waiting or wave
	if wave:
		_wave.text = I18n.text("siege.waveOf", {"n": state.wave, "all": state.waves})
		_bar.set_meta("want", float(state.left) / state.total if state.get("total") else 0.0)
		_bar.queue_redraw()
	var words: Array[String] = []
	if wave:
		words.append(I18n.text("siege.left", {"n": state.left}))
	words.append(I18n.text("siege.lives", {"n": state.get("lives", 0)}))
	_info.text = "  ·  ".join(words)
	while _rows.get_child_count() < bosses.size():
		var row := Lines.new()
		row.gap = 4
		row.centre = true
		row.mouse_filter = MOUSE_FILTER_IGNORE
		var title := Glyphs.label("", 32, 800, Glyphs.CREAM, true)
		title.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.set_meta("line", 32 * 1.1)
		row.add_child(title)
		row.add_child(_track(Vector2(640, 14), Glyphs.RED))
		_rows.add_child(row)
	for i in _rows.get_child_count():
		var row := _rows.get_child(i) as Control
		row.visible = i < bosses.size()
		if row.visible:
			(row.get_child(0) as Label).text = bosses[i].name
			row.get_child(1).set_meta("want", float(bosses[i].hp) / bosses[i].max)
			row.get_child(1).queue_redraw()


func _draw_ways() -> void:
	for a in _angles:
		_ways.draw_set_transform(_ways.size / 2.0, a)
		_ways.draw_colored_polygon([Vector2(0, -37), Vector2(13, -13), Vector2(-13, -13)], Glyphs.RED)
