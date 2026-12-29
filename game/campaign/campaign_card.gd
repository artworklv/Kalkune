class_name CampaignCard
extends PanelContainer
## How far the war is, on the world map (#162): the safe sectors of those that open the final operation, what to do next, the gate, the peace.

const WIDE := 400.0

var lines: Array[String] = []       ## its texts, for the tests

var _seen := []
var _box := PeopleUi.column(4)


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	visible = false
	var back := Stage.flat(Color(16 / 255.0, 28 / 255.0, 20 / 255.0, 0.86), Glyphs.BRASS)
	back.border_width_right = 4
	for side: Array in [[SIDE_LEFT, 20], [SIDE_RIGHT, 18], [SIDE_TOP, 12], [SIDE_BOTTOM, 14]]:
		back.set_content_margin(side[0], side[1])
	add_theme_stylebox_override("panel", back)
	add_child(_box)


## The words of the state: [the head, what to do, true = it is urgent].
static func content(from: Node, number: int) -> Array:
	var with := {"gate": from.gate_name(), "t": Sectors.span(from.peace_left())}
	match from.st:
		"open":
			return [I18n.text("camp.op"), I18n.text("camp.openSub", with), true]
		"runs":
			return [I18n.text("camp.op"), I18n.text("camp.runsSub", with), true]
		"shut":
			return [I18n.text("camp.op"), I18n.text("camp.shut", with), true]
		"won":
			return [I18n.text("camp.peace"), I18n.text("camp.peaceLeft", with) if from.peace_left() > 0.0 else I18n.text("camp.peaceOver"), false]
	return [I18n.text("camp.war", {"n": number}), I18n.text("camp.task.%s" % from.task) if I18n.has("camp.task.%s" % from.task) else "", false]


## True = its size is another one now.
func show_campaign(from: Node, number: int, silent: bool) -> bool:
	visible = from != null and from.st != ""
	modulate = CommanderCard.OLD if silent else Color.WHITE
	var key := [visible] + ([from.st, from.safe, from.need] + content(from, number) if visible else [])
	if key == _seen:
		return false
	_seen = key
	PeopleUi.empty(_box)
	lines.clear()
	if visible:
		_fill(from, content(from, number))
	return true


func _fill(from: Node, words: Array) -> void:
	var head := PeopleUi.row(10)
	_box.add_child(head)
	head.add_child(PeopleUi.icon("shield" if from.st in ["war", "won"] else "flare", 30, Glyphs.BRASS))
	var title := _line(words[0], 26, Color("f2cf7a") if words[2] else Glyphs.CREAM, head, 0.0)
	PeopleUi.bold(title)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	if from.st == "war":
		_line("%d / %d" % [from.safe, from.need], 26, Glyphs.CREAM, head, 0.0)
		var bar := Control.new()      # one box for each sector
		bar.mouse_filter = MOUSE_FILTER_IGNORE
		bar.custom_minimum_size = Vector2(WIDE, 12)
		bar.draw.connect(func() -> void:
			var wide: float = (WIDE - 3.0 * (from.need - 1)) / maxf(1.0, from.need)
			for i in int(from.need):
				bar.draw_rect(Rect2(i * (wide + 3.0), 0, wide, 12), Glyphs.CREAM if i < from.safe else Color(1, 1, 1, 0.16)))
		_box.add_child(bar)
		_line(I18n.text("camp.how", {"m": from.need}), 19, Glyphs.PAINT)
	_line(words[1], 21, Glyphs.CREAM if words[2] else Glyphs.PAINT)


func _line(words: String, px: int, color: Color, into: Control = _box, wide := WIDE) -> Label:
	var n := PeopleUi.lines(words, px, wide, color) if wide > 0.0 else PeopleUi.label(words, px, 600, color)
	n.visible = words != ""
	into.add_child(n)
	lines.append(words)
	return n
