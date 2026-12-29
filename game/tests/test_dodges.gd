extends RefCounted
## Zombies dodge the fire of a player (#191): the numbers of the clips, the offer of the server and the room for it, the way of the
## body, the shots before, in and after a dodge, a wall, a new owner, who comes late.

const Stage := preload("res://tests/test_zombies.gd")
const FRAME := 1.0 / 60.0
const Mode := ZombieKinds.Mode
const PLACE := Vector3(24, -0.96, -9)
const RUNNER := 1

var t: Object
var _stage: Object
var _zombies: Node
var _net: Node
var _world: World


func _start() -> void:
	if _stage == null:
		_stage = Stage.new()
		_stage.t = t
		await _stage._start()
		_zombies = _stage._zombies
		_net = _stage._net
		_world = _stage._world
	_stage._reset(PLACE)
	_net.clock = 100.0
	_net.time = 100.0


## A runner 9 m before the player, that runs to him.
func _runner(own := 1.0, more := {}) -> Zombie:
	var at := PLACE + Vector3(0, 0, -9)
	var z: Zombie = _stage._add(RUNNER, at, {"yaw": PI, "own": own}.merged(more, true))
	z.mode = Mode.RUN
	z.yaw = PI
	z.velocity = Vector3(0, 0, 5.0)
	z.landed = true
	z.track.reset(at, PI)
	z.draw = at
	return z


## `s` seconds of the game with the clock of the server.
func _run(s: float, each := Callable()) -> void:
	for i in roundi(s / FRAME):
		_net.clock += FRAME
		_net.time = _net.clock
		_zombies._process(FRAME)
		if each.is_valid():
			each.call()
		if i % 4 == 0:
			await (t as SceneTree).process_frame


func _offer(z: Zombie, clips: Array, n := 1, free := false) -> Dictionary:
	_net.sent.clear()
	_net.event.emit({"t": "zoffer", "z": float(z.id), "n": float(n), "by": 1.0, "c": clips.map(func(c: int) -> float: return float(c)), "free": free, "until": _net.clock + 0.3})
	var said: Array = _net.of("zready")
	return said[0] if said else {}


func _begin(z: Zombie, answer: Dictionary) -> void:
	_net.event.emit({"t": "zdodge", "z": float(z.id), "n": float(answer.n), "c": float(answer.c), "at": _net.clock + 0.15, "p": answer.p, "yaw": answer.yaw, "again": _net.clock + 9.0})


func test_the_clips_have_their_ways() -> bool:
	await _start()
	for rig: String in ["thin", "fem", "avg"]:
		var has: Dictionary = _zombies.horde._rigs[rig].clips
		for c: String in ZombieDodges.CLIPS:
			if rig == "avg" and not c in ["DodgeDuck", "DodgeFail"]:
				continue
			t.check(has.has(c), "%s has %s" % [rig, c])
			if has.has(c):
				t.check(absf(float(has[c][2]) - float(ZombieDodges.ways[c].s)) < 0.02, "%s of %s is as long as its way" % [c, rig])
	var left := ZombieDodges.way(ZombieDodges.LEFT, 1.0, 0.0)
	t.check(left.x < -0.8 and left.z < -0.5, "the step to the left goes to the left of the body: %s" % left)
	t.check(ZombieDodges.way(ZombieDodges.LEFT, 0.28, 0.0).length() < 0.5 and absf(ZombieDodges.way(0, 0.28, 0.0).x) < 0.03, "the body is still in the line in the tell")
	return true


func test_a_step_aside() -> bool:
	await _start()
	var z := _runner()
	var answer := _offer(z, [0, 1, 2])
	t.equal(int(answer.get("c", -1)), 0, "there is room for the first clip")
	_begin(z, answer)
	var start := Vector3(answer.p[0], answer.p[1], answer.p[2])
	var seen := {"fast": 0.0, "clip": false, "was": z.position}
	await _run(1.12, func() -> void:
		seen.fast = maxf(seen.fast, z.position.distance_to(seen.was) * 30.0)      # (a step of 1/30 s)
		seen.was = z.position
		seen.clip = seen.clip or (z.body.shot != null and z.body.shot.clip == "DodgeLeft"))
	var gone := z.position - start
	t.check(seen.clip, "the clip shows")
	# it looks to +z, so its left side is +x
	t.check(absf(gone.x - 0.85) < 0.12, "0.85 m to its left: %.2f" % gone.x)
	t.check(gone.z > 0.5 and gone.z < 1.3, "and a little ahead: %.2f" % gone.z)
	t.check(seen.fast < 9.0, "no jump: %.1f m/s" % seen.fast)
	var at := z.position
	await _run(0.6)
	t.check(z.dodge == null and z.body.shot == null and z.position.z - at.z > 1.0, "then it runs on: %.2f m" % (z.position.z - at.z))
	return true


func test_no_attack_while_it_dodges() -> bool:
	await _start()
	var z := _runner()
	_begin(z, _offer(z, [2]))
	_world.player.position = z.position + Vector3(0, 0, 1.6)
	await _run(1.0)
	t.equal(_net.of("zatk").size(), 0, "no attack in the clip")
	await _run(1.0)
	t.check(_net.of("zatk").size() > 0, "but after it")
	return true


## 3 cm of a wall beside it: it takes the other side; between two walls it ducks.
func test_a_wall_beside_it() -> bool:
	await _start()
	var walls: Array[StaticBody3D] = []
	var wall := func(x: float) -> void:
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		shape.shape.size = Vector3(0.2, 3, 12)
		body.add_child(shape)
		body.collision_layer = Site.LAYER_WORLD
		body.position = PLACE + Vector3(x, 1.5, -7)
		_world.add_child(body)
		walls.append(body)
	wall.call(0.7)
	await (t as SceneTree).physics_frame
	await (t as SceneTree).physics_frame
	t.equal(int(_offer(_runner(), [0, 1, 2]).get("c", -1)), 1, "a wall on the left: to the right")
	_zombies.clear()
	t.equal(int(_offer(_runner(), [1, 0, 2], 1, true).get("c", -1)), 1, "the side with more room")
	_zombies.clear()
	wall.call(-0.7)
	await (t as SceneTree).physics_frame
	await (t as SceneTree).physics_frame
	t.equal(int(_offer(_runner(), [0, 1, 2]).get("c", -1)), 2, "walls on both sides: it ducks")
	for body in walls:
		body.queue_free()
	_zombies.clear()
	await (t as SceneTree).physics_frame
	await (t as SceneTree).physics_frame
	# somebody stands where it would go
	var z := _runner()
	_stage._add(0, z.position + Vector3(1.0, 0, 1.4), {"own": 2.0})
	t.equal(int(_offer(z, [0, 1, 2]).get("c", -1)), 1, "another one on the left")
	# in an attack it has no time
	z = _runner()
	z.attack = {"clip": "AttackR"}
	t.check(not _offer(z, [0, 1, 2]).has("c"), "not in an attack")
	return true


## Shots at the middle of each part before, in and after each clip meet this part, or one that stands before it.
func test_shots_meet_the_body_of_the_clip() -> bool:
	await _start()
	var z := _runner()
	await _run(0.05)
	for c in ZombieDodges.CLIPS.size():
		var hits := 0
		var shots := 0
		var length: float = ZombieDodges.ways[ZombieDodges.CLIPS[c]].s
		for i in 12:
			z.body.pose(ZombieDodges.CLIPS[c], length * i / 11.0)
			z.body.advance(0.2)
			for title: String in ["head", "chest", "pelvis"]:
				var ends := z.body.capsule(z.body.parts.filter(func(p: Dictionary) -> bool: return p.part == title)[0])
				var at := (ends[0] + ends[1]) / 2.0
				shots += 1
				var hit := z.body.raycast(at + Vector3(0, 0, 9), Vector3(0, 0, -1), 20.0)
				hits += int(not hit.is_empty() and hit.position.distance_to(at) < 1.1)
		t.equal(hits, shots, "%s: each shot at the body meets it" % ZombieDodges.CLIPS[c])
	# the head is not where it was
	z.body.pose("Run1", 0.0)
	z.body.advance(0.2)
	var head := z.body.joint("head")
	z.body.pose("DodgeDuck", 0.5)
	z.body.advance(0.2)
	t.check(head.y - z.body.joint("head").y > 0.5, "a duck takes the head down by %.2f m" % (head.y - z.body.joint("head").y))
	return true


## 1000 shots at a runner that dodges: what the shooter hits in the picture that he sees stays a hit, also when the body goes on
## while the bullet flies (up to 0.1 s, as far as 35 m).
func test_a_hit_that_the_shooter_saw_stays() -> bool:
	await _start()
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var lost := 0
	var without := 0
	var tries := 0
	var way := Vector3(0, 0, -1)
	for i in 1000:
		if i % 50 == 0:
			_zombies.clear()
		var z: Zombie = _zombies.all.values()[0] if _zombies.all else _runner()
		if z.body == null:
			_zombies._body(z)
		var c := i % 5
		z.dodge = ZombieDodges.Dodge.new()
		z.dodge.clip = c
		z.dodge.from = PLACE + Vector3(0, 0, -9)
		z.dodge.yaw = PI
		var stand := func(time: float) -> void:
			z.body.position = z.dodge.from + ZombieDodges.way(c, time, PI)
			z.body.yaw = PI
			if time < 0.0:
				z.body.loop("Run1", 1.0, 0.0)
				z.body.stop(0.0)
			else:
				z.body.pose(ZombieDodges.CLIPS[c], time, 0.0)
			z.body.advance(0.2)
		var when := rng.randf_range(-0.1, 1.1)
		stand.call(when)
		var part: Dictionary = z.body.parts[rng.randi() % z.body.parts.size()]
		var ends := z.body.capsule(part)
		var from := ends[0].lerp(ends[1], rng.randf()) + Vector3(rng.randf_range(-0.05, 0.05), rng.randf_range(-0.05, 0.05), 12.0)
		var saw := z.body.raycast(from, way, 30.0)
		if saw.is_empty():
			continue
		tries += 1
		var poses: Array[Dictionary] = _zombies.dodges.seen(from, way)
		stand.call(when + rng.randf_range(0.01, 0.1))
		var hit: Dictionary = _zombies.hit(from, from + way * 30.0, poses)
		lost += int(hit.is_empty() or hit.dist > saw.dist + 0.001)
		without += int(_zombies.hit(from, from + way * 30.0).is_empty())
	t.check(tries > 800, "%d shots met the picture" % tries)
	t.equal(lost, 0, "lost hits")
	t.check(without > 0, "without the kept pose %d are lost" % without)
	return true


func test_a_wall_a_hit_and_a_new_owner_stop_it() -> bool:
	await _start()
	for why: String in ["hit", "own", "wall"]:
		_zombies.clear()
		var z := _runner()
		var answer := _offer(z, [0, 1, 2])
		_begin(z, answer)
		await _run(0.55)
		var was := z.draw
		_net.event.emit({"t": "zstop", "z": float(z.id), "n": float(int(answer.n) + 1), "at": _net.clock, "p": answer.p, "why": why})
		t.check(z.dodge != null, "%s: an old number stops nothing" % why)
		_net.event.emit({"t": "zstop", "z": float(z.id), "n": float(answer.n), "at": _net.clock, "p": answer.p, "why": why})
		if why == "own":
			_net.event.emit({"t": "zown", "z": [[float(z.id), 2.0]]})
			z.track.reset(z.draw, z.yaw)
		t.check(z.dodge == null, "%s: it stops" % why)
		_zombies._process(FRAME)
		t.check(z.draw.distance_to(was) < 0.2, "%s: no jump (%.2f m)" % [why, z.draw.distance_to(was)])
		t.equal(z.body.shot.clip if z.body.shot else "", "DodgeFail" if why == "wall" else "", "%s: what it shows" % why)
	return true


func test_who_comes_late_sees_the_rest() -> bool:
	await _start()
	var at := PLACE + Vector3(0, 0, -9)
	var z := _runner(2.0, {"dg": {"n": 4.0, "c": 1.0, "at": 99.5, "p": [at.x, at.y, at.z], "yaw": PI}})
	_zombies._process(FRAME)
	_zombies._process(FRAME)
	t.equal(z.body.shot.clip, "DodgeRight", "the clip of the others")
	t.check(absf(z.body.shot.time - 0.5) < 0.06, "at its time: %.2f" % z.body.shot.time)
	await _run(0.8)
	t.check(z.dodge == null and z.body.shot == null, "and its end")
	return true


## The weapons for `look`.
class Weapons extends Node:
	var alive := true
	var aimed := 1.0
	var current := 1
	var view := Transform3D.IDENTITY
	var on := Vector3.FORWARD

	func seat() -> Dictionary:
		return {}

	func aim_way(_w: int, _exact := false) -> Vector3:
		return on


func test_the_aim_goes_to_the_server() -> bool:
	await _start()
	var z := _runner(2.0)
	var weapons := Weapons.new()
	_world.modules[&"weapons"] = weapons
	_zombies._process(FRAME)
	weapons.view.origin = PLACE + Vector3(0, 1.6, 0)
	var at := func(bone: String) -> void:
		weapons.on = weapons.view.origin.direction_to(z.body.joint(bone))
	at.call("spine_02")
	_net.sent.clear()
	await _run(1.0, at.bind("spine_02"))
	var said: Array = _net.of("zaim")
	t.check(said.size() >= 9 and said.size() <= 11, "10 times in a second: %d" % said.size())
	t.equal([int(said[0].z), said[0].h, said[0].on], [z.id, false, true], "the chest")
	weapons.on = Vector3.UP
	_net.sent.clear()
	await _run(0.5)
	t.equal(_net.of("zaim").map(func(e: Dictionary) -> bool: return e.on), [false], "no more, once")
	weapons.aimed = 0.3
	_net.sent.clear()
	await _run(0.4, at.bind("spine_02"))
	t.equal(_net.of("zaim").size(), 0, "from the hip nobody aims")
	_world.modules.erase(&"weapons")
	weapons.free()
	return true


## The last one: its world goes, because the bodies of the worlds of all suites together must stay below the limit of the physics.
func test_the_world_goes() -> bool:
	if _stage:
		_world.queue_free()
		await (t as SceneTree).process_frame
		await (t as SceneTree).process_frame
	t.check(not is_instance_valid(_world), "the world of this suite is free")
	_stage = null
	return true
