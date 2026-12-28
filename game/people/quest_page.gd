class_name QuestPage
extends CanvasLayer
## What the screen shows of the people: the talk, the cards of the quests at the left, the marks in the view, the vote, a line in
## the yard or on the radio, the newspaper (quests.js). The texts of the server are plain data: labels, no markup.

const LETTERS := 55.0            ## letters of a line in a second
const NEWS := 16.0               ## s
const SAY := 6.5
const LONGEST := 200             ## letters of an own line
const SMALL := 20

signal answered(body: Dictionary)      ## {choice} or {text}
signal typing(on: bool)

var talk := {}                   ## {npc, text, shown, choices, wait}; {} = none
var world: World

var _view := Control.new()
var _board := Control.new()        ## all but the marks: it has the size of the HUD (`menu.hud_scale`)
var _marks := Control.new()
var _cards := PeopleUi.column(14)
var _card_of: Dictionary[int, PanelContainer] = {}
var _clock_of: Dictionary[int, Label] = {}
var _vote: PanelContainer
var _say := PeopleUi.row(10)
var _say_for := 0.0
var _news: PanelContainer
var _news_for := 0.0
var _talk: PanelContainer
var _line: Label
var _input := LineEdit.new()
var _pins: Array[Array] = []           ## [place, colour, distance] of this frame
var _dots := 0.0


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
	_input.visible = false
	_input.max_length = LONGEST
	_input.text_submitted.connect(_on_text)
	_input.context_menu_enabled = false
	_input.add_theme_font_size_override("font_size", 27)
	_input.add_theme_color_override("font_color", PeopleUi.DARK)
	_input.add_theme_color_override("caret_color", PeopleUi.DARK)
	_input.add_theme_color_override("font_placeholder_color", Color(PeopleUi.DARK, 0.55))
	for style: String in ["normal", "focus"]:
		_input.add_theme_stylebox_override(style, PeopleUi.plate(PeopleUi.CREAM, Color.TRANSPARENT, SIDE_LEFT, 0, Vector4(14, 10, 14, 10)))
	var model := PeopleUi.label("", 27)
	if model.has_theme_font_override("font"):
		_input.add_theme_font_override("font", model.get_theme_font("font"))
	model.free()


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


# ---------------------------------------------------------------- the talk

func open_talk(npc: int) -> void:
	talk = {"npc": npc, "text": "", "shown": 0.0, "choices": [], "wait": true}


## Shows the talk; `who`, `role` = the person.
func draw_talk(who: String, role: String) -> void:
	var writes := is_typing()
	_close_talk()
	if talk.is_empty():
		stop_typing()
		return
	var box := PeopleUi.column(10)
	var head := PeopleUi.row()
	head.add_child(PeopleUi.label(who, 32, 800))
	var part := PeopleUi.label(role, SMALL)
	part.modulate.a = 0.75
	head.add_child(part)
	box.add_child(head)
	_line = PeopleUi.lines("", 27, 836.0)
	_line.custom_minimum_size.y = 74.0
	box.add_child(_line)
	for i: int in talk.choices.size():
		var row := PeopleUi.row()
		row.add_child(Glyphs.keycap(str(i + 1), 24))
		row.add_child(PeopleUi.lines(str(talk.choices[i]), 27, 770.0))
		box.add_child(row)
	_input.placeholder_text = I18n.text("talk.input")
	_hold_input(box)
	var n: int = talk.choices.size()
	var foot := PeopleUi.lines("%s · %s" % [I18n.text("talk.keys", {"a": "1–%d" % n if n else "1", "e": Binds.action_label(&"use")}), I18n.text("talk.ai")], SMALL, 836.0)
	foot.modulate.a = 0.75
	box.add_child(foot)
	_talk = PeopleUi.panel(PeopleUi.plate(PeopleUi.DARK, PeopleUi.CREAM, SIDE_TOP, 5, Vector4(32, 24, 32, 24)), box)
	_talk.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_dock(_talk, Vector2(0.5, 1.0), Vector2(-450, -150), Vector2(450, -150))
	if writes:           # the news of the people draw the talk again: his words and the cursor stay
		_input.grab_focus()


func _hold_input(box: Node) -> void:
	if _input.get_parent():
		_input.reparent(box, false)
	else:
		box.add_child(_input)


func _close_talk() -> void:
	_hold_input(_board)
	if _talk:
		_talk.queue_free()
		_talk = null
	_line = null


func end_talk() -> void:
	stop_typing()
	talk = {}
	_close_talk()


## The player writes his own words.
func start_typing() -> void:
	if talk.is_empty() or talk.wait or _input.visible:
		return
	_input.visible = true
	_input.text = ""
	typing.emit(true)
	_input.grab_focus()


func stop_typing() -> void:
	if not _input.visible:
		return
	_input.visible = false
	_input.release_focus()
	typing.emit(false)


func is_typing() -> bool:
	return _input.visible


func _on_text(text: String) -> void:
	stop_typing()
	if not text.strip_edges().is_empty():
		answered.emit({"text": text.strip_edges()})


# ---------------------------------------------------------------- the quests

## The server writes `{use}` for the key that uses things: each player has his own.
static func keyed(text: String) -> String:
	return text.replace("{use}", Binds.action_label(&"use"))


## The story of a journey: cream and slanted.
static func _story(text: String) -> Label:
	var n := PeopleUi.lines(text, 24, 409.0, Color("f0e4bd"), true)
	var font := FontVariation.new()
	font.base_font = Glyphs.font()
	font.variation_transform = Transform2D(Vector2(1, 0), Vector2(0.2, 1), Vector2.ZERO)
	n.add_theme_font_override("font", font)
	return n

## The card of a quest. `carries`: who has the load ("" = nobody).
func draw_card(q: Quests.Quest, carries: String) -> void:
	drop_card(q.id, false)
	var event: bool = q.data.get("all", false)
	var mine: bool = q.data.get("mine", false)
	var box := PeopleUi.column(4)
	var edge := PeopleUi.BRASS if event else PeopleUi.CREAM
	if q.over > 0.0:
		edge = PeopleUi.GREEN if q.ok else PeopleUi.RED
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
		var time := PeopleUi.label("" if is_nan(q.left) else PeopleUi.clock(q.left), 28, 800, PeopleUi.RED if q.left < 15.0 else PeopleUi.TEXT, true)
		_clock_of[q.id] = time
		head.add_child(time)
		box.add_child(head)
		if q.story > 0.0:
			box.add_child(_story(keyed(str(q.data.text))))
		box.add_child(PeopleUi.lines(keyed(str(s.get("text", "") if mine or not event else q.data.text)), 24, 409.0, PeopleUi.TEXT, true))
		var more: Array[String] = []
		if s.get("quiet", false):
			more.append(I18n.text("quest.quiet"))
		if int(s.get("need") if s.get("need") != null else 0) > 1:
			more.append("%d / %d" % [int(s.have) if s.get("have") != null else 0, int(s.need)])
		if carries:
			more.append(carries)
		if event:
			more.append(I18n.text("quest.leave" if mine else "quest.join", {"key": Binds.action_label(&"take_part")}))
		if more:
			box.add_child(PeopleUi.lines(" · ".join(more), SMALL, 409.0, PeopleUi.TEXT, true))
	var card := PeopleUi.panel(PeopleUi.plate(Color.TRANSPARENT, edge), box)
	card.custom_minimum_size.x = 430.0
	_card_of[q.id] = card
	_cards.add_child(card)
	var order := _card_of.keys()
	order.sort()
	_cards.move_child(card, order.find(q.id))


func drop_card(id: int, _over := true) -> void:
	if _card_of.has(id):
		_cards.remove_child(_card_of[id])
		_card_of[id].queue_free()
		_card_of.erase(id)
	_clock_of.erase(id)


func tick(q: Quests.Quest) -> void:
	var time: Label = _clock_of.get(q.id)
	if time:
		time.text = PeopleUi.clock(q.left)
		time.add_theme_color_override("font_color", PeopleUi.RED if q.left < 15.0 else PeopleUi.TEXT)


func draw_vote(q: Quests.Quest) -> void:
	if _vote:
		_vote.queue_free()
		_vote = null
	if q == null:
		return
	var box := PeopleUi.column()
	box.add_child(PeopleUi.bold(PeopleUi.lines(str(q.step.text), 24, 412.0)))
	for i: int in q.step.options.size():
		var row := PeopleUi.row()
		row.add_child(Glyphs.keycap(str(7 + i), 22))
		row.add_child(PeopleUi.lines(str(q.step.options[i]), 24, 350.0, PeopleUi.BRASS if q.voted == i else PeopleUi.TEXT))
		box.add_child(row)
	var s := q.step
	box.add_child(PeopleUi.label(I18n.text("quest.votes", {"n": "%d / %d" % [int(s.have) if s.get("have") != null else 0, int(s.need) if s.get("need") != null else 1]}), SMALL))
	_vote = PeopleUi.panel(PeopleUi.plate(Color(PeopleUi.DARK, 0.85), Color.TRANSPARENT, SIDE_LEFT, 0, Vector4(24, 20, 24, 20)), box)
	_dock(_vote, Vector2(1.0, 0.46), Vector2(-520, 0), Vector2(-60, 0))


# ---------------------------------------------------------------- lines and news

func show_line(who: String, text: String, radio: bool) -> void:
	PeopleUi.empty(_say)
	if radio:
		_say.add_child(PeopleUi.icon("radio", 34, PeopleUi.CREAM))
	var name_ := PeopleUi.bold(PeopleUi.label(who + ":", 27, 800, Color("e8d9ae"), true))
	_say.add_child(name_)
	var words := keyed(text)
	var wide := Glyphs.font().get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, 27).x + 8.0
	_say.add_child(PeopleUi.lines(words, 27, minf(wide, 860.0 - name_.get_combined_minimum_size().x), PeopleUi.TEXT, true))
	var hud := world.module(&"hud")
	if hud and hud.has_method("say"):
		hud.say("%s: %s" % [who, words])
	_say_for = SAY + text.length() / 30.0


func show_news(title: String, items: Array) -> void:
	if _news:
		_news.queue_free()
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
	_news = PeopleUi.panel(PeopleUi.plate(PeopleUi.PAPER, Color.TRANSPARENT, SIDE_LEFT, 0, Vector4(24, 18, 24, 18)), box)
	_news.rotation = deg_to_rad(-1.2)
	_news.modulate.a = 0.0
	_news.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_dock(_news, Vector2.ONE, Vector2(-490, -330), Vector2(-60, -330))
	_news_for = NEWS


# ---------------------------------------------------------------- the marks

## The marks of this frame: [place in the world, colour].
func show_marks(list: Array[Array]) -> void:
	_pins.clear()
	var camera := get_viewport().get_camera_3d()
	if camera:
		for m in list:
			_pins.append([m[0], m[1], roundi((m[0] as Vector3).distance_to(camera.global_position))])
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


func _draw_marks() -> void:
	var camera := get_viewport().get_camera_3d()
	var font := _marks.get_theme_default_font()
	var px := Stage.page_px(_marks)
	for m in _pins:
		var at := pin(camera, m[0], _marks.size)
		_marks.draw_set_transform(at[0], PI / 4.0, Vector2(px, px))
		_marks.draw_rect(Rect2(-9, -9, 18, 18), PeopleUi.INK)
		_marks.draw_rect(Rect2(-7, -7, 14, 14), PeopleUi.CREAM if at[1] else m[1])
		_marks.draw_set_transform(at[0], 0.0, Vector2(px, px))
		var text := I18n.text("dist", {"n": m[2]})
		_marks.draw_string_outline(font, Vector2(-60, 30), text, HORIZONTAL_ALIGNMENT_CENTER, 120, 17, 5, Color(0, 0, 0, 0.8))
		_marks.draw_string(font, Vector2(-60, 30), text, HORIZONTAL_ALIGNMENT_CENTER, 120, 17, PeopleUi.TEXT)
	_marks.draw_set_transform(Vector2.ZERO)


# ---------------------------------------------------------------- the frame

func step(delta: float, shows: bool) -> void:
	_view.visible = shows
	var talks := not talk.is_empty()
	if not talks:                 # a line that nobody could read waits for the end of the talk
		_say_for -= delta
		_news_for -= delta
	_say.modulate.a = move_toward(_say.modulate.a, 1.0 if _say_for > 0.0 and not talks else 0.0, delta / 0.4)
	if _news:
		_news.modulate.a = move_toward(_news.modulate.a, 1.0 if _news_for > 0.0 and not talks else 0.0, delta / 0.6)
		if _news_for < -1.0:
			_news.queue_free()
			_news = null
	if talks and _line:
		if talk.wait:
			_dots += delta
			_line.text = "…".repeat(1 + int(_dots * 2.0) % 3)
		elif talk.shown < talk.text.length():
			talk.shown = minf(talk.text.length(), talk.shown + LETTERS * delta)
			_line.text = talk.text.left(ceili(talk.shown))
		elif _line.text != talk.text:
			_line.text = talk.text


func clear() -> void:
	end_talk()
	for id: int in _card_of.keys():
		drop_card(id)
	draw_vote(null)
	_say_for = 0.0
	_news_for = 0.0
	_pins.clear()
	_marks.queue_redraw()
