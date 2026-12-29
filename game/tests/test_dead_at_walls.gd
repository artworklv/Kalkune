extends RefCounted
## The dead at the sandbag walls (#130), with the real ways of the worker.

const FRAME := 1.0 / 30.0
const Mode := ZombieKinds.Mode
const Zombies := preload("res://tests/test_zombies.gd")
const Works := preload("res://works/works.gd")
const BreachHost := preload("res://tests/breach_host.gd")

var t: Object
var _base: Object
var _world: World
var _works: Node
var _zombies: Node


func _start() -> void:
	if _world:
		return
	_world = World.new()
	(t as SceneTree).root.add_child(_world)
	var player := Player.new()
	var camera := Camera3D.new()
	camera.name = "Camera"
	player.add_child(camera)
	_world.add_child(player)
	_world.player = player
	player.set_physics_process(false)
	player.set_process(false)
	_world.site = Site.new()
	_world.add_child(_world.site)
	var ground := StaticBody3D.new()
	ground.collision_layer = Site.LAYER_WORLD
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(80, 1, 80)
	ground.add_child(shape)
	ground.position = AT + Vector3(0, -0.5, 0)
	_world.add_child(ground)
	var net := Zombies.Net.new()
	for row: Array in [[&"net", net], [&"hud", Zombies.Hud.new()]]:
		_world.modules[row[0]] = row[1]
		_world.add_child(row[1])
	_works = Works.new()
	_world.modules[&"works"] = _works
	_world.add_child(_works)
	_works.setup(_world)
	_zombies = load("res://zombies/zombies.gd").new()
	_world.modules[&"zombies"] = _zombies
	_world.add_child(_zombies)
	_zombies.setup(_world)
	_zombies.set_process(false)
	_base = Zombies.new()
	_base.t = t
	_base._world = _world
	_base._zombies = _zombies
	_base._net = net
	_base._host = BreachHost.new(net, _zombies)
	await _zombies.horde.load_models()
	await _frames(2)

const AT := Vector3(3000, 0, 3000)      ## away from the bodies of the other suites


func _frames(n: int) -> void:
	for i in n:
		await (t as SceneTree).physics_frame


## A ring of 8 straight pieces round `AT`.
func _ring(share := 1.0) -> void:
	var rows := []
	for i in 8:
		var a := i * TAU / 8.0
		var at := AT + Vector3(sin(a), 0, cos(a)) * 2.414
		rows.append([i + 1, 0, at.x, at.y, at.z, a, 240 * share, 24, 1, 0])
	_works.demo(rows)
	for i in 40:
		_works._process(0.02)
		await (t as SceneTree).process_frame


## One zombie of the kind `k` 12 m before the ring runs until it can hit the player in it. [s from the wall to him, what it did there].
func _comes(k: int, more := {}, most := 60.0) -> Dictionary:
	_base._reset(AT)
	var z: Zombie = _base._add(k, AT + Vector3(0.3, 0, 12), more)
	var out := {"touch": INF, "in": INF, "does": {}, "still": 0.0, "z": z, "longest": 0.0}
	var clock := [0.0, z.position]
	await _base._run(most, func() -> bool:
		clock[0] += 1.0 / 60.0
		var far := z.position.distance_to(AT)
		if far < 3.7:
			out.touch = minf(out.touch, clock[0])
		if z.over:
			out.does[z.over.does] = true
		out.still = 0.0 if z.over or z.mode in [Mode.AIR, Mode.CHARGE] or z.attack or z.position.distance_to(clock[1]) > 0.3 else out.still + 1.0 / 60.0
		if z.position.distance_to(clock[1]) > 0.3:
			clock[1] = z.position
		out.longest = maxf(out.longest, out.still if out.touch < INF else 0.0)
		_wear()
		if far < 1.7:
			out["in"] = clock[0]
		return far < 1.7)
	return out


## The server: each blow takes the damage of its kind.
func _wear() -> void:
	var net: Node = _base._net
	for ev: Dictionary in net.sent:
		if ev.t == "zwall" and not ev.has("done"):
			ev.done = true
			var z: Zombie = _zombies.all.get(ev.z)
			var p: Object = _works.pieces.get(ev.b)
			if z and p:
				_works.take({"t": "bhp", "l": [[p.id, maxf(0.0, p.health - DAMAGE[z.k]), 24, 0]]})
		elif ev.t == "zsmash" and not ev.has("done"):
			ev.done = true
			for p: Object in _works.near(Vector3(ev.p[0], 0, ev.p[2]), 1.3):
				_works.take({"t": "bhp", "l": [[p.id, 0, 24, 0]]})

## Of a blow of each kind at a wall: the server.
const DAMAGE := [12, 10, 24, 10, 10, 18, 10, 165, 90, 135]


## A closed ring is no safe place: each kind comes in, by its own way.
func test_a_closed_ring_holds_nobody() -> bool:
	await _start()
	var ways := {0: ZombieWalls.Do.CLIMB, 1: ZombieWalls.Do.LEAP, 2: ZombieWalls.Do.TEAR, 3: ZombieWalls.Do.TEAR, 4: ZombieWalls.Do.CLIMB, 5: ZombieWalls.Do.LEAP, 6: ZombieWalls.Do.CLIMB}
	for k in 8:
		await _ring()
		var r: Dictionary = await _comes(k, {}, 90.0)
		var title: String = ZombieKinds.KINDS[k].id
		print("%s: %.1f s from the wall to him, does %s, still for %.1f s, sent %s" % [title, r["in"] - r.touch, r.does.keys(), r.longest, _count()])
		t.check(r["in"] < INF, "%s comes in: at %s, %s" % [title, r.z.position - AT, r.does])
		t.check(r.longest < 4.0, "%s does not stand still for %.1f s" % [title, r.longest])
		if ways.has(k):
			t.equal(r.does.keys(), [ways[k]], "%s does it in its way" % title)
			t.check(r["in"] - r.touch < (10.0 if ways[k] != ZombieWalls.Do.TEAR else 60.0), "%s needs %.1f s" % [title, r["in"] - r.touch])
	return true


## Without a leg or without both arms nobody climbs. A hit throws a climber back in the first half only; a lost leg always.
func test_who_cannot_climb_tears() -> bool:
	await _start()
	await _ring()
	for row: Array in [[0, ZombieKinds.LEG_L, 24.0], [1, ZombieKinds.ARMS, 40.0]]:
		await _ring(0.4)
		var r: Dictionary = await _comes(row[0], {"lost": float(row[1])}, 60.0)
		t.equal([r.does.keys(), r["in"] < INF], [[ZombieWalls.Do.TEAR], true], "kind %d without %d: %s" % [row[0], row[1], r.does])
	await _ring()
	_base._reset(AT)
	var fell := 0
	var ks := []
	for i in 12:
		_zombies.clear()
		var z: Zombie = _base._add(0, AT + Vector3(0.1, 0, 3.4))
		await _base._run(4.0, func() -> bool: return z.over != null and z.over.t > 0.8)
		var from := z.position
		var k := z.over.t / z.over.length if z.over else -1.0
		ks.append(snappedf(k, 0.01))
		_base._net.event.emit({"t": "zhurt", "z": float(z.id), "by": 2.0, "hp": 80.0, "lost": 0.0, "part": 0.0})
		if z.over == null:
			fell += 1
			await _base._run(0.6)
			t.check(z.position.z - AT.z > 3.0 and absf(z.position.y) < 0.1, "it falls to the side where it came from: %s, from %s" % [z.position - AT, from - AT])
	t.check(fell > 1 and fell < 11, "a hit throws about each second one back: %d of 12, at %s" % [fell, ks])
	_zombies.clear()
	var late: Zombie = _base._add(0, AT + Vector3(0.1, 0, 3.4))
	await _base._run(5.0, func() -> bool: return late.over != null and late.over.t > 1.9)
	_base._net.event.emit({"t": "zhurt", "z": float(late.id), "by": 2.0, "hp": 80.0, "lost": float(ZombieKinds.LEG_R), "part": 5.0})
	await _base._run(1.0)
	t.check(late.position.distance_to(AT) < 2.2 and late.crawls(), "over the top it falls to the other side: %s" % [late.position - AT])
	return true


## The page of another player finds the wall and the clip by itself, from the place, the look and the mode.
func test_the_other_page() -> bool:
	await _start()
	await _ring()
	_base._reset(AT)
	for row: Array in [[0, Mode.AIR], [1, Mode.AIR], [2, Mode.BASH]]:
		_zombies.clear()
		var z: Zombie = _base._add(row[0], AT + Vector3(0.1, 0, 3.6))
		await _base._run(4.0, func() -> bool: return z.over != null and z.over.t > 0.05)
		var own := z.over
		z.draw = z.position
		_zombies.brain.walls._look(z)
		t.check(z.seen != null and own != null, "the wall is there for the others")
		if z.seen and own:
			t.equal([z.seen.does, z.seen.id, z.seen.length], [own.does, own.id, own.length], "kind %d looks the same" % row[0])
			t.check(z.seen.way.dot(own.way) > 0.99, "it goes the same way")
	return true


## Three beat at the piece before it and stand on the last places of its way: it takes a place at the next piece, and does not turn round
## behind them.
func test_who_comes_late_takes_the_next_piece() -> bool:
	await _start()
	_works.demo(range(5).map(func(i: int) -> Array: return [i + 1, 0, AT.x + 2.0 * (i - 2), AT.y, AT.z + 4.0, 0.0, 240, 24, 1, 0]))
	for i in 40:
		_works._process(0.02)
		await (t as SceneTree).process_frame
	_base._reset(AT)
	for i in 3:
		var z := _base._add(2, AT + Vector3(0.65 * (i - 1), 0, 4.68)) as Zombie
		z.landed = true
		z.over = ZombieWalls.Over.new()
		z.over.id = 3
		z.over.does = ZombieWalls.Do.TEAR
		z.over.spot = z.position
		z.over.way = Vector3(0, 0, -1)
	var brain := _zombies.brain as ZombieBrain
	for kind: int in [2, 3]:
		var late := _base._add(kind, AT + Vector3(0.1, 0, 5.4)) as Zombie
		late.landed = true
		late.way = PackedFloat32Array([AT.x + 0.25, 0, AT.z + 4.75, -1, 0, AT.x + 0.25, 0, AT.z + 4.43, -1, 0, AT.x + 0.25, 0, AT.z + 3.57, -8, 0, AT.x + 0.25, 0, AT.z + 3.25, -1, 0])
		brain._hunt = brain.prey
		brain.begin()
		brain._walk(late, FRAME, AT, 5.4, 0.0, 1.5)
		t.check(late.over != null and late.over.id != 3, "kind %d goes to another piece: %s" % [kind, late.over.id if late.over else "none"])
	_base._reset(AT)
	return true


## At most 3 beat at one piece, and nobody stands still.
func test_a_crowd_at_a_wall() -> bool:
	await _start()
	_works.demo(range(11).map(func(i: int) -> Array: return [i + 1, 0, AT.x + 2.0 * (i - 5), AT.y, AT.z + 4.0, 0.0, 240, 24, 1, 0]))
	for i in 40:
		_works._process(0.02)
		await (t as SceneTree).process_frame
	_base._reset(AT)
	var all: Array[Zombie] = []
	for i in 14:
		all.append(_base._add([2, 0, 3, 2, 0, 6, 3][i % 7], AT + Vector3((i % 7) * 0.7 - 2.0, 0, 9 + (i / 7) * 1.2)))
	var most := [0, 0.0, []]
	var still := {}
	var at := {}
	await _base._run(25.0, func() -> bool:
		var beats := {}
		for z in all:
			if z.over and z.over.does == ZombieWalls.Do.TEAR and z.over.t >= 0.0:
				beats[z.over.id] = beats.get(z.over.id, 0) + 1
			var works: bool = z.over != null or z.mode in [Mode.AIR, Mode.STAGGER, Mode.CHARGE] or not z.attack.is_empty() or z.position.distance_to(AT) < 2.5
			if works or z.position.distance_to(at.get(z.id, Vector3.INF)) > 0.3:
				at[z.id] = z.position
				still[z.id] = 0.0
			else:
				still[z.id] += 1.0 / 60.0
				if still[z.id] > most[1]:
					most[1] = still[z.id]
					most[2] = [z.k, z.mode, z.position - AT, z.side_time, z.over != null]
		for id: int in beats:
			most[0] = maxi(most[0], beats[id])
		return false)
	t.check(most[0] > 0 and most[0] <= 3, "%d beat at one piece" % most[0])
	t.check(most[1] < 3.5, "the longest stands still for %.1f s: %s" % [most[1], most[2]])
	t.check(all.filter(func(z: Zombie) -> bool: return z.k in [0, 6] and z.position.z < AT.z + 3.5).size() >= 4, "those who climb are over it")
	return true


func _count() -> Dictionary:
	var out := {}
	for ev: Dictionary in _base._net.sent:
		out[ev.t] = out.get(ev.t, 0) + 1
	return out
