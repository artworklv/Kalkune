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
const BELL := {"sound": "heavy_hit_metal", "level": 0.7, "rate": 0.45}
const TICK := {"sound": "light_click", "level": 0.5, "rate": 0.8}

var here := ""                   ## the sector under the feet; it changes a little behind the border
var said: Array[Dictionary] = []

var _next := ""
var _next_from := 0
var _named := -ENTER
var _was: Dictionary[String, String] = {}      ## id -> state at the last look
var _told: Dictionary[String, bool] = {}       ## warnings that had their line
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
	var far := _far_line(s, own, focus, option, awake, t)
	if great:
		return {}
	if focus:
		match focus.st:
			"assault":
				return _assault(s, focus)
			"contested":
				return _stage(s, focus, feet)
		return {"kind": "warn", "id": focus.id, "name": focus.name, "left": ceili(s.left(focus.until)), "from": focus.breach}
	if far:
		var way := Sectors.travel(own, far)
		return {"kind": "far", "id": far.id, "name": far.name, "metres": WorldMap.metres(way.far), "walk": way.walk, "drive": way.drive, "left": ceili(s.left(far.until))}
	if s.stand_until:
		return {"kind": "stand", "left": ceili(s.left(s.stand_until))}
	var at := s.row(here)
	if at and at.st == "held":
		return {"kind": "held", "id": at.id, "name": at.name, "level": at.level, "barred": s.barred(at)}
	if at and t - _named < ENTER:
		return {"kind": "enter", "id": at.id, "name": at.name, "st": at.st, "defence": at.defence, "gives": at.gives}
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


func _part(s: Sectors.Sector, own: Vector2) -> bool:
	return s.id == here or s.at().distance_to(own) < LIVE


## The most urgent fight that this player is in.
func _focus(s: Sectors, own: Vector2) -> Sectors.Sector:
	var best: Sectors.Sector = null
	var least := INF
	for id in s.rows:
		var x := s.rows[id]
		var rank := Sectors.FIGHTS.find(x.st)
		if rank < 0 or not _part(x, own):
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
		if was == x.st:
			continue
		if x.st != "threatened":
			_told.erase(id)
		else:
			_new_at = t
		if was == "" or not awake or not _part(x, own):
			continue
		if x.st == "free" and was == "contested":
			said.append({"title": "war.freed", "mood": "win", "id": id})
		elif x.st == "free" and was == "assault":
			said.append({"title": "war.holds", "mood": "win", "id": id})
		elif x.st == "held" and was in Sectors.OURS:
			said.append({"title": "war.lost", "mood": "bad", "id": id})
		elif x.st == "threatened" and x == focus:
			said.append(BELL)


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
	var out := {"kind": "assault", "id": x.id, "name": x.name, "defence": x.defence}
	if x.fight:
		out.merge({"wave": int(x.fight.get("wave", 0)), "waves": int(x.fight.get("waves", 0)), "rests": x.fight.st != "wave",
			"part": float(x.fight.get("left", 0)) / x.fight.total if x.fight.get("total") else 0.0, "lives": int(x.fight.get("lives", 0))})
		if x.fight.st != "wave":
			out.left = ceili(s.left(x.fight_until))
			out.from = x.fight.get("from", x.breach)
	return out


func _stage(s: Sectors, x: Sectors.Sector, feet: Vector3) -> Dictionary:
	var n := int(x.stage.get("n", 1))
	var out := {"kind": "stage", "n": n, "id": x.id, "name": x.name, "level": x.level}
	var holes: Array = x.stage.get("holes", [])
	var points: Array[Array] = []
	if n <= 2:
		var least := INF
		for i in mini(holes.size(), x.breach.size()):
			if int(holes[i]) == 0:
				var p: Array = x.breach[i]
				var at := Vector3(p[0], p[1], p[2])
				var far := Vector2(at.x - feet.x, at.z - feet.z).length()
				least = minf(least, far)
				if far < HOLE:
					points.append(["hole", at])
		out.holes = holes.map(func(h: Variant) -> int: return int(h))
		if n == 2 and least < INF:
			out.metres = WorldMap.metres(least)
	else:
		points.append(["flag", x.sp])
		out.left = ceili(s.left(x.stage_until))
		if x.stage.has("ready"):
			out.ready = x.stage.ready
		if n == 4 and x.fight:
			out.part = float(x.fight.get("left", 0)) / x.fight.total if x.fight.get("total") else 0.0
			out.lives = int(x.fight.get("lives", 0))
	out.points = points
	return out
