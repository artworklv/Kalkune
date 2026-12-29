extends RefCounted
## The dead break a door (zombies/doors.gd) by the clock and the rules of the server (breach_host.gd): who stands where, the clips at the
## time of the blow, the leaf in pieces, the hole for a bullet, the player who holds the leaf.

const FRAME := 1.0 / 60.0
const Mode := ZombieKinds.Mode

var t: Object
var _suite: Object
var _world: World
var _zombies: Node
var _net: Object
var _flat := -1


func _start() -> void:
	if _suite == null:
		_suite = load("res://tests/test_zombies.gd").new()
		_suite.set("t", t)
		await _suite._start()
		_world = _suite._world
		_zombies = _suite._zombies
		_net = _suite._net
		# the pieces come from the worker of the destruction
		var destruction: Node = load("res://destruction/destruction.gd").new()
		_world.meta = await Files.json("models/k16_meta.json")
		_world.kv = await Files.json("models/kvartal.json")
		_world.modules[&"destruction"] = destruction
		_world.add_child(destruction)
		await destruction.setup(_world)
		for d in _world.site.doors:
			if d.house == 0 and d.kind == "apt_door" and d.closed.origin.y < 0.5:
				_flat = d.index
				break
		await destruction.leaf({"door": _flat, "slot": 0, "dents": 0, "side": 1})      # the first answer reads the house


## The door number `index` with somebody `inside` m behind it and zombies before it.
func _door(index: int, inside := 1.6) -> ZombieDoors.Breach:
	_suite._reset(Vector3.ZERO)
	await _frames(2)
	var b: ZombieDoors.Breach = _zombies.doors._door(false, index)
	# the flat is where the leaf opens to: the side with more room
	var side := 1
	if _world.ray(b.middle + Vector3(0, 1, 0) + b.out() * 0.3, b.middle + Vector3(0, 1, 0) + b.out() * 6.0, Site.LAYER_WORLD).get("position", b.out() * 99.0).distance_to(b.middle) > \
			_world.ray(b.middle + Vector3(0, 1, 0) - b.out() * 0.3, b.middle + Vector3(0, 1, 0) - b.out() * 6.0, Site.LAYER_WORLD).get("position", b.out() * 99.0).distance_to(b.middle):
		side = -1
	b.side = side
	_world.player.position = b.middle - b.out() * inside
	return b


func _frames(n: int) -> void:
	for i in n:
		await (t as SceneTree).physics_frame


## How far the hand of the blow is from the plane of the leaf, + = on the side of the dead.
func _gap(z: Zombie, b: ZombieDoors.Breach) -> float:
	return minf((z.body.joint("hand_r") - b.middle).dot(b.out()), (z.body.joint("hand_l") - b.middle).dot(b.out()))


func test_a_walker_breaks_a_flat_door() -> bool:
	await _start()
	var b := await _door(_flat)
	var leaf := _world.site.doors[_flat]
	var z: Zombie = _suite._add(0, b.middle + b.out() * 1.5)
	var began := [INF]
	var blows: Array[float] = []
	var strikes := [0]
	var least := [INF]
	var gaps: Array[float] = []
	var stages := {}
	await _suite._run(9.0, func() -> bool:
		var d: ZombieDoors.Breach = _zombies.doors.all.get(_flat)
		if d == null:
			return false
		if d.crew and began[0] == INF:
			began[0] = _zombies.doors.now()
			b = d
		if d.strikes() > strikes[0]:
			strikes[0] = d.strikes()
			blows.append(_zombies.doors.now() - began[0])
			gaps.append(_gap(z, d))
			stages[d.dmg] = [d.view != null and d.view.ready_to_show, leaf.veiled, d.view != null and d.view.open(d.middle + d.out() + Vector3(0, 1.35, 0), d.middle - d.out() + Vector3(0, 1.35, 0))]
		if d.crew:
			least[0] = minf(least[0], (z.position - d.middle).dot(d.out()))
		return d.broken and d.view != null and d.view.fallen())
	t.equal(blows.size(), 5, "five blows: %s" % [blows])
	for i in mini(blows.size(), 5):
		t.check(absf(blows[i] - 0.9 - 0.75 * i) < 0.04, "blow %d comes at its time: %.2f s" % [i + 1, blows[i]])
		if i < 4:
			t.check(gaps[i] < 0.17, "the hand is at the leaf at blow %d: the wrist %.2f m before it" % [i + 1, gaps[i]])
	t.check(least[0] > 0.5, "it does not stand in the leaf: %.2f m" % least[0])
	t.check(stages.get(2, [false])[0] and leaf.veiled, "the pieces are there with the cracks: %s" % stages)
	t.equal([stages.get(2, [0, 0, 1])[2], stages.get(3, [0, 0, 0])[2]], [false, true], "the hole opens at the third blow")
	t.check(leaf.gone, "the frame is empty")
	t.check(_net.of("zhit").is_empty(), "nobody is hit through the leaf")
	await _suite._run(1.8)
	t.check((z.position - b.middle).dot(-b.out()) > 0.4, "it comes in: %.2f m" % (z.position - b.middle).dot(-b.out()))
	await _suite._run(4.0, func() -> bool: return _net.of("zhit").size() > 0)
	t.check(_net.of("zhit").size() > 0, "and attacks")
	# the house is as new
	_net.event.emit({"t": "rebuild", "h": 0.0, "items": [], "by": 1.0})
	t.check(not leaf.gone and not leaf.veiled and not _zombies.doors.all.has(_flat), "the leaf hangs again")
	return true


func test_a_bullet_goes_through_the_hole_only() -> bool:
	await _start()
	var b := await _door(_flat)
	_suite._add(0, b.middle + b.out() * 1.2)
	await _suite._run(6.0, func() -> bool:
		var d: ZombieDoors.Breach = _zombies.doors.all.get(_flat)
		return d != null and d.dmg == 3 and d.view != null and d.view.ready_to_show)
	b = _zombies.doors.all[_flat]
	var trace := ShotTrace.new(_world)
	var through := func(up: float, beside: float) -> bool:
		var from := b.middle - b.out() * 1.0 + Vector3(0, up, 0) + b.along * beside
		return trace.reach(from, b.out(), 1.4).get("door", -1) != _flat
	t.equal([through.call(1.35, 0.0), through.call(1.35, 0.12), through.call(1.35, 0.25), through.call(1.0, 0.0), through.call(1.7, 0.0)], [true, true, false, false, false], "only the hole lets a bullet out")
	t.check(not _zombies.brain.sight(_zombies.all.values()[0], _world.player.position), "nobody sees through it to attack")
	return true


func test_who_holds_the_door() -> bool:
	await _start()
	var b := await _door(_flat, 0.8)
	_suite._add(0, b.middle + b.out() * 1.2)
	await _suite._run(2.0, func() -> bool: return _zombies.doors.all.has(_flat) and _zombies.doors.all[_flat].crew.size() > 0)
	b = _zombies.doors.all[_flat]
	var began: float = _zombies.doors.now()
	var eye := b.middle - b.out() * 0.8 + Vector3(0, 1.4, 0)
	var use: Dictionary = _zombies.usable(eye, eye + b.out() * 1.5)
	t.check(use.has("use") and use.text == I18n.text("door.hold"), "the use key holds the leaf: %s" % use)
	t.check(_zombies.usable(eye + b.out() * 1.6, eye).is_empty(), "not from the side of the dead")
	t.check(_zombies.usable(eye - b.out() * 0.7, eye + b.out() * 1.5).is_empty(), "not from farther than an arm")
	_world.player.keys[&"use"] = true
	use.use.call()
	await _suite._run(0.4)
	t.equal([b.brace, _zombies.doors.holds()], [1, true], "after 0.25 s he holds it")
	await _suite._run(8.0, func() -> bool: return b.broken)
	t.check(b.broken and absf(_zombies.doors.now() - began - 5.40) < 0.12, "two more blows: %.2f s" % (_zombies.doors.now() - began))
	t.equal([b.held, _zombies.doors.holds()], [2, false], "then his arms are done")
	_world.player.keys.erase(&"use")
	# a tap opens the door
	b = await _door(_flat, 0.8)
	_suite._add(0, b.middle + b.out() * 1.2)
	await _suite._run(2.0, func() -> bool: return _zombies.doors.all.has(_flat) and _zombies.doors.all[_flat].crew.size() > 0)
	_world.player.camera.global_position = eye
	_world.player.keys[&"use"] = true
	_zombies.usable(eye, eye + b.out() * 1.5).use.call()
	await _suite._run(0.1)
	_world.player.keys.erase(&"use")
	await _suite._run(0.1)
	t.check(_world.site.doors[_flat].target != 0.0 and _net.of("brace").is_empty(), "a tap opens it")
	_world.site.turn(_flat, 0.0, true)
	return true


func test_helpers_and_the_heavy_ones() -> bool:
	await _start()
	var b := await _door(_flat)
	var list: Array[Zombie] = []
	for i in 4:
		list.append(_suite._add([0, 1, 0, 0][i], b.middle + b.out() * (1.2 + 0.5 * i), {"v": float(i)}))
	await _suite._run(3.2)
	b = _zombies.doors.all[_flat]
	t.equal(b.crew.size(), 3, "three at the leaf")
	t.check(b.dmg in [3, 4], "one blow at a time: %d" % b.dmg)
	for i in b.crew.size():
		for k in i:
			var d: float = _zombies.all[b.crew[i]].position.distance_to(_zombies.all[b.crew[k]].position)
			t.check(d > 0.4, "the bodies %d and %d stand apart: %.2f m, %s" % [i, k, d, b.crew.map(func(id: int) -> Vector3: return Vector3((_zombies.all[id].position - b.middle).dot(b.along), 0, (_zombies.all[id].position - b.middle).dot(b.out())))])
	t.check(b.crew.slice(1).all(func(id: int) -> bool: return _zombies.all[id].body.base.clip.begins_with("DoorPress")), "the others push")
	# the first one dies: the next one goes on
	var first: int = b.crew[0]
	_net.event.emit({"t": "zdie", "z": float(first), "by": 2.0, "part": 0.0, "w": 1.0, "p": [0.0, 0.0, 0.0], "gib": false})
	await _suite._run(0.2)
	t.check(b.crew.size() > 0 and b.crew[0] != first and b.dmg >= 3, "another one strikes, the damage stays: %s" % [[b.crew, b.dmg]])
	# a brute
	b = await _door(_flat)
	var z: Zombie = _suite._add(7, b.middle + b.out() * 1.6, {"hp": 2600.0, "max": 2600.0})
	var s: float = await _suite._run(5.0, func() -> bool: return _zombies.doors.all.has(_flat) and _zombies.doors.all[_flat].broken)
	t.check(_zombies.doors.all[_flat].broken and s < 2.2, "a brute needs one blow: %.2f s" % s)
	t.check(_net.of("zsmash").is_empty(), "and no hole in the wall")
	await _suite._run(1.5)
	t.check((z.position - b.middle).dot(b.out()) < 0.0, "it is in the flat")
	return true


func test_a_late_join() -> bool:
	await _start()
	var b := await _door(_flat)
	var at := b.middle
	_net.event.emit({"t": "welcome", "zombies": [], "breaches": [{"d": float(_flat), "rev": 9.0, "dmg": 5.0, "need": 5.0, "crew": [], "left": 2.0, "broken": true, "side": 1.0}]})
	_world.player.position = at + Vector3(0, 0, 2)
	_world.player.camera.global_position = at + Vector3(0, 1.6, 2)
	await _suite._run(0.6)
	b = _zombies.doors.all[_flat]
	t.check(_world.site.doors[_flat].gone and b.view != null and b.view.fallen(), "the leaf lies there")
	_net.event.emit({"t": "breach", "d": float(_flat), "rev": 8.0, "dmg": 1.0, "need": 5.0, "crew": [], "left": 2.0, "side": 1.0})
	t.equal(b.dmg, 5, "older news do not count")
	_net.event.emit({"t": "welcome", "zombies": []})
	t.check(not _world.site.doors[_flat].gone and _zombies.doors.all.is_empty(), "a new game has whole doors")
	return true
