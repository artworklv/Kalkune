class_name SectorWork
extends RefCounted
## What the use key does for a sector that players take back: it shuts a hole by hand and raises the flare while it is down, and at the
## strongpoint it ends the time to build. A switch of a pump (SectorTask) is work like a hole. The server
## counts the time and the hands; the page tells it that the key is down.

const FLARE := -1                  ## in the place of the number of a hole
const READY := -2                  ## one press: this player needs no more time to build
const HOLE_R := 2.3                ## m: 0.2 m inside the limit of the server
const FLARE_R := 8.8
const HIGH := 3.0
const HOLE_S := 12.0               ## s of work for one
const FLARE_S := 5.0
const SAY := 0.4                   ## s: the server wants to hear it each second

var held := {}                     ## {id, hole} while the key is down

var _say_in := 0.0


static func _near(at: Vector3, feet: Vector3, r: float) -> bool:
	return Vector2(at.x - feet.x, at.z - feet.z).length() <= r and absf(at.y - feet.y) < HIGH


## The work at `feet`: {id, hole}, {} = none.
static func at(s: Sectors, feet: Vector3) -> Dictionary:
	for id in s.rows:
		var x := s.rows[id]
		if x.stage.is_empty():
			continue
		var n := int(x.stage.n)
		if n <= 2:
			var holes: Array = x.stage.get("holes", [])
			for i in mini(holes.size(), x.breach.size()):
				if int(holes[i]) and _near(Vector3(x.breach[i][0], x.breach[i][1], x.breach[i][2]), feet, HOLE_R):
					return {"id": id, "hole": i}
			var k := SectorTask.switch_at(x, feet)
			if k >= 0:
				return {"id": id, "hole": k}
		elif n == 3 and _near(x.sp, feet, FLARE_R):
			if x.stage_until == 0 and s.left(x.wait_until) <= 0.0:
				return {"id": id, "hole": FLARE}
			if s.left(x.stage_until) > 0.0 and not x.ready:
				return {"id": id, "hole": READY}
	return {}


static func full(hole: int) -> float:
	return FLARE_S if hole == FLARE else SectorTask.SWITCH_S if hole >= SectorTask.SWITCH else HOLE_S


## The part of the work that is done, 0..1. All pages see the work of all hands.
static func part(s: Sectors, work: Dictionary) -> float:
	var x := s.row(work.id)
	for w: Array in x.stage.get("work", []):
		if int(w[0]) == work.hole:
			var left := float(w[1]) - (s.now() - x.stage_at) / 1000.0
			return clampf(1.0 - left * float(w[2]) / full(work.hole), 0.0, 1.0)
	return 0.0


func press(s: Sectors, feet: Vector3) -> void:
	held = at(s, feet)
	_say_in = 0.0


## Each frame; `down` = the use key is down and the player can work. Returns the event for the server, {} = nothing to say.
func step(s: Sectors, feet: Vector3, down: bool, delta: float) -> Dictionary:
	if held.is_empty():
		return {}
	if not down or at(s, feet) != held:
		held = {}
		return {}
	_say_in -= delta
	if _say_in > 0.0:
		return {}
	_say_in = SAY
	return {"t": "flare", "sector": held.id} if held.hole == FLARE else {"t": "dig", "sector": held.id, "hole": held.hole}
