extends RefCounted
## The rules of the server for the doors (src/game/breach.rs), as far as the tests of the page need them: who strikes, when, what it does.

const FIRST := 0.90
const NEXT := 0.75

var doors: Dictionary = {}          ## the number -> its state, as the event has it
var most := 1                       ## doors of a house at one time

var _net: Object
var _zombies: Node
var _read := 0


func _init(net: Object, zombies: Node) -> void:
	_net = net
	_zombies = zombies


func reset() -> void:
	doors.clear()
	_read = 0


func _tell(d: Dictionary) -> void:
	d.rev = int(d.get("rev", 0)) + 1
	var ev := {"t": "breach", "d": float(d.d), "rev": float(d.rev), "dmg": float(d.dmg), "need": float(d.need), "crew": d.crew.map(func(id: int) -> float: return float(id)), "left": 2.0 - d.held, "side": float(d.side)}
	if d.town:
		ev.town = true
	if d.crew:
		ev.at = d.at
	if d.brace:
		ev.brace = float(d.brace)
	if d.broken:
		ev.broken = true
	_net.event.emit(ev)


## Once in a frame of the test.
func step() -> void:
	var now: float = _zombies.doors.now()
	if _net.sent.size() < _read:
		_read = 0
	while _read < _net.sent.size():
		var e: Dictionary = _net.sent[_read]
		_read += 1
		if e.t == "zbash":
			_ask(e, now)
		elif e.t == "brace":
			var d: Dictionary = doors.get(ZombieDoors._key(e.get("town", false), int(e.d)), {})
			if d:
				d.brace = _net.my_id if e.on and d.held < 2 else 0
				_tell(d)
	for key: int in doors:
		var d: Dictionary = doors[key]
		if d.crew.is_empty():
			continue
		var was: int = d.crew[0]
		var size: int = d.crew.size()
		d.crew.assign(d.crew.filter(func(id: int) -> bool: return _zombies.all.has(id) and (_zombies.all[id].mode == ZombieKinds.Mode.BASH or now - d.came[id] < 0.6)))
		if d.crew.is_empty() or d.crew[0] != was:
			d.at = now + NEXT
			_tell(d)
		elif now >= d.at:
			_blow(d)
		elif d.crew.size() != size:
			_tell(d)


func _ask(e: Dictionary, now: float) -> void:
	var town: bool = e.get("town", false)
	var key := ZombieDoors._key(town, int(e.d))
	var b: ZombieDoors.Breach = _zombies.doors._door(town, int(e.d))
	var d: Dictionary = doors.get(key, {"d": int(e.d), "town": town, "dmg": 0, "need": b.need, "held": 0, "crew": [], "came": {}, "side": 1, "at": 0.0, "brace": 0, "broken": false})
	var busy := doors.values().filter(func(o: Dictionary) -> bool: return not o.crew.is_empty() and o != d).size()
	var z: Zombie = _zombies.all.get(int(e.z))
	if z == null or d.broken or int(e.z) in d.crew or d.crew.size() >= 3 or (d.crew.is_empty() and busy >= most):
		return
	doors[key] = d
	d.came[z.id] = now
	d.crew.append(z.id)
	if d.crew.size() == 1:
		d.at = now + FIRST
		d.side = 1 if (z.position - b.middle).dot(Vector3(b.along.z, 0, -b.along.x)) > 0.0 else -1
	_tell(d)


func _blow(d: Dictionary) -> void:
	var z: Zombie = _zombies.all[d.crew[0]]
	if z.k in [ZombieKinds.BRUTE, ZombieKinds.GLUTTON]:
		d.dmg = d.need
	elif d.brace and d.held < 2:
		d.held += 1
	else:
		d.dmg += 1
	if d.held >= 2:
		d.brace = 0
	d.at += NEXT
	if d.dmg >= d.need:
		d.broken = true
		d.crew.clear()
	_tell(d)
