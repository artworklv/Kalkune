class_name Sectors
extends Node
## The war for the sectors as the server tells it (#107): `rows` has the fixed data of each sector with its state. The page only counts
## the time down. A server without sectors gives no data: `rows` is empty, and the maps and the HUD show no front.
##
## `welcome.sectors`, `sectors` = {m1, list, edges}; `welcome.war` = {n, peace, rows, stages}; `sector` = {row, stage}; `war` = {n, peace,
## why, rows, stand}. A row is [id, st, S, D, left, src, by]: S = the horde of a held sector, of an attacked one those who attack; left (s) =
## to the assault, to the end of the calm of a free sector, or to the time limit of an assault. An eighth number tells of safe land, which
## nobody attacks while no player is there: 0 = safe, more = s until then, −1 = it cannot become safe now.

signal changed(id: String)
signal war_changed                 ## all rows are new: the join, a new war, another language

const OURS: Array[String] = ["free", "threatened", "assault"]
const FIGHTS: Array[String] = ["assault", "contested", "threatened"]      ## the most urgent first
const WAY := 1.3                   ## the way on the roads against the straight line
const WALK := 5.0                  ## m/s
const DRIVE := 12.0                ## m/s in a car (a guess)
const LOOK := 100                  ## ms between two looks for the HUD; news of the server come at once
const NEVER := -1
const UNKNOWN := -2
const RIM := 3                     ## marks at the rim of the minimap
const GUARDS := 30.0               ## m round the strongpoint: a survivor there stands in the defence

class Sector:
	extends RefCounted
	var id := ""
	var name := ""
	var seed := Vector2.ZERO
	var level := 1
	var gate := false
	var sp := Vector3.ZERO           ## the strongpoint
	var breach: Array = []           ## [[x, y, z]]
	var near: Array[String] = []
	var poly := PackedVector2Array()
	var gives: Array = []
	var live := false                ## a fight here can be played; the others are only numbers on the server
	var st := "free"                 ## free, threatened, assault, held, contested
	var strength := 0                ## of the horde that holds it, or of the attackers
	var defence := 0
	var until := 0                   ## ms of `now()`: the next state; 0 = open
	var src := ""                    ## where an attack comes from; "" = from outside the fence
	var by := 0                      ## players there
	var safe_at := UNKNOWN           ## ms: safe land from then on; NEVER = not now, UNKNOWN = the server does not say
	var stage := {}                  ## of a contested sector: {n, holes (1 = shut), left, ready ([n, all])}
	var stage_until := 0
	var fight := {}                  ## the event `siege` of its live assault: st, wave, waves, left, total, lives, from
	var fight_until := 0

	func ours() -> bool:
		return st in OURS

	func at() -> Vector2:
		return Vector2(sp.x, sp.z)

var rows: Dictionary[String, Sector] = {}
var edges: Array[Array] = []        ## [id, id, PackedVector2Array]: the border of two sectors
var number := 0                     ## of the war
var peace_until := 0                ## ms; 0 = war
var fights := BattleNews.new()      ## the result of a fight waits for the end of its picture
var stand_until := 0                ## ms: the last stand at home begins; 0 = none
var lost_at := -1                   ## ms: the link broke, the clocks stand; −1 = there is news
var clock: Callable = Time.get_ticks_msec
var watch := SectorWatch.new()

var _news := true                  ## of the server since the last look of `watch`
var _next_look := 0                ## ms
var _shown := {}
var _world: World
var _net: Node


func setup(world: World) -> void:
	_world = world
	_net = world.module(&"net")
	if _net == null:
		return
	_net.event.connect(take)
	if _net.has_signal("closed"):
		_net.closed.connect(func(_reason: String) -> void: lose())


# ---------------------------------------------------------------- the server

func take(ev: Dictionary) -> void:
	fights.take(ev)
	match ev.t:
		"welcome":
			_news = true
			rows.clear()
			edges.clear()
			lost_at = -1
			watch = SectorWatch.new()
			if ev.get("sectors") is Dictionary:
				_take_list(ev.sectors)
			if ev.get("war") is Dictionary:
				_take_war(ev.war)
			war_changed.emit()
		"sectors":
			_news = true
			_take_list(ev)
			war_changed.emit()
		"war":
			_news = true
			_take_war(ev)
			if ev.get("why") in ["won", "lost"]:
				watch.said.append({"title": "war.won" if ev.why == "won" else "war.homeLost", "mood": "win" if ev.why == "won" else "bad", "id": ""})
			war_changed.emit()
		"sector":
			if fights.keeps(ev, _server_time()):
				return
			var s := _take_row(ev.row)
			if s:
				_news = true
				_take_stage(s, ev.get("stage"))
				changed.emit(s.id)
		"siege", "assault_end":
			var s: Sector = rows.get(str(ev.get("sec", "")))
			if s == null:
				return
			_news = true
			s.fight = ev if ev.t == "siege" and ev.get("st") in ["prep", "wave", "rest"] else {}
			s.fight_until = _end(ev.get("next"))
			changed.emit(s.id)


## The link is gone: the last picture stays, but its clocks stand.
func lose() -> void:
	if rows and lost_at < 0:
		lost_at = clock.call()


func now() -> int:
	return lost_at if lost_at >= 0 else clock.call()


func _end(left: Variant) -> int:
	return now() + int(float(left) * 1000.0) if left != null and float(left) > 0.0 else 0


static func _point(p: Array) -> Vector2:
	return Vector2(p[0], p[1])


func _take_list(data: Dictionary) -> void:
	var was := rows.duplicate()
	rows.clear()
	edges.clear()
	for d: Dictionary in data.list:
		var s: Sector = was.get(d.id, Sector.new())      # another language: the state stays
		s.id = d.id
		s.name = d.name
		s.seed = _point(d.seed)
		s.level = int(d.level)
		s.gate = d.get("gate", false)
		s.sp = Vector3(d.sp.p[0], d.sp.p[1], d.sp.p[2])
		s.breach = d.get("breach", [])
		s.near.assign(d.near.map(func(n: Array) -> String: return n[0]))
		s.poly = PackedVector2Array(d.poly.map(_point))
		s.gives = d.get("gives", [])
		s.live = s.id in data.get("m1", [])
		rows[s.id] = s
	for e: Array in data.get("edges", []):
		edges.append([e[0], e[1], PackedVector2Array(e[2].map(_point))])


func _take_war(war: Dictionary) -> void:
	number = int(war.get("n", 0))
	peace_until = _end(war.get("peace"))
	stand_until = _end(war.get("stand"))
	var stages: Dictionary = war.get("stages", {})
	for row: Array in war.get("rows", []):
		if fights.keeps({"t": "sector", "row": row, "stage": stages.get(row[0])}, _server_time()):
			row = row.duplicate()
			row[1] = "assault"
			row[4] = 0
		var s := _take_row(row)
		if s:
			_take_stage(s, stages.get(s.id))


func _server_time() -> float:
	var time: Variant = _net.get("time") if _net else null
	return time if time is float else INF


## Each frame, from `battles`: the rows whose fight is over now.
func tell_due() -> void:
	for ev in fights.due(_server_time()):
		take(ev)


func _take_row(row: Array) -> Sector:
	var s: Sector = rows.get(row[0])
	if s == null:
		return null
	s.st = row[1]
	s.strength = int(row[2])
	s.defence = int(row[3])
	s.until = _end(row[4])
	s.src = row[5] if row[5] is String else ""
	s.by = int(row[6])
	s.safe_at = UNKNOWN if row.size() < 8 else NEVER if float(row[7]) < 0.0 else now() + int(float(row[7]) * 1000.0)
	return s


func _take_stage(s: Sector, stage: Variant) -> void:
	s.stage = stage if stage is Dictionary and s.st == "contested" else {}
	s.stage_until = _end(s.stage.get("left"))


# ---------------------------------------------------------------- what the maps and the HUD ask

func row(id: String) -> Sector:
	return rows.get(id)


## The sector of a place: the nearest seed, as on the server. "" = no data.
func sector_at(at: Vector3) -> String:
	var best := ""
	var least := INF
	for id in rows:
		var d := rows[id].seed.distance_squared_to(Vector2(at.x, at.z))
		if d < least:
			least = d
			best = id
	return best


## s to `until` of a sector, 0 = open or over.
func left(until: int) -> float:
	return maxf(0.0, (until - now()) / 1000.0) if until else 0.0


func is_safe(s: Sector) -> bool:
	return s.ours() and s.safe_at >= 0 and s.safe_at <= now()


## The borders between our land and theirs: [our id, their id, points].
func front() -> Array[Array]:
	var out: Array[Array] = []
	for e in edges:
		var a: Sector = rows.get(e[0])
		var b: Sector = rows.get(e[1])
		if a and b and a.ours() != b.ours():
			out.append([a.id, b.id, e[2]] if a.ours() else [b.id, a.id, e[2]])
	return out


## "" = players can take a held sector back, "behind" = it has no free neighbour, "later" = its fights cannot be played yet.
func barred(s: Sector) -> String:
	if not s.live:
		return "later"
	return "" if s.near.any(func(id: String) -> bool: return rows.has(id) and rows[id].ours()) else "behind"


## The fights and warnings for the rim of the minimap, the nearest first.
func urgent(own: Vector2) -> Array[Sector]:
	var out: Array[Sector] = []
	for id in rows:
		if rows[id].st in FIGHTS:
			out.append(rows[id])
	out.sort_custom(func(a: Sector, b: Sector) -> bool: return a.at().distance_squared_to(own) < b.at().distance_squared_to(own))
	return out.slice(0, RIM)


## {far (m), walk, drive (s)} to the strongpoint of `s`.
static func travel(from: Vector2, s: Sector) -> Dictionary:
	var far := from.distance_to(s.at())
	return {"far": far, "walk": far * WAY / WALK, "drive": far * WAY / DRIVE}


static func minutes(s: float) -> String:
	var n := ceili(s)
	return "%d:%02d" % [n / 60, n % 60]


## A long time in hours and minutes, a short one as `minutes`.
static func span(s: float) -> String:
	return minutes(s) if s < 3600.0 else I18n.text("war.hours", {"h": int(s) / 3600, "m": int(s) % 3600 / 60})


## The survivors who stand at the strongpoint; −1 = none is known there.
func _guards(s: Sector) -> int:
	var folk := _world.module(&"folk")
	if folk == null:
		return -1
	var known := 0
	var stand := 0
	for n: Survivor in folk.all.values():
		if n.position.distance_to(s.sp) < GUARDS:
			known += 1
			stand += int(not n.state in ["down", "dead"])
	return stand if known else -1


# ---------------------------------------------------------------- each frame: the block of the HUD, the titles, the sounds

func _process(_delta: float) -> void:
	var hud := _world.module(&"hud") if _world else null
	if hud == null or hud.get("sector") == null:
		return
	var block: SectorHud = hud.sector
	if rows.is_empty():      # a new link to a server without a front takes the old block away
		if block.visible:
			block.show_state({})
			block.marks.visible = false
		return
	var feet := _world.player.position
	var t: int = clock.call()
	if _news or t >= _next_look:
		_news = false
		_next_look = t + LOOK
		_look(hud, block, feet, t)
	if block.visible:
		block.turn(feet, _world.player.camera.global_rotation.y)
		block.marks.show_points(_shown.get("points", []), _world.player.camera)
	elif block.marks.visible:
		block.marks.visible = false


func _look(hud: Node, block: SectorHud, feet: Vector3, t: int) -> void:
	_shown = {}
	if lost_at < 0 or t - lost_at < 5000:
		_shown = watch.look(self, feet, hud.siege.visible, Options.opts.farWarn)
		if _shown.get("kind") == "assault":
			_shown.people = _guards(rows[_shown.id])
	var ends := watch.said.any(func(x: Dictionary) -> bool: return x.get("id") == "")      # of the war: no title of a sector replaces it
	for said in watch.said:
		if said.has("sound"):
			var audio := _world.module(&"audio")
			if audio:
				audio.play(said.sound, null, said.level, 0.0, null, said.rate)
		elif not ends or said.id == "":
			hud.title(I18n.text(said.title), said.mood, rows[said.id].name if said.id else "")
	watch.said.clear()
	var map := _world.module(&"map")
	if hud.away() or map and map.get("world_shown"):
		_shown = {}
	var vehicles := _world.module(&"vehicles")
	var seats: Object = vehicles.get("seats") if vehicles else null
	block.narrow = seats != null and vehicles.seated() and seats.view != "fp"
	block.show_state(_shown)
