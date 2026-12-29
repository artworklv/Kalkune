class_name GuideStart
extends VBoxContainer
## The first visit: five pictures with the main keys over the running game. The keys work under it, and the first one closes it.

const SIDE := Vector2(300, 170)
const LONGEST := 14.0             ## s
const READS := 1.0                ## s: a key that he still holds from the menu does not close it

var open := false
var left := 0.0

var _row := HBoxContainer.new()
var _foot: Label


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	add_theme_constant_override("separation", 14)
	visible = false
	modulate.a = 0.0
	_row.mouse_filter = MOUSE_FILTER_IGNORE
	_row.add_theme_constant_override("separation", 14)
	add_child(_row)
	_foot = PeopleUi.label("", 24, 600, Glyphs.CREAM, true)
	_foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_foot)


func begin() -> void:
	for n in _row.get_children():
		_row.remove_child(n)
		n.queue_free()
	for id in Guide.START:
		_row.add_child(_cell(id))
	_foot.text = I18n.text("guide.start", {"key": "Esc"})
	open = true
	left = LONGEST


func _cell(id: String) -> Control:
	var box := Stage.flat(Color(StartPage.NIGHT, 0.9), Color(Glyphs.BRASS, 0.55), 3, 4)
	box.set_content_margin_all(3)
	var all := PeopleUi.column(8)
	all.add_child(Guide.image_rect(id, SIDE))
	var head := PeopleUi.row(6)
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	for n in Guide.keycaps(id, 26):
		head.add_child(n)
	all.add_child(head)
	var title := PeopleUi.bold(PeopleUi.label(Guide.title(id), 27, 800, Glyphs.CREAM))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	all.add_child(title)
	var foot := Control.new()
	foot.mouse_filter = MOUSE_FILTER_IGNORE
	foot.custom_minimum_size.y = 4
	all.add_child(foot)
	return PeopleUi.panel(box, all)


func close() -> void:
	open = false


func pressed() -> void:
	if open and left < LONGEST - READS:
		close()


func step(delta: float, shows: bool) -> void:
	if open and shows:
		left -= delta
		if left <= 0.0:
			close()
	modulate.a = move_toward(modulate.a, 1.0 if open else 0.0, delta / 0.25)
	visible = shows and modulate.a > 0.0
