class_name SectorHud
extends Lines
## The block of a sector at the top, in the place of the siege block: one line with the sign, the name and the time, and one with the next
## step. SectorWatch says what shows; the page writes a part again only when it changes.

const NAME_WIDE := 380.0           ## px: a longer name gets smaller, down to LEAST, then it ends with dots
const LEAST := 0.8
const TOP := 22.0                  ## px over the block; in an outer view of a vehicle there is only one small line at the rim
const GUARDS := 4
const LATE := 10                   ## s: the number gets red
## what shows -> the sign
const SIGNS: Dictionary[String, String] = {"warn": "threatened", "far": "threatened", "assault": "assault", "stage": "contested", "held": "held", "stand": "threatened"}

var marks := SectorMarks.new()
var narrow := false
var words: Array[String] = []      ## its texts from the left to the right, line by line: for the tests

var _seen := ""
var _line_seen := ""
var _state := {}
var _space := Control.new()
var _head := HBoxContainer.new()
var _sign := Control.new()
var _name: Label
var _skulls := HBoxContainer.new()
var _what: Label
var _digits: Label
var _ways := Control.new()
var _bar: Control
var _line := HBoxContainer.new()
var _angles: Array[float] = []
var _bosses := BossBars.new()


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	gap = 6
	centre = true
	visible = false
	_space.mouse_filter = MOUSE_FILTER_IGNORE
	_space.custom_minimum_size.y = TOP
	add_child(_space)
	_head.mouse_filter = MOUSE_FILTER_IGNORE
	_head.add_theme_constant_override("separation", 14)
	add_child(_head)
	_sign.mouse_filter = MOUSE_FILTER_IGNORE
	_sign.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_sign.size_flags_vertical = SIZE_SHRINK_CENTER
	_sign.draw.connect(func() -> void:
		if _state:
			var side := _sign.size.x / 2.0
			FrontSigns.sign(_sign, SIGNS.get(_state.kind, _state.get("st", "free")), Vector2(side, side), side * 0.78, _state.get("defence", 100)))
	_head.add_child(_sign)
	_name = _label(800)
	_skulls.mouse_filter = MOUSE_FILTER_IGNORE
	_skulls.add_theme_constant_override("separation", 2)
	_head.add_child(_skulls)
	_what = _label(600)
	_digits = _label(800)
	_ways.custom_minimum_size = Vector2(84, 84)
	_ways.mouse_filter = MOUSE_FILTER_IGNORE
	_ways.draw.connect(func() -> void:      # heads that stand apart round a dot: two near directions stay two arrows
		_ways.draw_circle(_ways.size / 2.0, 6.0, Color(0, 0, 0, 0.6), true, -1.0, true)
		_ways.draw_circle(_ways.size / 2.0, 4.0, Glyphs.CREAM, true, -1.0, true)
		for a in _angles:
			_ways.draw_set_transform(_ways.size / 2.0, a)
			_ways.draw_colored_polygon([Vector2(0, -44), Vector2(12, -17), Vector2(0, -20), Vector2(-12, -17)], Color(0, 0, 0, 0.6))
			_ways.draw_colored_polygon([Vector2(0, -40), Vector2(9, -19), Vector2(0, -23), Vector2(-9, -19)], FrontSigns.color("threatened")))
	add_child(_ways)
	_bar = Control.new()
	_bar.custom_minimum_size = Vector2(420, 8)
	_bar.mouse_filter = MOUSE_FILTER_IGNORE
	_bar.draw.connect(func() -> void: track(_bar, Vector2(420, 8), _state.get("part", 0.0)))
	add_child(_bar)
	_line.mouse_filter = MOUSE_FILTER_IGNORE
	_line.add_theme_constant_override("separation", 12)
	add_child(_line)
	add_child(_bosses)


func _label(weight: int) -> Label:
	var n := Glyphs.label("", 34, weight, Glyphs.CREAM, true)
	n.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_head.add_child(n)
	return n


static func track(on: Control, side: Vector2, part: float, color := Glyphs.CREAM) -> void:
	on.draw_rect(Rect2(Vector2.ZERO, side).grow(1.5), Color(0, 0, 0, 0.35))
	on.draw_rect(Rect2(Vector2.ZERO, side), Color(0, 0, 0, 0.7))
	on.draw_rect(Rect2(0, 0, side.x * clampf(part, 0.0, 1.0), side.y), color)


## `state` = what SectorWatch.look gives, {} = nothing.
func show_state(state: Dictionary) -> void:
	if state.get("rests", false) or state.get("kind") != "assault" and not state.get("boss"):
		_bosses.show_list([])
	var key := str(state.hash(), narrow, I18n.language, Options.opts.palette, Options.opts.freeColor, Options.opts.heldColor) if state else ""
	if key == _seen:
		return
	_seen = key
	_state = state
	visible = not state.is_empty()
	words.clear()
	if not visible:
		return
	var kind: String = state.kind
	var small := narrow or kind == "far"
	var px := 26 if small else 34
	_space.visible = not narrow
	_sign.custom_minimum_size = Vector2(px, px) * 1.35
	_sign.queue_redraw()
	_write_name(state.get("name", ""), px)
	_levels(state.level if kind == "held" else 0, px)
	_head.move_child(_digits, _head.get_child_count() - (2 if kind == "far" else 1))      # a far warning: the time, then the way
	var counts: bool = state.get("left", 0) > 0 or kind == "warn"
	for n: Label in ([_digits, _what] if kind == "far" else [_what, _digits]):
		if n == _what:
			_write(_what, _what_now(state), px)
		else:
			_write(_digits, Sectors.minutes(state.left) if counts else "", px + (0 if small else 12))
	_digits.add_theme_color_override("font_color", Glyphs.RED if counts and state.left <= LATE else Glyphs.CREAM)
	_ways.visible = state.has("from") and not narrow
	_bar.visible = state.has("part") and not narrow and not state.get("rests", false)
	_bar.queue_redraw()
	var parts := [] if narrow else _parts(state)
	_line.visible = not parts.is_empty()
	for p: Variant in parts:
		if p is String:
			words.append(p)
	if str(parts, I18n.language) != _line_seen:
		_line_seen = str(parts, I18n.language)
		Glyphs.fill(_line, parts.map(func(p: Variant) -> Variant: return _defence(p.defence) if p is Dictionary and p.has("defence") else p), 26, 32)


## The living bosses of the wave, each frame.
func show_bosses(list: Array) -> void:
	_bosses.show_list(list, narrow)


## The numbers of the living bosses of the counter attack that shows (SectorWatch), in the order in which they came.
func bosses_here() -> Array:
	return _state.get("boss", [])


func _write(n: Label, text: String, px: int) -> void:
	n.visible = text != ""
	if text:
		words.append(text)
		n.text = text
		n.add_theme_font_size_override("font_size", px)


func _write_name(name: String, px: int) -> void:
	_write(_name, name, px)
	if name == "":
		return
	var font := Glyphs.font(800)
	var wide := NAME_WIDE * px / 34.0
	var size_px := px
	while size_px > ceili(px * LEAST) and font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x > wide:
		size_px -= 1
	_name.add_theme_font_size_override("font_size", size_px)
	var text := name
	while text.length() > 4 and font.get_string_size(text if text == name else text + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x > wide:
		text = text.left(-1).strip_edges()
	_name.text = text if text == name else text + "…"


func _levels(n: int, px: int) -> void:
	_skulls.visible = n > 0
	if n and (_skulls.get_child_count() != n or _skulls.get_meta("px", 0) != px):
		_skulls.set_meta("px", px)
		var parts := []
		for i in n:
			parts.append(&"skull")
		Glyphs.fill(_skulls, parts, px, px * 0.8)


## The words beside the name.
static func _what_now(s: Dictionary) -> String:
	match s.kind:
		"enter":
			return I18n.text("war.st.%s" % s.st)
		"warn":
			return I18n.text("war.st.threatened")
		"stand":
			return I18n.text("war.stand")
		"far":
			return "%s · %s · %s" % [s.metres, I18n.text("war.walk", {"t": Sectors.minutes(s.walk)}), I18n.text("war.drive", {"t": Sectors.minutes(s.drive)})]
		"assault":
			if not s.has("wave"):
				return I18n.text("war.st.assault")
			return I18n.text("siege.next", {"n": s.wave + 1}) if s.rests else I18n.text("siege.waveOf", {"n": s.wave, "all": s.waves})
		"stage":
			return I18n.text("war.counter") if s.n == 4 else ""
	return ""


## The second line, as parts of Glyphs.controls.
static func _parts(s: Dictionary) -> Array:
	match s.kind:
		"warn":
			var out := [&"skull", I18n.text("war.chief")] if s.get("chief", false) else []
			return out + ([&"eye", I18n.text("war.lookout")] if s.get("lookout", false) else [])
		"enter":
			return _sign_of(s) if s.get("sign") else [FrontCard.gives(s.gives)] if s.gives else []
		"held":
			if s.get("post", false):
				return [&"post", I18n.text("war.post")]
			if s.get("nest", false):
				return [&"nest", I18n.text("war.nest")]
			if s.get("task"):      # the task shows before the fight begins
				return [&"panel" if s.task == "pump" else &"people", I18n.text("task.%s" % s.task)]
			return [I18n.text("war.%s" % (s.barred if s.barred else "find"))] + _sign_of(s)
		"assault":
			var out := [I18n.text("war.defence"), {"defence": s.defence}]
			var people: int = s.get("people", -1)
			for i in GUARDS if people >= 0 else 0:
				out.append({"icon": "stand", "cls": "" if i < people else "dim"})
			if s.has("lives"):
				out.append(I18n.text("siege.lives", {"n": s.lives}))
			elif s.get("alone", false):
				out.append(I18n.text("war.alone"))
			return out
		"stage":
			var more: Array = [I18n.text("war.more")] if s.get("full", false) else []      # a zombie waits for a free place
			if s.n == 2:
				if s.has("task"):
					return _task(s.task) + [I18n.text("task.short")] + s.holes.map(func(open: int) -> StringName: return &"hole" if open else &"holeShut") + more
				var out := [I18n.text("camp.source" if s.get("last", false) else "war.shut")]
				for open: int in s.holes:
					out.append(&"hole" if open else &"holeShut")
				if s.has("metres"):
					out.append(I18n.text("war.nearest", {"far": s.metres}))
				return out + more
			if s.n == 3:
				if s.wait > 0:
					return [&"flare", I18n.text("war.flareIn", {"t": Sectors.minutes(s.wait)})]
				if s.left <= 0:
					return [&"flare", I18n.text("war.flare")]
				return [I18n.text("war.brace")] + ([&"check", I18n.text("war.waits")] if s.ready else [])
			return [I18n.text("siege.lives", {"n": s.lives})] + more
	return []


## The task of stage 2 with its pictures: the switches with a tick when they are on, or the survivor and the gate.
static func _task(t: Dictionary) -> Array:
	var out: Array = []
	if t.k == "pump":
		for on: bool in t.on:
			out.append(&"check" if on else &"panel")
		out.append(I18n.text("task.pump"))
	else:
		out = [&"gate", I18n.text("task.go")] if t.step == "go" else [&"people", I18n.text("task.rescue")]
	return out + ([t.metres] if t.metres else [])


## What the horde did here last.
static func _sign_of(s: Dictionary) -> Array:
	return [StringName(FrontSigns.MARKS[s.sign]), I18n.text("war.sign.%s" % s.sign)] if s.get("sign") else []


func _defence(value: int) -> Control:
	var n := Control.new()
	n.mouse_filter = MOUSE_FILTER_IGNORE
	n.custom_minimum_size = Vector2(150, 10)
	n.size_flags_vertical = SIZE_SHRINK_CENTER
	n.draw.connect(func() -> void: track(n, Vector2(150, 10), value / 100.0))
	return n


## Each frame: the arrows show where they come from, for the feet and the yaw of the player.
func turn(feet: Vector3, yaw: float) -> void:
	if not visible or not _ways.visible:
		return
	_angles.clear()
	for p: Array in _state.from:
		_angles.append(yaw - atan2(-(p[0] - feet.x), -(p[2] - feet.z)))
	_ways.queue_redraw()
