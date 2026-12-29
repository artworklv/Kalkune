extends Node
## The end of a war (#162) as the server tells it: `campaign`, `welcome.campaign` = {task, safe, need, st, gate, left, why, record, wars}. `st` = war, open (players can raise the
## flare at the gate), shut (the horde has the gate), runs, won (peace for `left` s). The fight itself is an attempt of `sectors` with `stage.last`.
## A server without it gives no `st`, and nothing of this shows.

const FAR := 1300.0              ## m: the flares over the strongpoints near the player
const MOST := 7
const ROUND := [[70.0, -0.5], [120.0, 0.35], [180.0, -0.1], [240.0, 0.7], [90.0, 1.2], [160.0, -1.0]]      ## m and rad from the view: more of them
const GAP := 0.6                 ## s between two flares
const PAPER := 14.0              ## s after the victory: the record opens
const PATIENCE := 90.0           ## s: later nobody expects a page
const SAFE := 45.0               ## m to the nearest zombie
const GLOW := Color(1.0, 0.36, 0.2)
const HEARD := 90.0              ## m: people who are glad

signal changed

var st := ""                     ## "" = the server says nothing of it
var task := ""
var safe := 0
var need := 0
var gate := ""
var peace_until := 0             ## ms of `sectors.now()`

var _world: World
var _sectors: Sectors
var _show := INF                 ## s since the victory, INF = no show
var _fires: Array[Vector3] = []
var _glad: Array[Array] = []     ## [s, survivor]
var _glow := TextureRect.new()   ## the red sky of the flares: strong at the top, nothing from the middle down
var _wants_paper := false


func setup(world: World) -> void:
	_world = world
	var net := world.module(&"net")
	var sectors := world.module(&"sectors") as Sectors
	if net == null or sectors == null:
		return
	open(sectors)
	net.event.connect(take)      # after `sectors`: its rows are new already
	var layer := CanvasLayer.new()
	layer.layer = 0               # below the HUD
	add_child(layer)
	_glow.set_anchors_preset(Control.PRESET_FULL_RECT)
	_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sky := Gradient.new()
	sky.colors = [Color(GLOW, 1.0), Color(GLOW, 0.4), Color(GLOW, 0.0)]
	sky.offsets = [0.0, 0.25, 0.6]
	var picture := GradientTexture2D.new()
	picture.gradient = sky
	picture.width = 4
	picture.height = 256
	picture.fill_to = Vector2(0, 1)
	_glow.texture = picture
	_glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_glow.stretch_mode = TextureRect.STRETCH_SCALE
	_glow.visible = false
	layer.add_child(_glow)


func open(sectors: Sectors) -> void:
	_sectors = sectors


func peace() -> bool:
	return st == "won"


func peace_left() -> float:
	return _sectors.left(peace_until)


func gate_name() -> String:
	var s := _sectors.row(gate)
	return s.name if s else ""


# ---------------------------------------------------------------- the server

func take(ev: Dictionary) -> void:
	match ev.t:
		"welcome":
			_stop()
			var c: Variant = ev.get("campaign")
			_take(c if c is Dictionary else {})
			if c is Dictionary:
				Wars.keep(c.get("wars", []))
				if peace():
					_title("camp.peace", "camp.peaceLeft", "win", {"t": Sectors.span(peace_left())})
			changed.emit()
		"campaign":
			var was := safe
			_take(ev)
			if ev.get("record") is Dictionary:
				Wars.add(ev.record)
			_tell(str(ev.get("why", "")), was)
			changed.emit()


func _take(c: Dictionary) -> void:
	st = c.get("st", "")
	task = c.get("task", "")
	safe = int(c.get("safe", 0))
	need = int(c.get("need", 0))
	gate = c.get("gate", "")
	peace_until = _sectors.now() + int(float(c.left) * 1000.0) if c.get("left") else 0
	for id in _sectors.rows:
		var s := _sectors.rows[id]
		var last := st if id == gate and st in ["open", "shut", "runs"] else ""
		if s.last != last:
			s.last = last
			_sectors.changed.emit(id)


func _title(title: String, sub: String, mood: String, with := {}) -> void:
	_sectors.watch.said.append({"title": title, "sub": sub, "mood": mood, "id": "", "with": with})


func _tell(why: String, was: int) -> void:
	var with := {"gate": gate_name(), "n": _sectors.number}
	match why:
		"open":
			_title("camp.open", "camp.openSub", "win", with)
			_radio("camp.radio", with)
		"runs":
			_title("camp.runs", "camp.runsSub", "bad", with)
		"lost":
			_title("camp.lost", "camp.lostSub", "bad", with)
		"won":
			_title("camp.won", "camp.wonSub", "win", with)
			_celebrate()
		"lost_war":
			_wants_paper = true
			_show = 0.0
		"next":
			_title("camp.next", "camp.nextSub", "", with)
		_:
			if st == "war" and safe > was and _world:
				var hud := _world.module(&"hud")
				if hud:
					hud.note([&"shield", I18n.text("camp.safe", {"n": safe, "m": need})])


func _radio(key: String, with: Dictionary) -> void:
	var people := _world.module(&"people") if _world else null
	if people:
		people.page.show_line(I18n.text("radio"), I18n.text(key, with), true)
		var audio := _world.module(&"audio")
		if audio:
			audio.play("call_radio")


# ---------------------------------------------------------------- the victory: flares, voices, light, then the record

func _celebrate() -> void:
	_show = 0.0
	_wants_paper = true
	_glad.clear()
	_fires.clear()
	Wars.load_pictures()
	if _world == null:
		return
	var feet := _world.player.position
	for id in _sectors.rows:
		if _sectors.rows[id].sp.distance_to(feet) < FAR:
			_fires.append(_sectors.rows[id].sp)
	_fires.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_squared_to(feet) < b.distance_squared_to(feet))
	_fires.resize(mini(_fires.size(), MOST))
	for i in ROUND.size():      # before the eyes of the player too, between those over the land
		var way := _world.player.yaw + float(ROUND[i][1])
		_fires.insert(mini(2 * i, _fires.size()), feet - Vector3(sin(way), 0, cos(way)) * float(ROUND[i][0]))
	var folk := _world.module(&"folk")
	if folk:
		for n: Survivor in folk.all.values():
			if not n.state in ["down", "dead"] and n.position.distance_to(feet) < HEARD:
				_glad.append([1.5 + 0.7 * _glad.size(), n])
	var audio := _world.module(&"audio")
	if audio:
		audio.play("siege_win")


func _stop() -> void:
	_show = INF
	_wants_paper = false
	_fires.clear()
	_glad.clear()
	_glow.visible = false


func _process(delta: float) -> void:
	if _show == INF or _world == null:
		return
	var was := _show
	_show += minf(delta, 0.25)      # a hidden tab does not miss it
	var folk := _world.module(&"folk")
	if folk and _fires and int(was / GAP) != int(_show / GAP):
		folk.fire_flare(_fires.pop_front())
	while folk and _glad and _glad[0][0] <= _show:
		var n: Variant = _glad.pop_front()[1]
		if is_instance_valid(n):
			folk.voice(n, "call_relief", 1.6, 0.8)
	var light := 0.42 * smoothstep(0.0, 2.0, _show) * (1.0 - smoothstep(PAPER - 2.0, PAPER + 4.0, _show)) if peace() else 0.0
	_glow.visible = light > 0.002
	_glow.modulate = Color(1, 1, 1, light * (1.0 if Options.opts.still else 0.85 + 0.15 * sin(_show * 5.0)))
	if _wants_paper and _show >= PAPER and _can_read():
		_wants_paper = false
		_world.module(&"menu").open_over_game("wars")
	if _show > PATIENCE:
		_stop()


## Nothing hurts the player while he reads: he lives, walks, no zombie is near, and no other page is open.
func _can_read() -> bool:
	var menu := _world.module(&"menu")
	var map := _world.module(&"map")
	var net := _world.module(&"net")
	var people := _world.module(&"people")
	if menu == null or menu.open_page != "" or not _world.player.active or not net.alive or net.seated or map and map.open or people and people.shop_open():
		return false
	var zombies := _world.module(&"zombies")
	var feet := _world.player.position
	return zombies == null or not zombies.all.values().any(func(z: Zombie) -> bool: return z.draw.distance_to(feet) < SAFE)


# ---------------------------------------------------------------- the maps

func map_marks() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var s := _sectors.row(gate) if _sectors and st in ["open", "runs", "shut"] else null
	if s:
		out.append({"kind": "goal", "x": s.sp.x, "z": s.sp.z, "name": I18n.text("camp.op")})
	return out


func stats() -> Dictionary:
	return {"st": st, "task": task, "safe": safe, "need": need, "gate": gate, "peace": roundi(peace_left()) if _sectors else 0, "show": _show if _show < INF else -1.0, "wars": Wars.list().size()}
