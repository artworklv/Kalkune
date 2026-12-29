class_name MapTools
extends PanelContainer
## The two things that a player does on the world map with the things of his bag: a journey and an artillery strike. A key or a click on the panel
## begins it, the first click on the map shows the place and says what is wrong, a second one there (or the key again) does it.

const TOOLS: Array[Array] = [["travel", &"map_travel"], ["strike", &"map_strike"]]
const AGAIN := 26.0                ## px of the page: a click so near means the same place

var mode := ""                     ## travel, strike, "" = the map sets the way point
var spot := {}                     ## {at: Vector2, to (of a journey), why}

var _map: Node
var _rows: Dictionary[String, Control] = {}
var _line := Label.new()
var _seen := []


func _init(map: Node) -> void:
	_map = map
	name = "Tools"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var dark := Stage.flat(Color(16 / 255.0, 28 / 255.0, 20 / 255.0, 0.86), Glyphs.BRASS)
	dark.border_width_top = 3
	dark.set_content_margin_all(12)
	add_theme_stylebox_override("panel", dark)
	map.world_map.clicked.connect(_on_click)
	map.world_map.over.connect(_draw_spot)


func gear() -> Node:
	return _map.world.module(&"gear") if _map.world else null


func _combat() -> Combat:
	return _map.world.module(&"weapons")


## Once in a look of the map. True: its size changed.
func refresh() -> bool:
	var g := gear()
	var there: bool = g != null and not g.field.is_empty() and _combat().alive and _map.world_map.layer == 1
	if not there:
		cancel()
	visible = there
	if not there:
		return false
	var bag := _combat().bag
	if mode and spot:
		spot.why = _why(spot)
	var now := [mode, bag.duplicate(), spot.get("why", "?"), I18n.language, Binds.action_label(&"map_travel"), Binds.action_label(&"map_strike")]
	if now == _seen:
		return false
	_seen = now
	for n in get_children():
		remove_child(n)
		n.queue_free()
	_rows.clear()
	var all := PeopleUi.column(8)
	var row := PeopleUi.row(30)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	for tool: Array in TOOLS:
		var n: int = bag.get(tool[0], 0)
		var one := PeopleUi.row(10)
		one.modulate.a = 1.0 if n > 0 and mode in ["", tool[0]] else 0.45
		one.add_child(Glyphs.keycap(Binds.action_label(tool[1]), 22, Glyphs.CREAM, true))
		one.add_child(PeopleUi.icon(tool[0], 44))
		one.add_child(PeopleUi.label("%s · %d" % [I18n.text("gear." + tool[0]), n], 25, 800 if mode == tool[0] else 600, Glyphs.BRASS if mode == tool[0] else Glyphs.CREAM))
		row.add_child(one)
		_rows[tool[0]] = one
	all.add_child(row)
	if mode:
		var good: bool = spot.get("why", "?") == ""
		var words := I18n.text("gear.pick") if spot.is_empty() else I18n.text("gear.go." + mode, {"key": Binds.action_label(&"map_" + mode)}) if good else _reason(spot.why)
		_line = PeopleUi.label(words, 23, 600, Glyphs.CREAM if spot.is_empty() else PeopleUi.GREEN if good else PeopleUi.RED)
		_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		all.add_child(_line)
	add_child(all)
	return true


func cancel() -> void:
	mode = ""
	spot = {}
	_map.world_map.picks = false


## True: the event was for this panel.
func input(event: InputEvent) -> bool:
	if not visible:
		return false
	for tool: Array in TOOLS:
		if event.is_action_pressed(tool[1]) and not event.is_echo():
			_press(tool[0])
			return true
	if mode and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		cancel()
		return true
	return false


func _press(tool: String) -> void:
	if mode == tool:
		if spot.get("why", "?") == "":
			_go()
		else:
			cancel()
		return
	if _combat().bag.get(tool, 0) <= 0:
		_combat().sound(&"play", ["shop_no"])
		return
	mode = tool
	spot = {}
	_map.world_map.picks = true
	_combat().sound(&"play", ["ui_click"])


## A click of the map at the cursor `px` (of the page), the game place `p`.
func _on_click(px: Vector2, p: Vector2) -> void:
	for tool in _rows:
		if _rows[tool].get_global_rect().has_point(_map.world_map.position + px * _map.world_map.scale.x):
			_map.world_map.used = true
			_press(tool)
			return
	if mode.is_empty():
		return
	if spot and spot.why == "" and _map.world_map.to_px(spot.at.x, spot.at.y).distance_to(px) < AGAIN:
		_go()
		return
	spot = {"at": p}
	if mode == "travel":
		var to: Dictionary = gear().land.spot(p)
		if to:
			spot.at = Vector2(to.position.x, to.position.z)
			spot.to = to
	spot.why = _why(spot)
	_combat().sound(&"play", ["ui_click" if spot.why == "" else "shop_no"])


func _why(s: Dictionary) -> String:
	if mode == "strike":
		return gear().strikes.stop(s.at)
	var why: String = gear().travel_stop(s.at)
	return why if why else "" if s.has("to") else "room"


func _reason(why: String) -> String:
	return gear().strikes.words(why) if mode == "strike" else I18n.text("travel." + why)


func _go() -> void:
	if mode == "strike":
		if gear().strikes.call_at(spot.at):
			return
	else:
		gear().travel(spot.to)
	cancel()
	_map.show_map(false)


## Over the map: the reach of the battery, the circle of the shells, the place of the arrival.
func _draw_spot(on: CanvasItem) -> void:
	if mode.is_empty():
		return
	var map: WorldMap = _map.world_map
	if mode == "strike" and gear().strikes.rule:
		var rule: Dictionary = gear().strikes.rule
		var me := map.to_px(map.me.x, map.me.z)
		for r: float in [rule.near, rule.far]:
			on.draw_arc(me, r * map.scale_now, 0, TAU, 96, Color(Glyphs.BRASS, 0.55), 2.0, true)
	if spot.is_empty():
		return
	var at := map.to_px(spot.at.x, spot.at.y)
	var color: Color = PeopleUi.GREEN if spot.why == "" else PeopleUi.RED
	var r := maxf(16.0, float(gear().strikes.rule.spread) * map.scale_now) if mode == "strike" else 16.0
	on.draw_circle(at, r, Color(color, 0.22))
	on.draw_arc(at, r, 0, TAU, 48, Color(0, 0, 0, 0.7), 6.0, true)
	on.draw_arc(at, r, 0, TAU, 48, color, 3.0, true)
	Glyphs.stamp(on, mode, at - Vector2(0, r + 22.0), 40.0)
