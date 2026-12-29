class_name QuestPage
extends CanvasLayer
## What the screen shows of the missions: two cards at the left, the marks in the view, a line of a survivor or of the radio, the
## war report (quests.js). The texts of the server are plain data: labels, no markup.

const REPORT := 12.0             ## s
const FRAME := 0.25              ## s: a longer frame was a stop of the page, and nobody read then
const SLIDE := 80.0              ## px: so far the paper comes from the right
const SAY := 6.5
const SMALL := 20
const EVENT := Color("f0c24a")
const LOW := 250.0               ## px over the lower edge: the body and the speed of the player
const BLEEDS := 40.0             ## s from the fall of a survivor to his death

var world: World

var _view := Control.new()
var _board := Control.new()        ## all but the marks: it has the size of the HUD (`menu.hud_scale`)
var _marks := Control.new()
var _cards := PeopleUi.column(14)
var _card_of: Dictionary[int, PanelContainer] = {}
var _clock_of: Dictionary[int, Label] = {}
var _far_of: Dictionary[int, Label] = {}
var _event: PanelContainer           ## the card of the module `local`, below the missions
var _say := PeopleUi.row(10)
var _say_for := 0.0
var _report: PanelContainer
var _report_for := 0.0
var _pins: Array[Array] = []           ## [place, colour, distance, over it] of this frame


func _init(game: World) -> void:
	world = game
	layer = 2                  # over the HUD, under the pages of the menu
	_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_view)
	_marks.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marks.draw.connect(_draw_marks)
	_view.add_child(_marks)
	_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.add_child(_board)
	_cards.position = Vector2(50, 270)
	_board.add_child(_cards)
	_say.alignment = BoxContainer.ALIGNMENT_CENTER
	_dock(_say, Vector2(0.5, 1.0), Vector2(-500, -170), Vector2(500, -96))
	_say.modulate.a = 0.0


func _dock(n: Control, at: Vector2, from: Vector2, to: Vector2) -> void:
	n.anchor_left = at.x
	n.anchor_right = at.x
	n.anchor_top = at.y
	n.anchor_bottom = at.y
	n.offset_left = from.x
	n.offset_top = from.y
	n.offset_right = to.x
	n.offset_bottom = to.y
	_board.add_child(n)


func _ready() -> void:
	get_viewport().size_changed.connect(fit)
	fit()


## The size of the HUD: its option, and larger letters in a small window.
func fit() -> void:
	var menu := world.module(&"menu") if world else null
	var z: float = menu.hud_scale if menu else 1.0
	_board.scale = Vector2(z, z)
	_board.size = _view.get_viewport_rect().size / z


# ---------------------------------------------------------------- the cards

## The server writes `{use}` for the key that uses things: each player has his own.
static func keyed(text: String) -> String:
	return text.replace("{use}", Binds.action_label(&"use"))


## The story of a mission: cream and slanted.
static func _story(text: String) -> Label:
	var n := PeopleUi.lines(text, 24, 409.0, Color("f0e4bd"), true)
	var font := FontVariation.new()
	font.base_font = Glyphs.font()
	font.variation_transform = Transform2D(Vector2(1, 0), Vector2(0.2, 1), Vector2.ZERO)
	n.add_theme_font_override("font", font)
	return n


## The cards from the top: [mission, m to its goal, who has the load ("" = nobody)]. A card stays until `drop_card`.
func show_cards(rows: Array[Array]) -> void:
	var ids := rows.map(func(row: Array) -> int: return row[0].id)
	for id: int in _card_of.keys():
		if id not in ids:
			drop_card(id)
	for i in rows.size():
		var id: int = ids[i]
		if not _card_of.has(id):
			_draw_card(rows[i][0], rows[i][2])
		_cards.move_child(_card_of[id], i)
		if _far_of.has(id):
			_far_of[id].text = I18n.text("dist", {"n": roundi(rows[i][1])}) if is_finite(rows[i][1]) else ""
	_fit_event()


func _clock(q: Quests.Quest) -> Label:
	var time := PeopleUi.label("" if is_nan(q.left) else PeopleUi.clock(q.left), 28, 800, PeopleUi.RED if q.left < 15.0 else PeopleUi.TEXT, true)
	_clock_of[q.id] = time
	return time


## The mission of others: one line that is as wide as its words.
func _other_card(q: Quests.Quest) -> Control:
	var title := str(q.data.title)
	if q.over > 0.0:
		return PeopleUi.bold(PeopleUi.label("%s: %s" % [I18n.text("quest.done" if q.ok else "quest.failed"), title], 28, 800, PeopleUi.TEXT, true))
	var row := PeopleUi.row()
	row.add_child(PeopleUi.bold(PeopleUi.label(title, 28, 800, PeopleUi.TEXT, true)))
	_far_of[q.id] = PeopleUi.label("", 28, 600, PeopleUi.TEXT, true)
	row.add_child(_far_of[q.id])
	row.add_child(_clock(q))
	return row


func _own_card(q: Quests.Quest, carries: String) -> Control:
	var box := PeopleUi.column(4)
	if q.over > 0.0:
		box.add_child(PeopleUi.bold(PeopleUi.lines("%s: %s" % [I18n.text("quest.done" if q.ok else "quest.failed"), q.data.title], 28, 409.0, PeopleUi.TEXT, true)))
		box.add_child(PeopleUi.lines(q.end_text, 24, 409.0, PeopleUi.TEXT, true))
		if q.reward:
			box.add_child(PeopleUi.lines(I18n.text("quest.reward", {"r": q.reward}), SMALL, 409.0, PeopleUi.TEXT, true))
	else:
		var s := q.step
		var head := PeopleUi.row()
		var title := PeopleUi.bold(PeopleUi.lines(str(q.data.title), 28, 320.0, PeopleUi.TEXT, true))
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(title)
		head.add_child(_clock(q))
		box.add_child(head)
		if q.story > 0.0:
			box.add_child(_story(keyed(str(q.data.text))))
		box.add_child(PeopleUi.lines(keyed(str(s.get("text", ""))), 24, 409.0, PeopleUi.TEXT, true))
		var more: Array[String] = []
		if s.get("quiet", false):
			more.append(I18n.text("quest.quiet"))
		if int(s.get("need") if s.get("need") != null else 0) > 1:
			more.append("%d / %d" % [int(s.have) if s.get("have") != null else 0, int(s.need)])
		if carries:
			more.append(carries)
		if more:
			box.add_child(PeopleUi.lines(" · ".join(more), SMALL, 409.0, PeopleUi.TEXT, true))
	return box


func _draw_card(q: Quests.Quest, carries: String) -> void:
	var edge := PeopleUi.BRASS if q.mine else PeopleUi.CREAM
	if q.over > 0.0:
		edge = PeopleUi.GREEN if q.ok else PeopleUi.RED
	var card := PeopleUi.panel(PeopleUi.plate(Color.TRANSPARENT, edge), _own_card(q, carries) if q.mine else _other_card(q))
	card.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_card_of[q.id] = card
	_cards.add_child(card)


func drop_card(id: int) -> void:
	if _card_of.has(id):
		_cards.remove_child(_card_of[id])
		_card_of[id].queue_free()
		_card_of.erase(id)
	_clock_of.erase(id)
	_far_of.erase(id)


## The small card of an event at the front: {icon, title, text, more, mood ("", win, bad)}; {} = none. It lies below the missions, and it stays
## away when they leave no place for it.
func show_event(card: Dictionary) -> void:
	if _event:
		_cards.remove_child(_event)
		_event.queue_free()
		_event = null
	if card.is_empty():
		return
	var box := PeopleUi.column(3)
	var head := PeopleUi.row(10)
	head.add_child(PeopleUi.icon(card.icon, 30, EVENT))
	head.add_child(PeopleUi.bold(PeopleUi.lines(card.title, 25, 330.0, PeopleUi.TEXT, true)))
	box.add_child(head)
	box.add_child(PeopleUi.lines(card.text, 22, 370.0, PeopleUi.TEXT, true))
	if card.more:
		box.add_child(PeopleUi.lines(card.more, SMALL, 370.0, PeopleUi.TEXT, true))
	_event = PeopleUi.panel(PeopleUi.plate(Color.TRANSPARENT, {"win": PeopleUi.GREEN, "bad": PeopleUi.RED}.get(card.mood, EVENT)), box)
	_event.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_cards.add_child(_event)
	_fit_event()


func _fit_event() -> void:
	if _event:
		var high := _event.get_combined_minimum_size().y
		for id in _card_of:
			high += _card_of[id].get_combined_minimum_size().y + 14.0
		_event.visible = _cards.position.y + high < _board.size.y - LOW


func tick(q: Quests.Quest) -> void:
	var time: Label = _clock_of.get(q.id)
	if time:
		time.text = PeopleUi.clock(q.left)
		time.add_theme_color_override("font_color", PeopleUi.RED if q.left < 15.0 else PeopleUi.TEXT)


# ---------------------------------------------------------------- lines and the war report

## Somebody speaks now.
func speaks() -> bool:
	return _say_for > 0.0


## `sign` = the pictogram of who speaks, "" = none.
func show_line(who: String, text: String, radio: bool, sign := "") -> void:
	PeopleUi.empty(_say)
	if radio:
		_say.add_child(PeopleUi.icon("radio", 34, PeopleUi.CREAM))
	if sign:
		_say.add_child(PeopleUi.icon(sign, 34, PeopleUi.CREAM))
	var name_ := PeopleUi.bold(PeopleUi.label(who + ":", 27, 800, Color("e8d9ae"), true))
	_say.add_child(name_)
	var words := keyed(text)
	var wide := Glyphs.font().get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, 27).x + 8.0
	_say.add_child(PeopleUi.lines(words, 27, minf(wide, 900.0 - name_.get_combined_minimum_size().x), PeopleUi.TEXT, true))
	var hud := world.module(&"hud")
	if hud and hud.has_method("say"):
		hud.say("%s: %s" % [who, words])
	_say_for = SAY + text.length() / 30.0


func show_report(title: String, items: Array) -> void:
	if _report:
		_report.queue_free()
	var box := PeopleUi.column()
	var head := PeopleUi.bold(PeopleUi.lines(title, 32, 382.0, PeopleUi.INK))
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(head)
	var rule := ColorRect.new()
	rule.color = PeopleUi.INK
	rule.custom_minimum_size.y = 3
	box.add_child(rule)
	for item: Variant in items:
		box.add_child(PeopleUi.lines("•  " + str(item), 21, 382.0, PeopleUi.INK))
	_report = PeopleUi.panel(PeopleUi.plate(PeopleUi.PAPER, Color.TRANSPARENT, SIDE_LEFT, 0, Vector4(24, 18, 24, 18)), box)
	_report.rotation = deg_to_rad(-1.2)
	_report.modulate.a = 0.0
	_report.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_dock(_report, Vector2.ONE, Vector2(-490, -330), Vector2(-60, -330))
	_report_for = REPORT


# ---------------------------------------------------------------- the marks

## The marks of this frame: [place in the world, colour], `true` = the mark and its text stay over the place: they do not hide it, and the s
## that a wounded person has to live (0 = nobody knows).
func show_marks(list: Array[Array]) -> void:
	_pins.clear()
	var camera := get_viewport().get_camera_3d()
	if camera:
		for m in list:
			_pins.append([m[0], m[1], roundi((m[0] as Vector3).distance_to(camera.global_position)), m.size() > 2 and m[2], m[3] if m.size() > 3 else 0.0])
	_marks.queue_redraw()


## Where the place shows on the screen: [point, true = it is outside: the mark lies at the edge].
static func pin(camera: Camera3D, at: Vector3, size: Vector2) -> Array:
	var p := camera.global_transform.affine_inverse() * at
	var half := tan(deg_to_rad(camera.fov) / 2.0)
	var deep := maxf(absf(p.z), 0.001)
	var x := p.x / (deep * half * size.x / size.y)
	var y := p.y / (deep * half)
	if p.z > 0.0:                  # behind: at the lower edge
		y = -absf(y) - 1.0
	var k := maxf(maxf(absf(x) / 0.93, absf(y) / 0.86), 1.0)
	return [Vector2((x / k + 1.0) * size.x / 2.0, (1.0 - y / k) * size.y / 2.0), k > 1.0]


## The parts of the screen that a mark must not cover: those of the HUD, the cards and a line of somebody who speaks.
func areas(guide := true) -> Array[Rect2]:
	var hud := world.module(&"hud") if world else null
	var out: Array[Rect2] = []
	if hud and hud.has_method("areas"):
		out = hud.areas(guide)
	for card: PanelContainer in _card_of.values():
		out.append(card.get_global_rect())
	if _event and _event.visible:
		out.append(_event.get_global_rect())
	if _say.modulate.a > 0.05:
		for n: Control in _say.get_children():
			out.append(n.get_global_rect())
	if _report:
		out.append(_report.get_global_rect())
	return out


func _draw_marks() -> void:
	var camera := get_viewport().get_camera_3d()
	var font := _marks.get_theme_default_font()
	var px := Stage.page_px(_marks)
	if _pins.is_empty():
		return
	var parts := areas()
	for m in _pins:
		var at := pin(camera, m[0], _marks.size)
		var over: bool = m[3] and not at[1]
		if over:
			at[0].y -= 14.0 * px
		var text := I18n.text("dist", {"n": m[2]})
		if m[4] > 0.0:
			text = "%s · %s" % [I18n.text("squad.seconds", {"n": ceili(m[4])}), text]
		var half := maxf(13.0, font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x / 2.0 + 3.0)
		var ring := 10.0 if m[4] > 0.0 else 0.0
		var box := Rect2(Vector2(-half, -36.0 if over else -13.0 - ring) * px, Vector2(2.0 * half, 49.0 + 2.0 * ring) * px)
		at[0] = MarkPlace.clear_of(at[0], box, parts, _marks.size)
		if at[1]:
			parts.append(Rect2(at[0] + box.position, box.size))      # two goals behind the player: two marks side by side
		_marks.draw_set_transform(at[0], PI / 4.0, Vector2(px, px))
		_marks.draw_rect(Rect2(-9, -9, 18, 18), PeopleUi.INK)
		_marks.draw_rect(Rect2(-7, -7, 14, 14), PeopleUi.CREAM if at[1] else m[1])
		_marks.draw_set_transform(at[0], 0.0, Vector2(px, px))
		if m[4] > 0.0:                      # a ring that runs out, and the time beside it
			_marks.draw_arc(Vector2.ZERO, 17.0, 0.0, TAU, 40, Color(0, 0, 0, 0.55), 6.0, true)
			_marks.draw_arc(Vector2.ZERO, 17.0, -PI / 2.0, -PI / 2.0 + TAU * minf(1.0, m[4] / BLEEDS), 40, m[1], 3.5, true)
		var line := Vector2(-60, -18 if over else 40 if m[4] > 0.0 else 30)
		_marks.draw_string_outline(font, line, text, HORIZONTAL_ALIGNMENT_CENTER, 120, 17, 5, Color(0, 0, 0, 0.8))
		_marks.draw_string(font, line, text, HORIZONTAL_ALIGNMENT_CENTER, 120, 17, PeopleUi.TEXT)
	_marks.draw_set_transform(Vector2.ZERO)


# ---------------------------------------------------------------- the frame

## `reads` = nothing lies over the picture: no map, no page of another module.
func step(delta: float, shows: bool, reads := true) -> void:
	_view.visible = shows
	_say_for -= delta
	_say.modulate.a = move_toward(_say.modulate.a, 1.0 if _say_for > 0.0 else 0.0, delta / 0.4)
	if _report and shows and reads:            # under a menu or the map and in a hidden tab its time stands still
		_report_for -= minf(delta, FRAME)
		_report.modulate.a = move_toward(_report.modulate.a, 1.0 if _report_for > 0.0 else 0.0, delta / 0.6)
		var by := SLIDE * (1.0 - smoothstep(0.0, 1.0, _report.modulate.a))
		_report.offset_left = -490.0 + by
		_report.offset_right = -60.0 + by
		if _report_for < -1.0:
			_report.queue_free()
			_report = null


func clear() -> void:
	for id: int in _card_of.keys():
		drop_card(id)
	show_event({})
	_say_for = 0.0
	if _report:
		_report.queue_free()
		_report = null
	_pins.clear()
	_marks.queue_redraw()
