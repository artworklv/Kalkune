class_name JournalCard
extends PanelContainer
## The notebook of the commander that the players found (#161), on the world map: what he heard and saw, the clues of two that show his command
## post, and the post. He does not know that a sound was a decoy; the players read it here.

const WIDE := 384.0
const LINES := 5
const INK := Color("2a2118")
const RED := Color("9c2f1c")
const ICONS: Dictionary[String, String] = {"probe": "eye", "fight": "bones", "sound": "sound"}

var lines: Array[String] = []

var _seen := []
var _box := PeopleUi.column(3)


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	visible = false
	var paper := Stage.flat(Color("d9cba4"), Color("5c4326"))
	paper.border_width_left = 14      # the back of the notebook
	paper.shadow_color = Color(0, 0, 0, 0.45)
	paper.shadow_size = 8
	for side: Array in [[SIDE_LEFT, 28], [SIDE_RIGHT, 18], [SIDE_TOP, 12], [SIDE_BOTTOM, 14]]:
		paper.set_content_margin(side[0], side[1])
	add_theme_stylebox_override("panel", paper)
	add_child(_box)


## True = its size is another one now.
func show_journal(from: Node, sectors: Sectors, silent: bool) -> bool:
	var on: bool = from != null and from.who != "" and (from.saw or from.clues or from.post)
	visible = on
	modulate = CommanderCard.OLD if silent else Color.WHITE
	if on:
		Wars.load_pictures()
	var key := [on, I18n.language, Wars.ready()]
	if on:
		key += [from.clues, _name(sectors, from.post)]
		for x: Dictionary in _last(from):
			key.append(_words(from, sectors, x))
	if key == _seen:
		return false
	_seen = key
	PeopleUi.empty(_box)
	lines.clear()
	if on:
		_fill(from, sectors)
	return true


static func _last(from: Node) -> Array:
	var out: Array = from.saw.slice(-LINES)
	out.reverse()      # the newest first
	return out


static func _name(sectors: Sectors, id: String) -> String:
	var s := sectors.row(id)
	return s.name if s else id


static func _words(from: Node, sectors: Sectors, x: Dictionary) -> String:
	var out := "%s · %s" % [_name(sectors, x.s), I18n.text("cmd.by.%s" % x.by) if I18n.has("cmd.by.%s" % x.by) else x.by]
	if x.get("seen") and I18n.has("cmd.seen.%s" % x.seen):
		out += ", " + I18n.text("cmd.seen.%s" % x.seen)
	if x.get("decoy", false):
		out += ". " + I18n.text("cmd.decoy")
	return out + " · " + from.ago(x.at)


func _fill(from: Node, sectors: Sectors) -> void:
	var head := PeopleUi.row(10)
	_box.add_child(head)
	if Wars.ready():
		var picture := Stage.picture(Wars.picture("journal"))
		picture.custom_minimum_size = Vector2(106, 60)
		head.add_child(picture)
	var title := PeopleUi.bold(PeopleUi.label(I18n.text("cmd.journal"), 25, 800, INK))
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	head.add_child(title)
	lines.append(title.text)
	for i in 2:
		head.add_child(PeopleUi.icon("post", 30, RED if i < from.clues else Color(INK, 0.25)))
	if from.post:
		_line(I18n.text("cmd.postAt", {"at": _name(sectors, from.post)}), 21, RED, true)
		_line(I18n.text("cmd.postDo"), 19, INK)
	else:
		_line(I18n.text("cmd.clues", {"n": from.clues}), 19, INK)
	for x: Dictionary in _last(from):
		var row := PeopleUi.row(8)
		var sign := PeopleUi.icon(ICONS.get(x.by, "eye"), 20, INK)
		sign.size_flags_vertical = SIZE_SHRINK_BEGIN
		row.add_child(sign)
		_box.add_child(row)
		_line(_words(from, sectors, x), 18, RED if x.get("decoy", false) else INK, false, row, WIDE - 28.0)


func _line(words: String, px: int, color: Color, bold := false, into: Control = _box, wide := WIDE) -> void:
	var n := PeopleUi.lines(words, px, wide, color)
	if bold:
		PeopleUi.bold(n)
	into.add_child(n)
	lines.append(words)
