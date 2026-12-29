class_name CommanderCard
extends PanelContainer
## The card of the commander on the world map (#150): his name and sign, what the horde does now, his habit and its counter when the players
## know them, and his last orders with their results.

const WIDE := 400.0
const ICONS: Dictionary[String, String] = {"assault": "bones", "cut": "roadblock", "nest": "nest", "left": "exit", "probe": "eye"}
const OLD := Color(1, 1, 1, 0.5)    ## without a link: the last news in grey

var lines: Array[String] = []       ## its texts, for the tests

var _seen := []
var _box := PeopleUi.column(3)


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	visible = false
	var back := Stage.flat(Color(16 / 255.0, 28 / 255.0, 20 / 255.0, 0.86), Glyphs.BRASS)
	back.border_width_right = 4
	for side: Array in [[SIDE_LEFT, 20], [SIDE_RIGHT, 18], [SIDE_TOP, 14], [SIDE_BOTTOM, 14]]:
		back.set_content_margin(side[0], side[1])
	add_theme_stylebox_override("panel", back)
	add_child(_box)


## True = its size is another one now. `from` = the module `commander` or null, `silent` = the link is gone.
func show_commander(from: Node, sectors: Sectors, silent: bool) -> bool:
	var on: bool = from != null and from.who != ""
	var key := []
	if on:
		key = [I18n.language, from.who, from.phase, from.known]
		for o: Object in from.orders:
			key.append([o.act, _names(sectors, o.at), o.result])      # the names come later than another language
	modulate = OLD if silent else Color.WHITE
	visible = on
	if key == _seen:
		return false
	_seen = key
	PeopleUi.empty(_box)
	lines.clear()
	if on:
		_fill(from, sectors)
	return true


static func _names(sectors: Sectors, at: Array[String]) -> String:
	return " – ".join(at.map(func(id: String) -> String: return sectors.rows[id].name if sectors.rows.has(id) else id))


func _fill(from: Node, sectors: Sectors) -> void:
	var head := PeopleUi.row(14)
	head.add_child(PeopleUi.icon(from.emblem(), 54, Glyphs.BRASS))
	var names := PeopleUi.column(0)
	names.size_flags_horizontal = SIZE_EXPAND_FILL
	head.add_child(names)
	_box.add_child(head)
	_line(I18n.text("cmd.leads"), 19, Glyphs.PAINT, names, WIDE - 68.0)
	PeopleUi.bold(_line(from.text("name"), 32, Glyphs.CREAM, names, WIDE - 68.0))
	_line(I18n.text("cmd.phase.%s" % from.phase) if I18n.has("cmd.phase.%s" % from.phase) else "", 22, Color("f2cf7a"))
	if from.known:
		_line(from.text("habit"), 22, Glyphs.CREAM)
		_part("check", from.text("counter"), Glyphs.BRASS)
	else:
		_line(I18n.text("cmd.unknown"), 22, Glyphs.PAINT)
	var rule := ColorRect.new()
	rule.color = Color(Glyphs.BRASS, 0.4)
	rule.custom_minimum_size.y = 2
	rule.mouse_filter = MOUSE_FILTER_IGNORE
	_box.add_child(rule)
	PeopleUi.bold(_line(I18n.text("cmd.orders"), 21, Glyphs.CREAM))
	if from.orders.is_empty():
		_line(I18n.text("cmd.none"), 20, Glyphs.PAINT)
	for o: Object in from.orders:
		var words := I18n.text("cmd.do.%s" % o.act, {"at": _names(sectors, o.at)})
		if o.result:
			words += " · " + I18n.text("cmd.res.%s" % o.result)
		_part(ICONS[o.act], words, Color("f2cf7a") if o.result == "now" else Glyphs.CREAM)


func _line(words: String, px: int, color: Color, into: Control = _box, wide := WIDE) -> Label:
	var n := PeopleUi.lines(words, px, wide, color)
	n.visible = words != ""
	into.add_child(n)
	lines.append(words)
	return n


func _part(icon: String, words: String, color: Color) -> void:
	var row := PeopleUi.row(9)
	var sign := PeopleUi.icon(icon, 22, color)
	sign.size_flags_vertical = SIZE_SHRINK_BEGIN
	row.add_child(sign)
	_box.add_child(row)
	_line(words, 20, color, row, WIDE - 31.0)
