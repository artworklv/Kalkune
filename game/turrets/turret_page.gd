class_name TurretPage
extends CanvasLayer
## The menu at a turret (#141): rounds, spare boxes, health, mode, name, direction, pick up. The game goes on behind it. The server counts the money and
## the rounds: the page shows its numbers and never a guess. Each button works with the keyboard: the arrows go, Enter presses, Escape closes.

const BACK := Color(10 / 255.0, 18 / 255.0, 13 / 255.0, 0.93)
const PLATE := Color(43 / 255.0, 62 / 255.0, 48 / 255.0, 0.72)
const LIT := Color(62 / 255.0, 88 / 255.0, 68 / 255.0, 0.95)
const OFF := Color(43 / 255.0, 62 / 255.0, 48 / 255.0, 0.28)
const WIDE := 900.0               ## px of the page of the browser: all three languages fit
const HIGH := 620.0
const LONGEST := 16               ## letters of a name
const SAID := 4.0                 ## s

var of := 0                       ## the turret, 0 = closed

var _world: World
var _turrets: Node3D
var _root := PanelContainer.new()
var _all := PeopleUi.column(12)
var _bar: Control
var _note: Label
var _said := 0.0
var _name: LineEdit
var _names := false               ## he writes a name
var _circle := false              ## the page of the friends is open
var _dirty := false


func _init(world: World, turrets: Node3D) -> void:
	_world = world
	_turrets = turrets
	name = "Page"
	layer = 15
	visible = false
	_root.add_theme_stylebox_override("panel", PeopleUi.plate(BACK, PeopleUi.BRASS, SIDE_TOP, 4, Vector4(34, 24, 34, 24)))
	add_child(_root)
	_root.add_child(_all)


func _ready() -> void:
	get_viewport().size_changed.connect(fit)


## In the middle, and never larger than the window.
func fit() -> void:
	if not visible:
		return
	var view := _root.get_viewport_rect().size
	var px := Stage.page_px(_root)
	var k := minf(1.15 * px, minf(view.x * 0.94 / WIDE, view.y * 0.94 / HIGH))
	_root.scale = Vector2(k, k)
	_root.custom_minimum_size.x = WIDE
	_root.reset_size()
	_root.position = (view - _root.size * k) / 2.0
	Stage.sharpen(_root, k)


func open(id: int) -> void:
	if not _turrets.all.has(id):
		return
	of = id
	_names = false
	_circle = false
	_said = 0.0
	visible = true
	_fill()
	var menu := _world.module(&"menu")
	if menu and menu.has_method("take_mouse"):
		menu.take_mouse(self)
	_click()
	_focus("fill")


func close() -> void:
	if not visible:
		return
	visible = false
	of = 0
	_names = false
	_circle = false
	if _turrets.work and _turrets._press.is_empty():
		_turrets.stop()
	var menu := _world.module(&"menu")
	if menu and menu.has_method("give_back"):
		menu.give_back(self)


func refuse(words: String) -> void:
	if visible and _note:
		_note.text = words
		_said = SAID


## New numbers: the page is built once in a frame at most.
func draw() -> void:
	_dirty = visible


func _process(delta: float) -> void:
	if not visible:
		return
	if not _turrets.all.has(of) or not _turrets._may() or not _turrets.reaches(_turrets.all[of]):
		close()
		return
	if _dirty and not _names:
		_dirty = false
		_fill()
	if _said > 0.0:
		_said -= delta
		if _said <= 0.0 and _note:
			_note.text = ""
	if _bar:
		_bar.queue_redraw()


func _input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		if _names:
			_names = false
			_fill()
			_focus("name")
		elif _circle:
			_circle = false
			_fill()
			_focus("friends")
		else:
			close()
	elif event.is_action(&"use") and not _names and not _circle:
		get_viewport().set_input_as_handled()
		close()


# ---------------------------------------------------------------- the parts

func _click() -> void:
	var audio := _world.module(&"audio")
	if audio:
		audio.play("ui_click")


func _focus(title: String) -> void:
	var b := _root.find_child(title, true, false) as Control
	if b == null or b is Button and b.disabled:
		for n: Node in _root.find_children("*", "Button", true, false):
			if not n.disabled:
				b = n
				break
	if b:
		b.grab_focus()


func _button(title: String, words: String, act: Callable, on := true, chosen := false, wide := 0.0) -> Button:
	var b := Button.new()
	b.name = title
	b.text = words
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.disabled = not on
	b.focus_mode = Control.FOCUS_ALL if on else Control.FOCUS_NONE
	b.add_theme_font_override("font", Glyphs.font(800 if chosen else 600))
	b.add_theme_font_size_override("font_size", 22)
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(state, PeopleUi.BRASS if chosen else PeopleUi.TEXT)
	b.add_theme_color_override("font_disabled_color", Color(PeopleUi.TEXT, 0.4))
	var box := PeopleUi.plate(PLATE if on else OFF, PeopleUi.BRASS if chosen else Color.TRANSPARENT, SIDE_LEFT, 5, Vector4(16, 9, 16, 9))
	b.add_theme_stylebox_override("normal", box)
	b.add_theme_stylebox_override("disabled", box)
	var lit := box.duplicate() as StyleBoxFlat
	lit.bg_color = LIT
	for state: String in ["hover", "pressed", "hover_pressed"]:
		b.add_theme_stylebox_override(state, lit)
	var ring := StyleBoxFlat.new()
	ring.draw_center = false
	ring.border_color = PeopleUi.BRASS
	ring.set_border_width_all(3)
	b.add_theme_stylebox_override("focus", ring)
	b.custom_minimum_size = Vector2(wide, 46)
	b.pressed.connect(func() -> void:
		_click()
		act.call())
	return b


## A line: the word, a bar in `parts` pieces, the numbers, the button.
func _line(word: String, part: float, numbers: String, button: Button, bad: bool) -> void:
	var row := PeopleUi.row(16)
	var n := PeopleUi.label(word, 24)
	n.custom_minimum_size.x = 185
	row.add_child(n)
	var bar := Control.new()
	bar.custom_minimum_size = Vector2(190, 20)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.draw.connect(func() -> void:
		for i in 10:
			var full := part * 10.0 > i + 0.01
			bar.draw_rect(Rect2(i * 19.0, 0, 15, 20), (PeopleUi.RED if bad else PeopleUi.TEXT) if full else Color(PeopleUi.TEXT, 0.14)))
	row.add_child(bar)
	var count := PeopleUi.label(numbers, 24, 800, PeopleUi.RED if bad else PeopleUi.TEXT)
	count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(count)
	row.add_child(button)
	_all.add_child(row)


func _fill() -> void:
	var t: Turret = _turrets.all.get(of)
	if t == null:
		return
	var had := get_viewport().gui_get_focus_owner()
	var held := String(had.name) if had and _root.is_ancestor_of(had) else ""
	var words := _note.text if _note else ""
	PeopleUi.empty(_all)
	var bill := t.bill(_turrets.cost)
	var money: int = _world.module(&"weapons").money if _world.module(&"weapons") else 0
	var head := PeopleUi.row(16)
	head.add_child(PeopleUi.icon(["tur_sg", "tur_mg", "tur_mk"][t.k], 58, PeopleUi.BRASS))
	var title := PeopleUi.label(t.title if t.title else Turret.kind_name(t.k), 40, 800)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.clip_text = true
	head.add_child(title)
	var owner_ := PeopleUi.label(I18n.text("turret.owner", {"name": t.own}) if t.own else "", 22, 600, Color("c3bfa9"))
	head.add_child(owner_)
	head.add_child(PeopleUi.label(Shops.price(money), 30, 800, PeopleUi.BRASS))
	_all.add_child(head)
	var busy: bool = not _turrets.work.is_empty()
	if t.wreck():
		_all.add_child(PeopleUi.lines(I18n.text("turret.wreck.about", {"s": int(_turrets.rules.repair_s)}), 22, WIDE - 80.0, Color("c3bfa9")))
		var row := PeopleUi.row(12)
		row.add_child(_button("fill", I18n.text("turret.rebuild", {"price": Shops.price(bill.wreck)}), _work.bind({"fix": true}), money >= bill.wreck and not busy))
		if t.me:
			row.add_child(_button("take", I18n.text("turret.clear"), _turrets.begin.bind("take", of), not busy))
		_all.add_child(row)
	elif _circle and t.me:
		_friends()
	else:
		var full := int(t.kind.box)
		_line(I18n.text("turret.rounds"), t.rounds(), "%d / %d" % [t.n, full], _button("fill", _priced("turret.fill", bill.fill), _work.bind({"fill": true}), t.n < full and not busy, false, 250), t.rounds() < 0.3)
		var most := int(_turrets.rules.spare)
		_line(I18n.text("turret.spare"), float(t.box) / most, "%d / %d" % [t.box, most], _button("spare", _priced("turret.add", bill.spare), _work.bind({"spare": true}), t.box < most and money >= bill.spare and not busy, false, 250), false)
		_line(I18n.text("turret.health"), t.health(), "%d / %d" % [ceili(t.hp), int(t.kind.health)], _button("fix", _priced("turret.fix", bill.fix), _work.bind({"fix": true}), t.hp < float(t.kind.health) and not busy, false, 250), t.health() < 0.4)
		_modes(t)
		_own(t, busy)
	_bar = Control.new()
	_bar.custom_minimum_size = Vector2(0, 8)
	_bar.draw.connect(func() -> void:
		var part: float = _turrets.progress(of)
		_bar.draw_rect(Rect2(Vector2.ZERO, _bar.size), Color(1, 1, 1, 0.08))
		if part >= 0.0:
			_bar.draw_rect(Rect2(0, 0, _bar.size.x * part, _bar.size.y), PeopleUi.BRASS))
	_all.add_child(_bar)
	var foot := PeopleUi.row(16)
	_note = PeopleUi.label(words, 22, 600, PeopleUi.RED)
	_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(_note)
	if _circle and t.me and not t.wreck():
		foot.add_child(_button("back", I18n.text("turret.friends.done"), func() -> void:
			_circle = false
			_fill()
			_focus("friends")))
	foot.add_child(_button("close", I18n.text("turret.close"), close))
	_all.add_child(foot)
	_link()
	fit()
	if held:
		_focus(held)


## The rows of the buttons lie at other sides of the page, and the arrows would jump over one: down from a mode comes the row of the owner.
func _link() -> void:
	var find := func(names: Array) -> Button:
		for title: String in names:
			var b := _root.find_child(title, true, false) as Button
			if b and not b.disabled:
				return b
		return null
	var mode: Button = find.call(["mode_zombies"])
	var own: Button = find.call(["name", "back"])
	var end: Button = find.call(["close"])
	if mode == null or own == null or end == null:
		return
	for n: Button in mode.get_parent().find_children("mode_*", "Button", false, false):
		n.focus_neighbor_bottom = n.get_path_to(own)
	for n: Button in own.get_parent().find_children("*", "Button", false, false):
		n.focus_neighbor_top = n.get_path_to(mode)
		n.focus_neighbor_bottom = n.get_path_to(end)
	end.focus_neighbor_top = end.get_path_to(own)


func _priced(key: String, price: int) -> String:
	return I18n.text(key) + (" · " + Shops.price(price) if price > 0 else "")


func _modes(t: Turret) -> void:
	var row := PeopleUi.row(12)
	var n := PeopleUi.label(I18n.text("turret.mode"), 24)
	n.custom_minimum_size.x = 185
	row.add_child(n)
	var warns: TurretWarn = _turrets.warns
	var has: bool = not warns.rules().is_empty()      # an older server has no fire at strangers
	var zone := warns.zone_of(t.place) if has else &""
	var guest: bool = not _signed()
	for mode: String in ["zombies", "players", "both", "off"] if has else ["zombies", "off"]:
		var on := t.me and (mode not in TurretWarn.MODES or zone == &"" and not guest)
		row.add_child(_button("mode_" + mode, I18n.text("turret.mode." + mode), _turrets.set_mode.bind(of, mode), on, t.mode == mode, 132 if has else 180))
	_all.add_child(row)
	var words := warns.words(t.place) if zone or t.me and not guest or not t.me else I18n.text("turret.peace.guest") if has else ""
	if words.is_empty() and TurretWarn.hunts(t):
		words = I18n.text("turret.armed")
	if words:
		var line := PeopleUi.row(10)
		line.add_child(PeopleUi.icon("shield" if t.mode not in TurretWarn.MODES or warns.peace(t.place) else "warning", 30, PeopleUi.BRASS))
		var say := PeopleUi.lines(words, 21, WIDE - 130.0, Color("d8d3bd"))
		say.name = "peace"
		line.add_child(say)
		_all.add_child(line)


## This player has a profile: only such an owner can fire at strangers.
func _signed() -> bool:
	var net := _world.module(&"net")
	return net != null and net.get("signed") == true


# ---------------------------------------------------------------- the friends

## His friends are no strangers, for all of his turrets. Only a player with a profile can be one.
func _friends() -> void:
	var typed := _name.text if is_instance_valid(_name) and _name.name == "friend" else ""
	var most := int(_turrets.warns.rules().get("friends", 16))
	_all.add_child(PeopleUi.lines(I18n.text("turret.friends.about", {"n": most}), 22, WIDE - 80.0, Color("d8d3bd")))
	var list := HFlowContainer.new()
	list.add_theme_constant_override("h_separation", 10)
	list.add_theme_constant_override("v_separation", 10)
	for title: String in _turrets.friends:
		var b := _button("out_" + title, title + "  ×", _turrets.befriend.bind(title, false))
		b.tooltip_text = I18n.text("turret.friends.out", {"name": title})
		list.add_child(b)
	if _turrets.friends.is_empty():
		list.add_child(PeopleUi.label(I18n.text("turret.friends.none"), 22, 600, Color(PeopleUi.TEXT, 0.6)))
	_all.add_child(list)
	var room: bool = _turrets.friends.size() < most
	var row := PeopleUi.row(12)
	_name = LineEdit.new()
	_name.name = "friend"
	_name.max_length = LONGEST
	_name.text = typed
	_name.editable = room
	_name.placeholder_text = I18n.text("turret.friends.ask")
	_name.custom_minimum_size = Vector2(380, 46)
	_name.add_theme_font_override("font", Glyphs.font(600))
	_name.add_theme_font_size_override("font_size", 24)
	_name.text_submitted.connect(func(_text: String) -> void: _add_friend())
	row.add_child(_name)
	row.add_child(_button("add", I18n.text("turret.friends.add"), _add_friend, room))
	_all.add_child(row)
	var here := HFlowContainer.new()      # who is in the game: a click in place of the letters
	here.add_theme_constant_override("h_separation", 10)
	var players := _world.module(&"players")
	var near: Array = players.list.values().map(func(p: RemotePlayer) -> String: return p.name) if players else []
	near = near.filter(func(n: String) -> bool: return n not in _turrets.friends)
	for title: String in near.slice(0, 8) if room else []:
		here.add_child(_button("in_" + title, "+  " + title, _turrets.befriend.bind(title, true)))
	if here.get_child_count():
		_all.add_child(PeopleUi.label(I18n.text("turret.friends.here"), 22))
		_all.add_child(here)
	else:
		here.free()


func _add_friend() -> void:
	var title := _name.text.strip_edges()
	if title:
		_name.text = ""
		_turrets.befriend(title, true)


## The name, the direction, the pick up: only for the owner.
func _own(t: Turret, busy: bool) -> void:
	var row := PeopleUi.row(12)
	if _names:
		_name = LineEdit.new()
		_name.name = "text"
		_name.max_length = LONGEST
		_name.text = t.title
		_name.placeholder_text = I18n.text("turret.name.ask")
		_name.custom_minimum_size = Vector2(380, 46)
		_name.add_theme_font_override("font", Glyphs.font(600))
		_name.add_theme_font_size_override("font_size", 24)
		_name.text_submitted.connect(func(_text: String) -> void: _keep_name())
		row.add_child(_name)
		row.add_child(_button("keep", I18n.text("turret.name.keep"), _keep_name))
	elif t.me:
		row.add_child(_button("name", I18n.text("turret.name"), func() -> void:
			_names = true
			_fill()
			_name.grab_focus()
			_name.select_all()))
		row.add_child(_button("turn", I18n.text("turret.turn"), _turn, not busy))
		row.add_child(_button("take", I18n.text("turret.take"), _turrets.begin.bind("take", of), not busy))
		if not _turrets.warns.rules().is_empty() and _signed():
			row.add_child(_button("friends", I18n.text("turret.friends"), func() -> void:
				_circle = true
				_fill()
				_name.grab_focus()))
	elif t.st == &"empty" and t.box == 0:
		row.add_child(_button("back", I18n.text("turret.back"), _turrets.send_back.bind(of)))
	var kills := PeopleUi.label(I18n.text("turret.kills", {"n": t.kills}), 24)
	kills.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	kills.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(kills)
	_all.add_child(row)


func _keep_name() -> void:
	var text := _name.text.strip_edges()
	_names = false
	if text:
		_turrets.set_title(of, text)
	_fill()
	_focus("name")


func _work(what: Dictionary) -> void:
	_turrets.begin("use", of, what)
	draw()


## The menu goes, the fan shows, the wheel turns it.
func _turn() -> void:
	var id := of
	close()
	var t: Turret = _turrets.all[id]
	_world.module(&"works").builder.place(_turrets.plan, t.k, id)
