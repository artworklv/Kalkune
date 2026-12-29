class_name SectorWatch
extends RefCounted
## What the HUD shows of the war for one player, one thing at a time: a great siege (it has its own block), an assault here, a stage here,
## a warning here, a warning far away, a held sector, the name of the sector after a border. `said` = sounds and titles since the last look.

const LIVE := 250.0              ## m round a strongpoint: the player takes part
const ENTER := 3000              ## ms: a new sector counts after this time, or
const INSIDE := 15.0             ## m behind the border; its name shows for ENTER
const FAR := 12000               ## ms: a far warning shows
const FAR_GAP := 30000           ## ms between two of them
const GATHER := 300              ## ms: of warnings that come together the nearest one shows
const ASLEEP := 2000             ## ms without a look: the tab was hidden, what happened then makes no sound
const HOLE := 80.0               ## m: an open hole has a mark
const ALL := 0
const NEIGHBOURS := 1
## The step of an attempt after the step before: what the title says, its line, its mood.
const STEPS: Dictionary[String, Array] = {
	"2": ["war.shut", "", "bad"],
	"3": ["war.allShut", "war.flare", "win"],
	"3 build": ["war.saw", "war.brace", "bad"],
	"4": ["war.counter", "", "bad"],
	"4 lost": ["war.fell", "war.again", "bad"],
}
## The same for the final operation at a gate (`stage.last`): the flare, the counter attack, then the source.
const LAST: Dictionary[String, Array] = {
	"3": ["camp.op", "war.flare", ""],
	"3 build": ["war.saw", "war.brace", "bad"],
	"4": ["war.counter", "camp.hold", "bad"],
	"2": ["camp.source", "camp.sourceSub", "bad"],
}
const BELL := {"sound": "heavy_hit_metal", "level": 0.7, "rate": 0.45}
const TICK := {"sound": "light_click", "level": 0.5, "rate": 0.8}
const HOWL := {"sound": "boss_siren_scream", "level": 0.3, "rate": 0.75}

var here := ""                   ## the sector under the feet; it changes a little behind the border
var said: Array[Dictionary] = []

var _next := ""
var _next_from := 0
var _named := -ENTER
var _was: Dictionary[String, String] = {}      ## id -> state at the last look
var _steps: Dictionary[String, String] = {}    ## id -> the step of an attempt at the last look
var _told: Dictionary[String, bool] = {}       ## warnings that had their line
var _chiefs: Dictionary[String, bool] = {}     ## warnings that told of their boss
var _far := ""
var _far_from := -FAR_GAP
var _new_at := 0
var _last := -1


func look(s: Sectors, feet: Vector3, great := false, option := ALL) -> Dictionary:
	var t := s.now()
	var awake := _last >= 0 and t - _last < ASLEEP
	_last = t
	_walk(s, feet, t)
	var own := Vector2(feet.x, feet.z)
	var focus := _focus(s, own)
	_compare(s, own, focus, awake, t)
	if focus and focus.st == "threatened" and focus.fight.get("chief", false) and not _chiefs.has(focus.id):
		_chiefs[focus.id] = true
		said.append(HOWL)
		said.append({"title": "war.chief", "mood": "bad", "id": focus.id})
	var far := _far_line(s, own, focus, option, awake, t)
	if great:
		return {}
	if focus:
		match "contested" if focus.stage.get("last", false) else focus.st:
			"assault":
				return _assault(s, focus)
			"contested":
				return _stage(s, focus, feet)
		return {"kind": "warn", "id": focus.id, "name": focus.name, "left": ceili(s.left(focus.until)), "from": focus.breach, "chief": focus.fight.get("chief", false), "lookout": s.looked_out(focus)}
	if far:
		var way := Sectors.travel(own, far)
		return {"kind": "far", "id": far.id, "name": far.name, "metres": WorldMap.metres(way.far), "walk": way.walk, "drive": way.drive, "left": ceili(s.left(far.until))}
	if s.stand_until:
		return {"kind": "stand", "left": ceili(s.left(s.stand_until))}
	var at := s.row(here)
	if at and at.st == "held":
		return {"kind": "held", "id": at.id, "name": at.name, "level": at.level, "barred": s.barred(at), "points": _holes(at, feet).points + _task(s, at, feet).get("points", []), "task": _task(s, at, feet).get("k", ""), "nest": at.nest, "sign": at.sign, "post": at.post}
	if at and t - _named < ENTER:
		return {"kind": "enter", "id": at.id, "name": at.name, "st": at.st, "defence": at.defence, "gives": at.gives, "sign": at.sign}
	return {}


func _walk(s: Sectors, feet: Vector3, t: int) -> void:
	var to := s.sector_at(feet)
	if here == "" or not s.rows.has(here):
		here = to
	if to == here:
		_next = ""
		return
	if to != _next:
		_next = to
		_next_from = t
	var a := s.row(here).seed
	var b := s.row(to).seed
	if t - _next_from >= ENTER or (Vector2(feet.x, feet.z) - (a + b) / 2.0).dot((b - a).normalized()) >= INSIDE:
		here = to
		_next = ""
		_named = t


func takes_part(s: Sectors.Sector, own: Vector2) -> bool:
	return s.id == here or s.at().distance_to(own) < LIVE


## The most urgent fight that this player is in.
func _focus(s: Sectors, own: Vector2) -> Sectors.Sector:
	var best: Sectors.Sector = null
	var least := INF
	for id in s.rows:
		var x := s.rows[id]
		var rank := Sectors.FIGHTS.find("contested" if x.stage.get("last", false) else x.st)
		if rank < 0 or not takes_part(x, own):
			continue
		var cost := rank * 1e6 + (0.0 if id == here else x.at().distance_to(own) + 1.0)
		if cost < least:
			least = cost
			best = x
	return best


## The titles and the bell for what changed since the last look.
func _compare(s: Sectors, own: Vector2, focus: Sectors.Sector, awake: bool, t: int) -> void:
	for id in s.rows:
		var x := s.rows[id]
		var was: String = _was.get(id, "")
		_was[id] = x.st
		if awake and was != "" and takes_part(x, own):
			_tell_step(x)
		_steps[id] = _step(x)
		if was == x.st:
			continue
		if x.st != "threatened":
			_told.erase(id)
			_chiefs.erase(id)
		else:
			_new_at = t
		if was == "" or not awake or not takes_part(x, own):
			continue
		if x.st == "free" and was == "contested":
			said.append({"title": "war.freed", "mood": "win", "id": id})
		elif x.st == "free" and was == "assault" and not x.feint:
			said.append({"title": "war.holds", "mood": "win", "id": id})
		elif x.st == "held" and was in Sectors.OURS:
			said.append({"title": "war.lost", "mood": "bad", "id": id})
		elif x.st == "held" and was == "contested":
			said.append({"title": "war.kept", "mood": "bad", "id": id})
		elif x.st == "threatened" and x == focus:
			said.append(BELL)


## Stage 2 to 4 of an attempt; "3 build" = the flare rose.
static func _step(x: Sectors.Sector) -> String:
	var n := int(x.stage.get("n", 0))
	return "" if n < 2 else "3 build" if n == 3 and x.stage_until else str(n)


func _tell_step(x: Sectors.Sector) -> void:
	var was: String = _steps.get(x.id, "")
	var now := _step(x)
	if now == was or now == "":
		return
	var last: bool = x.stage.get("last", false)
	var row: Array = LAST[now] if last else STEPS["4 lost" if was == "4" else now]
	var task := SectorTask.of(x)
	if last:
		pass
	elif now == "2" and task and not task.get("failed", false):
		row = ["task.%s" % task.k, "task.or", "bad"]
	elif now == "3" and x.worked:
		row = ["task.%s.done" % x.worked, "war.flare", "win"]
	said.append({"title": row[0], "mood": row[2], "id": x.id}.merged({"sub": row[1]} if row[1] else {}))


func _far_line(s: Sectors, own: Vector2, focus: Sectors.Sector, option: int, awake: bool, t: int) -> Sectors.Sector:
	if focus and focus.st == "threatened":
		_told[focus.id] = true
	if t - _far_from >= FAR_GAP and t - _new_at >= GATHER:
		var best: Sectors.Sector = null
		for id in s.rows:
			var x := s.rows[id]
			if x.st != "threatened" or _told.has(id) or option > NEIGHBOURS or (option == NEIGHBOURS and not (s.row(here) and id in s.row(here).near)):
				continue
			if best == null or x.at().distance_to(own) < best.at().distance_to(own):
				best = x
		if best:
			_told[best.id] = true
			_far = best.id
			_far_from = t
			if awake:
				said.append(TICK)
	var now := s.row(_far)
	return now if now and now.st == "threatened" and t - _far_from < FAR else null


func _assault(s: Sectors, x: Sectors.Sector) -> Dictionary:
	var out := {"kind": "assault", "id": x.id, "name": x.name, "defence": x.defence, "alone": x.alone}
	if x.fight:
		out.merge({"wave": int(x.fight.get("wave", 0)), "waves": int(x.fight.get("waves", 0)), "rests": x.fight.st != "wave",
			"part": float(x.fight.get("left", 0)) / x.fight.total if x.fight.get("total") else 0.0, "lives": int(x.fight.get("lives", 0))})
		if x.fight.st != "wave":
			out.left = ceili(s.left(x.fight_until))
			out.from = x.fight.get("from", x.breach)
	return out


## The open holes of a sector near the player: {points (the marks), least (m to the nearest one, INF = none)}.
static func _holes(x: Sectors.Sector, feet: Vector3) -> Dictionary:
	var points: Array[Array] = []
	var least := INF
	var holes: Array = x.stage.get("holes", [])
	for i in mini(holes.size(), x.breach.size()):
		if int(holes[i]):
			var p: Array = x.breach[i]
			var far := Vector2(p[0] - feet.x, p[2] - feet.z).length()
			least = minf(least, far)
			if far < HOLE:
				points.append(["hole", Vector3(p[0], p[1], p[2])])
	return {"points": points, "least": least}


## The other task of an attempt, for the one who stands at `feet`.
static func _task(s: Sectors, x: Sectors.Sector, feet: Vector3) -> Dictionary:
	if x.stage.is_empty():
		return {}
	var out := SectorTask.state(x, feet, s.folk())
	if out.has("near"):
		x.gate_near = out.near
	return out


func _stage(s: Sectors, x: Sectors.Sector, feet: Vector3) -> Dictionary:
	var n := int(x.stage.get("n", 0))
	var out := {"kind": "stage", "n": n, "id": x.id, "name": x.name, "level": x.level, "last": x.stage.get("last", false)}
	if n == 2:
		var near := _holes(x, feet)
		out.points = near.points
		out.holes = x.stage.get("holes", []).map(func(h: Variant) -> int: return int(h))
		if near.least < INF:
			out.metres = WorldMap.metres(near.least)
		var task := _task(s, x, feet)
		if task:
			out.points = task.points + out.points
			out.task = {"k": task.k, "step": task.step, "on": task.get("on", []), "metres": WorldMap.metres(task.least) if task.least < INF else ""}
	elif n > 2:
		out.points = [["flag", x.sp]]
	out.full = bool(x.stage.get("full", false))
	if n == 3:
		out.left = ceili(s.left(x.stage_until))
		out.wait = ceili(s.left(x.wait_until))
		out.ready = x.ready
	elif n == 4:
		if x.stage_most:
			out.part = float(x.stage.get("zombies", 0)) / x.stage_most
		out.lives = int(x.stage.get("lives", 0))
		if x.stage.get("boss"):
			out.boss = x.stage.boss
	return out
