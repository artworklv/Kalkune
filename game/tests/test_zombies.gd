extends RefCounted
## The siege: the kinds against the numbers of the server, a zombie that comes from the yard into a flat, an attack that a
## step aside avoids, the hits, the torn parts, the death, the messages of both sides.

const FRAME := 1.0 / 60.0
const Mode := ZombieKinds.Mode

## The module `net` without a link.
class Net extends Node:
	signal event(ev: Dictionary)
	signal zombies(data: PackedByteArray)
	signal closed(reason: String)
	var my_id := 1
	var mode := "play"
	var alive := true
	var seated := false
	var connected := true
	var welcome := {}
	var time := INF
	var clock := INF             ## of the server
	var sent: Array[Dictionary] = []
	var frames: Array[PackedByteArray] = []
	var parts: Array = []

	func server_time() -> float:
		return clock

	func send(ev: Dictionary) -> void:
		sent.append(ev)

	func send_bytes(data: PackedByteArray) -> void:
		frames.append(data)

	func send_part(kind: String, index: int, value: Variant) -> void:
		parts.append([kind, index, value])

	func of(kind: String) -> Array[Dictionary]:
		return sent.filter(func(e: Dictionary) -> bool: return e.t == kind)

## The HUD takes the states of the siege.
class Hud extends Node:
	var siege := Siege.new()
	var sector := Siege.new()
	var notes: Array = []
	var titles: Array[String] = []

	func note(parts: Array) -> void:
		notes.append(parts)

	var subs: Array[String] = []

	func title(text: String, _mood := "", sub := "") -> void:
		titles.append(text)
		subs.append(sub)

class Siege extends RefCounted:
	var state := {}
	var bosses := []
	var raid := {}

	func show_state(ev: Dictionary) -> void:
		state = ev

	func show_bosses(list: Array) -> void:
		bosses = list

	func show_raid(ev: Dictionary) -> void:
		raid = ev

var t: Object
var _world: World
var _zombies: Node
var _net: Net
var _hud: Hud
var _next := 0
var _host: BreachHost                ## the doors of the server

const BreachHost := preload("res://tests/breach_host.gd")


func _start() -> void:
	if _world:
		return
	var tree: SceneTree = t
	_world = World.new()
	tree.root.add_child(_world)
	var player := Player.new()
	var camera := Camera3D.new()
	camera.name = "Camera"
	player.add_child(camera)
	_world.add_child(player)
	_world.player = player
	_world.site = Site.new()
	_world.add_child(_world.site)
	await _world.site.build(Pack.open(await Files.fetch("models", Files.SITE)))
	_net = Net.new()
	_hud = Hud.new()
	for row: Array in [[&"net", _net], [&"hud", _hud]]:
		_world.modules[row[0]] = row[1]
		_world.add_child(row[1])
	_zombies = load("res://zombies/zombies.gd").new()
	_world.modules[&"zombies"] = _zombies
	_world.add_child(_zombies)
	_zombies.setup(_world)
	_zombies.set_process(false)
	_host = BreachHost.new(_net, _zombies)
	await _zombies.horde.load_models()
	await tree.physics_frame
	await tree.physics_frame


func _add(kind: int, at: Vector3, more := {}) -> Zombie:
	_next += 1
	_net.event.emit({"t": "zspawn", "z": [{"id": float(_next), "k": float(kind), "v": 0.0, "p": [at.x, at.y, at.z], "yaw": 0.0, "hp": 100.0, "max": 100.0, "lost": 0.0, "how": 0.0, "own": 1.0}.merged(more, true)]})
	return _zombies.all[_next]


func _run(seconds: float, until := Callable()) -> float:
	var s := 0.0
	while s < seconds:
		_zombies._process(FRAME)
		_host.step()
		s += FRAME
		await (t as SceneTree).process_frame
		if until.is_valid() and until.call():
			break
	return s


func _reset(at := Vector3(24, -0.96, -9)) -> void:
	_zombies.clear()
	_host.reset()
	_net.sent.clear()
	_net.frames.clear()
	_net.parts.clear()
	_net.alive = true
	_world.player.position = at


func test_kinds() -> bool:
	await _start()
	var clips: Dictionary = await Files.json("models/zombies_meta.json")
	t.equal(ZombieKinds.KINDS.size(), 10, "ten kinds")
	# hp, speed, reach, cooldown of the server (src/game/siege.rs)
	var rule := [[1.3, 1.5, 1.6], [5.0, 1.5, 1.0], [1.0, 1.7, 2.2], [1.0, 1.3, 1.4], [1.9, 1.5, 1.5], [5.4, 1.6, 1.6], [2.6, 1.5, 1.6], [2.2, 2.6, 2.6], [3.2, 2.0, 1.4], [1.1, 2.4, 2.8]]
	for k in 10:
		var kind := ZombieKinds.KINDS[k]
		t.equal([kind.speed, kind.reach, kind.cd], rule[k], "%s: the numbers of the server" % kind.id)
		var body: ZombieBody = _zombies.horde.create(k, 0)
		t.check(body != null and clips.looks.any(func(l: Dictionary) -> bool: return l.id == body.look.id and kind.id in l.kinds), "%s has a look" % kind.id)
		for clip: String in kind.attacks + kind.walk:
			t.check(body.has(clip), "%s has the clip %s" % [kind.id, clip])
		_zombies.horde.dispose(body)
	t.equal([ZombieKinds.wire("head"), ZombieKinds.wire("upperarm_l"), ZombieKinds.wire("lowerarm_r"), ZombieKinds.wire("thigh_l"), ZombieKinds.wire("calf_r"), ZombieKinds.wire("chest")], [1, 2, 3, 4, 5, 0], "the parts on the wire")
	t.equal([ZombieKinds.killer(237), ZombieKinds.killer(240), ZombieKinds.killer(5)], ["z.brute", "z.acid", ""], "what killed a player")
	return true


func test_skeleton() -> bool:
	await _start()
	var body: ZombieBody = _zombies.horde.create(0, 0)
	body.loop("Idle1")
	body.advance(0.1)
	var head := body.joint("head")
	var foot := body.joint("foot_l")
	t.check(head.y > 1.2 and head.y < 1.7 and foot.y < 0.2, "a walker stands: head %.2f, foot %.2f" % [head.y, foot.y])
	var front := body.raycast(Vector3(0, 1.1, -5), Vector3(0, 0, 1), 20.0)
	t.check(front.get("part", "") in ["chest", "pelvis", "lowerarm_l", "lowerarm_r", "upperarm_l", "upperarm_r"], "a ray at the chest hits %s" % front)
	var ends := body.capsule(body.parts[2])
	var middle := (ends[0] + ends[1]) / 2.0
	t.equal(body.raycast(middle + Vector3(0, 0, -4), Vector3(0, 0, 1), 9.0).get("part"), "head", "a ray at the head")
	_zombies.horde.set_lost(body, ZombieKinds.HEAD)
	t.check(body.raycast(middle + Vector3(0, 0, -4), Vector3(0, 0, 1), 9.0).get("part") != "head", "a lost head cannot be hit")
	# the clip of an attack comes over the walk and goes again
	body.loop("Walk1")
	body.play("AttackR")
	body.advance(0.3)
	t.check(body.mix()[0] >= body.rig.clips.AttackR[0] and body.mix()[0] < body.rig.clips.AttackR[0] + body.rig.clips.AttackR[1], "the attack shows")
	for i in 90:
		body.advance(FRAME)
	t.check(body.shot == null and body.mix()[3] == 0.0 and body.mix()[0] >= body.rig.clips.Walk1[0], "then the walk again")
	_zombies.horde.dispose(body)
	return true


## From the yard through the street door into the stairs of house 16, to the player on the 1st floor.
func test_way_into_the_house() -> bool:
	await _start()
	_reset(Vector3(22.5, 0.0, 4.2))
	var z := _add(1, Vector3(24, -0.96, -14))
	var beats := [false]
	var s: float = await _run(60.0, func() -> bool:
		beats[0] = beats[0] or z.mode == Mode.BASH
		return z.position.distance_to(_world.player.position) < 1.5)
	t.check(z.position.distance_to(_world.player.position) < 1.6, "the runner reaches the player in the house: at %s after %.1f s, mode %d, way %d" % [z.position, s, z.mode, z.way.size() / 5])
	t.check(beats[0], "it beats on the closed door")
	for door in _world.site.doors:
		if door.target == 0.0 and not door.hatch and door.closed.origin.distance_to(_world.player.position) < 8.0:
			var middle := door.closed * door.box.get_center()
			var across := (door.closed.basis * (Vector3.BACK if door.box.size.z < door.box.size.x else Vector3.RIGHT)).normalized()
			var pushed := _add(0, Vector3(middle.x, _world.player.position.y, middle.z) - across * 0.45, {"v": 7.0})
			pushed.velocity = across * 6.0
			for i in 10:
				_zombies.brain._move(pushed, 0.033)
			t.check((pushed.position - middle).dot(across) < 0.0, "a push does not bring a body through the closed door %d" % door.index)
			break
	t.check(_host.doors.values().any(func(d: Dictionary) -> bool: return d.broken and _world.site.doors[d.d].gone), "the leaf breaks: %s" % [_host.doors])
	t.check(absf(z.position.y - _world.player.position.y) < 0.8, "it stands on the floor of the player: %.2f" % z.position.y)
	return true


func test_attack() -> bool:
	await _start()
	_reset()
	var at := _world.player.position
	var z := _add(0, at + Vector3(0, 0, -1.2), {"yaw": PI})
	await _run(3.0, func() -> bool: return _net.of("zhit").size() > 0)
	t.check(_net.of("zatk").size() > 0 and _net.of("zhit").size() > 0, "a walker in reach attacks and hits")
	t.check(_net.of("zhit").all(func(e: Dictionary) -> bool: return e.z == z.id and e.id == 1 and e.a in [0, 1, 2, 3]), "the hit names the zombie, the player and the attack")
	_reset()
	z = _add(0, at + Vector3(0, 0, -1.2), {"yaw": PI})
	await _run(3.0, func() -> bool: return not z.attack.is_empty())
	_world.player.position = at + Vector3(0, 0, 4)
	await _run(1.0)
	t.equal(_net.of("zhit").size(), 0, "a step back in the wind-up avoids the hit")
	# the leap of a lurker, the roar and the charge of a brute
	_reset()
	z = _add(5, at + Vector3(0, 0, -5), {"yaw": PI})
	z.special = 0.0
	await _run(2.0, func() -> bool: return _net.of("zhit").size() > 0)
	t.check(_net.of("zatk").any(func(e: Dictionary) -> bool: return e.a == ZombieKinds.Attack.LEAP) and _net.of("zhit").size() > 0, "a lurker leaps at the player")
	_reset()
	z = _add(7, at + Vector3(0, 0, -16), {"yaw": PI, "hp": 2600.0, "max": 2600.0})
	z.special = 0.0
	var charged := [false]
	await _run(8.0, func() -> bool:
		charged[0] = charged[0] or z.mode == Mode.CHARGE
		return _net.of("zhit").size() > 0)
	t.check(_net.of("zatk")[0].a == ZombieKinds.Attack.ROAR and charged[0] and _net.of("zhit").size() > 0, "a brute roars, charges and hits: %s" % [_net.sent])
	_reset()
	z = _add(9, at + Vector3(0, 0, -10), {"yaw": PI, "hp": 3800.0, "max": 3800.0})
	z.special = 0.0
	await _run(5.0, func() -> bool: return _net.of("zacid").size() > 0)
	t.check(_net.of("zspit").size() > 0 and _net.of("zacid").size() > 0, "the acid of a glutton reaches who stands still")
	return true


func test_hits() -> bool:
	await _start()
	_reset()
	var at := _world.player.position
	var z := _add(0, at + Vector3(0, 0, -8), {"own": 2.0})
	await _run(0.2)
	var h: Dictionary = _zombies.hit(at + Vector3(0, 1.1, 0), at + Vector3(0, 1.1, -30))
	t.equal(h.get("id"), z.id, "the ray of a bullet finds the zombie")
	t.equal(_zombies.shot(h, Vector3(0, 0, -1), "ak74m"), [z.id, ZombieKinds.wire(h.part)], "land.z of an own hit")
	t.equal(z.body.wound_count(), 1, "a wound")
	t.check(z.body.wounds[3] > 0.04, "its radius")
	_net.event.emit({"t": "zhurt", "z": float(z.id), "hp": 40.0, "part": 4.0, "by": 1.0, "lost": 8.0, "cut": 8.0})
	t.check(z.hp == 40.0 and z.body.lost == ZombieKinds.LEG_L and z.crawls(), "a leg is off: it crawls")
	t.check(_zombies.horde.gibs.size() == 1, "the leg flies")
	var body := z.body
	_net.event.emit({"t": "zdie", "z": float(z.id), "by": 1.0, "w": 0.0, "part": 1.0, "p": [0, 0, 0], "gib": false})
	t.check(not _zombies.all.has(z.id) and not body.alive and body.lost & ZombieKinds.HEAD, "a deadly shot in the head takes it off")
	t.equal(_zombies.kills, 1, "the kill counts")
	var from := body.ragdoll.middle().y
	for i in 90:
		await (t as SceneTree).physics_frame
		_zombies._process(FRAME)
	t.check(body.ragdoll.frozen or body.ragdoll.middle().y < from - 0.3, "the body falls: %.2f -> %.2f" % [from, -99.0 if body.ragdoll.frozen else body.ragdoll.middle().y])
	t.check(body.frozen.size() == 132, "its parts have places for the shader")
	var fat := _add(2, at + Vector3(0, 0, -8), {"hp": 340.0, "max": 340.0})
	await _run(0.1)
	var gibs: int = _zombies.horde.gibs.size()
	_net.event.emit({"t": "zdie", "z": float(fat.id), "by": 1.0, "w": 0.0, "part": 0.0, "p": [0, 0, 0], "gib": false})
	t.check(_zombies.horde.gibs.size() >= gibs + 16 and not fat.body in _zombies.horde.bodies, "a fat one bursts")
	_reset()
	_add(0, at + Vector3(0, 0, -8), {"own": 2.0})
	await _run(0.3)
	t.check(_zombies.horde.shows(), "a zombie before the camera")
	_zombies.clear()
	_zombies._process(FRAME)
	t.check(not _zombies.horde.shows(), "the picture of the last one goes with it")
	return true


class Folk extends Node:
	var one := ZombieBrain.Prey.new()

	func prey(id: int) -> ZombieBrain.Prey:
		return one if id == one.id and one.alive else null


## Protocol 17: a zombie hunts whom the server says, also a survivor; some sleep, some stand in the fog.
func test_whom_they_hunt() -> bool:
	await _start()
	_reset()
	var at := _world.player.position
	var folk := Folk.new()
	folk.one.id = 60001
	folk.one.alive = true
	folk.one.folk = true
	folk.one.eye = 1.3
	folk.one.feet = at + Vector3(0, 0, -6)
	_world.modules[&"folk"] = folk
	_world.add_child(folk)
	var z := _add(0, at + Vector3(0, 0, -1.2), {"tgt": 60001.0, "name": "Uncle Jānis"})
	await _run(6.0, func() -> bool: return _net.of("zhit").size() > 0)
	t.check(_net.of("zhit").size() > 0 and _net.of("zhit")[0].id == 60001, "it goes past the player and hits the survivor: %s" % [_net.sent])
	t.check(z.tag != null and z.tag.text == "Uncle Jānis" and z.tag.visible, "somebody knew him")
	_net.sent.clear()
	_net.event.emit({"t": "ztgt", "z": [[float(z.id), 0.0]]})
	t.equal(z.target, 0, "the server gives it another victim")
	await _run(8.0, func() -> bool: return _net.of("zhit").size() > 0)
	t.check(_net.of("zhit").size() > 0 and _net.of("zhit")[0].id == 1, "now the player")
	_net.event.emit({"t": "ztgt", "z": [[float(z.id), 60001.0]]})
	folk.one.alive = false
	t.equal(_zombies.brain.victim(z), null, "a dead survivor is no victim")
	# asleep: only the server wakes it
	_reset()
	z = _add(0, at + Vector3(0, 0, -1.0), {"how": 3.0, "deep": true, "yaw": PI})
	await _run(1.0)
	t.equal(z.mode, Mode.HIDDEN, "one asleep in a nest does not hear a step")
	_net.event.emit({"t": "zwake", "z": float(z.id)})
	await _run(0.2)
	t.check(z.mode != Mode.HIDDEN, "the server woke it")
	# the figures in the fog
	_reset()
	z = _add(0, at + Vector3(0, 0, -12), {"how": 4.0, "yaw": PI})
	var woman := _add(ZombieKinds.SCREAMER, at + Vector3(0, 0, -10), {"how": 4.0, "yaw": PI})
	t.check(_zombies.lured(), "she weeps")
	await _run(0.2)
	t.equal([z.mode == Mode.HIDDEN, woman.mode], [false, Mode.HIDDEN], "the others see him at 13 m, she waits until 6.8 m")
	_world.player.position = at + Vector3(0, 0, -4)
	await _run(0.2)
	t.check(woman.mode != Mode.HIDDEN and not _zombies.lured(), "now she turns")
	folk.queue_free()
	_world.modules.erase(&"folk")
	return true


## Away from its grid the server knows only the height of a player: they land on the ground of this page.
func test_they_land_on_the_ground() -> bool:
	await _start()
	_reset()
	var at := _world.player.position
	for up: float in [6.0, -3.0]:
		var z := _add(0, at + Vector3(0, up, -9), {"yaw": PI})
		await _run(0.7)
		t.check(absf(z.position.y - at.y) < 0.6, "%.0f m wrong: now at %.2f, the yard at %.2f" % [up, z.position.y, at.y])
	return true


func test_a_siege_of_others() -> bool:
	await _start()
	_reset()
	_hud.titles.clear()
	_net.event.emit({"t": "welcome", "id": 1.0})
	var siege := {"t": "siege", "st": "prep", "wave": 0.0, "waves": 10.0, "left": 0.0, "total": 0.0, "lives": 5.0, "next": 40.0, "at": [900.0, 0.0, 0.0], "r": 250.0}
	_net.event.emit(siege)
	t.equal([_zombies.here(), _hud.titles.size()], [false, 0], "900 m away: no title")
	_net.event.emit(siege.merged({"st": "idle"}, true))
	_net.event.emit(siege.merged({"at": [30.0, 0.0, 0.0]}, true))
	t.equal([_zombies.here(), _hud.titles.size()], [true, 1], "here it has one")
	_net.event.emit({"t": "raid", "id": 3.0, "p": [0.0, 0.0, 0.0], "left": 12.0, "n": 5.0})
	t.equal(_hud.siege.raid.get("id"), 3.0, "a raid goes to the HUD")
	_net.event.emit(siege.merged({"st": "idle"}, true))
	# two raids and a horde in a field 1 km away, as a real server sent them
	var scenes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/data/proto17.json"))
	var came := 0
	for ev: Dictionary in scenes.raid + scenes.horde:
		if ev.t in ["welcome", "raid", "siege", "zspawn", "zdie", "zwake"]:
			_net.event.emit(ev)
			came += (ev.z as Array).size() if ev.t == "zspawn" else 0
			if ev.t == "raid":
				t.equal([_hud.siege.raid.id, _hud.siege.raid.left], [ev.id, ev.left], "raid %d" % ev.id)
	t.check(came > 15 and _zombies.all.size() > 0, "%d zombies came, %d are left" % [came, _zombies.all.size()])
	t.equal([_zombies.state.st, _zombies.here()], ["wave", false], "the horde is in the field, not here")
	_reset()
	return true


func _dig(own: float, up: float) -> Zombie:
	return _add(0, _world.player.position + Vector3(0, 0, -9), {"how": 1.0, "own": own, "b": 7.0, "up": up})


## The climb follows the clock of the server: on the page that moves the zombie, on the others, and on one that comes late.
func test_a_climb_begins_at_the_time_of_the_server() -> bool:
	await _start()
	for own: float in [1.0, 2.0]:
		_reset()
		_net.clock = 500.0
		var z := _dig(own, 497.5)
		_zombies._process(FRAME)
		var plan := ZombieClimb.new("walker", z.id, 0, ZombieClimb.Start.LATER)
		plan.at(2.5)
		t.check(z.mode == Mode.RISE and z.body.shot.clip == plan.clip and absf(z.body.shot.time - plan.time) < 0.03, "owner %d: %s at %.2f, not %s at %.2f" % [own, plan.clip, plan.time, z.body.shot.clip, z.body.shot.time])
		_net.clock = 501.0
		_zombies._process(FRAME)
		plan.at(3.5)
		t.check(z.body.shot.clip == plan.clip and absf(z.body.shot.time - plan.time) < 0.03, "after a stop of the page: %s at %.2f, not %s at %.2f" % [plan.clip, plan.time, z.body.shot.clip, z.body.shot.time])
	_reset()
	_net.clock = 500.0
	var up := _dig(1.0, 480.0)
	_zombies._process(FRAME)
	_zombies._process(FRAME)
	t.check(up.mode != Mode.RISE and up.body.shot == null, "it stood before this page came: mode %d" % up.mode)
	# the event came while the page was hidden, or before the first snapshot: the clock was not known
	_reset()
	_net.clock = INF
	var hidden := _dig(1.0, 700.0)
	_net.clock = 712.0
	_zombies._process(FRAME)
	_zombies._process(FRAME)
	_zombies._process(FRAME)
	t.check(hidden.mode != Mode.RISE, "it climbed long ago and goes at once")
	_net.clock = INF
	_reset()
	return true


## The pieces of each chain: nothing jumps between them, the palms stay on the rim, and the last pose stands beside the hole.
func test_the_chains_of_all_kinds() -> bool:
	await _start()
	_reset()
	for k in ZombieKinds.KINDS.size():
		var kind := ZombieKinds.KINDS[k]
		var rim: float = ZombieClimb.data.big_rim if kind.has("boss") else ZombieClimb.data.rim
		for look in 6:
			var body: ZombieBody = _zombies.horde.create(k, look)
			for number in 16:
				var plan := ZombieClimb.new(kind.id, number, 0)
				var last := {}
				var clip := ""
				var worst := 0.0
				var off := 0.0
				var s := 0.0
				while plan.at(s):
					body.pose(plan.clip, plan.time)
					body.advance(0.0)
					var ahead := body.transform() * Vector3(0, 0, plan.out)
					for bone: String in ZombieRig.LARGE:
						var at := body.joint(bone) + ahead
						if last.has(bone) and plan.clip != clip:
							worst = maxf(worst, at.distance_to(last[bone]))
						last[bone] = at
					if plan.phase == ZombieClimb.Phase.BREAK and k != ZombieKinds.SIREN:
						for hand: String in ["hand_l", "hand_r"]:       # the wrist: a palm's length inside the rim
							off = maxf(off, absf(Vector2(last[hand].x, last[hand].z).length() - rim + 0.09 * body.size))
					clip = plan.clip
					s += 0.005
				t.check(worst < 0.03, "%s %d: a joint jumps by %.3f m between two pieces" % [body.look.id, number, worst])
				t.check(off < 0.06, "%s %d: a wrist is %.3f m from its place" % [body.look.id, number, off])
				t.check(last.head.y > (0.25 if kind.has("low") else 1.0) and Vector2(last.pelvis.x, last.pelvis.z).length() > 0.8, "%s %d stands beside the hole: head %.2f" % [body.look.id, number, last.head.y])
			_zombies.horde.dispose(body)
	# 8 walkers that start in the same moment: eight chains
	var seen := {}
	for id in range(40, 48):
		seen[ZombieClimb.new("walker", id, 7).steps.map(func(x: ZombieClimb.Step) -> String: return x.clip)] = true
	t.equal(seen.size(), 8, "no two of 8 walkers have the same chain")
	return true


func test_hits_in_the_hole() -> bool:
	await _start()
	_reset()
	_net.clock = 500.0
	var z := _dig(1.0, 498.6)
	_zombies._process(FRAME)
	t.equal(z.climb.phase, ZombieClimb.Phase.BREAK, "the head comes out")
	var length := z.climb.length()
	_net.event.emit({"t": "zhurt", "z": float(z.id), "by": 2.0, "hp": 40.0, "lost": 0.0, "part": 0.0})
	t.equal([z.mode, snappedf(z.climb.length() - length, 0.01)], [Mode.RISE, 0.25], "a hard hit stops it for 0.25 s and does not push it out")
	_net.event.emit({"t": "zhurt", "z": float(z.id), "by": 2.0, "hp": 30.0, "lost": float(ZombieKinds.LEG_L), "part": 4.0})
	t.equal(z.climb.steps[-1].clip, "CrawlOut", "without a leg it crawls out")
	_net.clock = 512.0
	_zombies._process(FRAME)
	_zombies._process(FRAME)
	t.check(z.climb == null and z.mode == Mode.CRAWL or z.mode == Mode.WALK or z.mode == Mode.IDLE, "and goes on: %d" % z.mode)
	# an arm in the phase of the hand: back, then the other one
	_reset()
	_net.clock = 500.0
	z = _dig(1.0, 499.4)
	_zombies._process(FRAME)
	if z.climb.phase == ZombieClimb.Phase.HAND:
		length = z.climb.length()
		_net.event.emit({"t": "zhurt", "z": float(z.id), "by": 2.0, "hp": 65.0, "lost": float(ZombieKinds.ARM_R), "part": 3.0})
		t.check(z.climb.length() > length + 0.5, "it tries again: %.2f s, before %.2f" % [z.climb.length(), length])
	# death in the hole: it hangs there, no parts that fall
	_reset()
	_net.clock = 500.0
	z = _dig(1.0, 498.6)
	_zombies._process(FRAME)
	var body := z.body
	_net.event.emit({"t": "zdie", "z": float(z.id), "by": 2.0, "part": 0.0})
	t.check(body.ragdoll == null and body.shot.clip == "HangDead" and body in _zombies.horde.corpses, "it hangs on the edge")
	await _run(4.0)
	await _run(4.0)
	t.check(not body in _zombies.horde.bodies, "and is gone after some seconds")
	# the server takes one away that climbs: it sinks back
	_reset()
	_net.clock = 500.0
	z = _dig(1.0, 498.6)
	_zombies._process(FRAME)
	body = z.body
	_net.event.emit({"t": "zgone", "z": [float(z.id)]})
	t.check(body in _zombies.horde.bodies and not _zombies.all.has(z.id), "it is no zombie of the server any more, its body sinks back")
	await _run(3.0)
	t.check(not body in _zombies.horde.bodies, "then it is gone")
	_net.clock = INF
	_reset()
	return true


## The numbers of climb.json and the clips of the models are of one build.
func test_the_climb_file_fits_the_clips() -> bool:
	await _start()
	for k in ZombieKinds.KINDS.size():
		for look in 6:
			var body: ZombieBody = _zombies.horde.create(k, look)
			for place: Array in ZombieClimb.data.chains[ZombieKinds.KINDS[k].id]:
				for clip: String in place:
					t.check(clip.is_empty() or body.has(clip) and absf(body.rig.clips[clip][2] - float(ZombieClimb.data.pieces[clip].s)) < 0.01, "%s: the clip %s" % [body.look.id, clip])
			_zombies.horde.dispose(body)
	return true


## build_clips.py leaves out the clips that a skeleton never plays: no kind may miss one.
func test_no_kind_misses_a_clip() -> bool:
	await _start()
	for k in ZombieKinds.KINDS.size():
		var kind := ZombieKinds.KINDS[k]
		var need: Array = ["Idle1", "Idle2", "Stagger", "LieBack", "GetUpBack", "Crawl", "CrawlIdle", "CrawlAttack", "FallCrawl"] + kind.attacks + kind.walk
		if not kind.has("boss"):
			need += ["Bite", "Leap", "LeapLand"]
		if not kind.has("boss") and k != ZombieKinds.FAT:
			need += ["Hide", "Eat"]
		for add: Array in [["scream", "Scream"], ["spit", "Spit"], ["charge", "Charge"], ["charge", "Roar"]]:
			if kind.has(add[0]):
				need.append(add[1])
		if k in [ZombieKinds.SCREAMER, ZombieKinds.SIREN]:
			need.append("Weep")
		if k == ZombieKinds.SIREN:
			need.append("SirenRun")
		need += ["DoorRam", "DoorEnter"] if k in [ZombieKinds.BRUTE, ZombieKinds.GLUTTON] else ["DoorTest", "DoorHitR", "DoorHitL", "DoorReachR", "DoorReachL", "DoorEnter"]
		if not kind.has("boss"):
			need += ["DoorPressR", "DoorPressL", "DoorLow"]
		for look in 6:
			var body: ZombieBody = _zombies.horde.create(k, look)
			for clip: String in need:
				t.check(body.has(clip), "%s: the clip %s" % [body.look.id, clip])
			_zombies.horde.dispose(body)
	return true


## A server of protocol 19 tells the stops, the lost arm and the first hand; the page does not guess.
func test_the_server_tells_the_climb() -> bool:
	await _start()
	_reset()
	_net.event.emit({"t": "welcome", "id": 1.0, "v": 19.0})
	_net.clock = 500.0
	var z := _add(0, _world.player.position + Vector3(0, 0, -9), {"how": 1.0, "up": 498.6, "hold": [0.8, 1.1], "h1": true})
	_zombies._process(FRAME)
	var plan := ZombieClimb.new("walker", z.id, 0)
	t.check(absf(z.climb.length() - plan.length() - 0.5) < 0.01, "two stops of 0.25 s")
	var length := z.climb.length()
	_net.event.emit({"t": "zhurt", "z": float(z.id), "by": 2.0, "hp": 40.0, "lost": 0.0, "part": 0.0})
	t.equal(z.climb.length(), length, "a hard hit without `hold` stops nothing")
	_net.event.emit({"t": "zhurt", "z": float(z.id), "by": 2.0, "hp": 39.0, "lost": 0.0, "part": 0.0, "hold": 1.4})
	t.check(absf(z.climb.length() - length - 0.25) < 0.01, "`hold` stops it")
	_net.event.emit({"t": "zgone", "z": [float(z.id)], "sink": true})
	t.equal(_zombies.all.size(), 0, "it goes back")
	_net.event.emit({"t": "welcome", "id": 1.0, "scars": [[7.0, 24.0, -0.96, -9.0, 1.0, 0.7]], "burrows": []})
	t.equal(_zombies.burrows.all.keys(), [7], "the old holes come with the join")
	_net.event.emit({"t": "burrow", "b": [{"id": 8.0, "p": [24.2, -0.96, -9.0], "r": 0.7, "g": 1.0, "st": "sign", "at": 503.0}]})
	t.equal(_zombies.burrows.all.keys(), [8], "a new one takes the place of an old one")
	_net.clock = INF
	_reset()
	return true


## 200 hits on zombies that climb: none hangs in the air, none is under the ground, all go on.
func test_200_hits_in_the_climb() -> bool:
	await _start()
	var rng := RandomNumberGenerator.new()
	rng.seed = 120
	var hits := 0
	for round_ in 25:
		_reset()
		_net.clock = 500.0
		var z := _dig(1.0, 500.0)
		var kind := [0, 1, 2, 3, 4][round_ % 5] as int
		if kind:
			z = _add(kind, z.position + Vector3(3, 0, 0), {"how": 1.0, "up": 500.0, "lost": 24.0 if kind == 3 else 0.0})
		var hp := 1000.0
		for i in 8:
			_net.clock += rng.randf_range(0.1, 1.2)
			_zombies._process(FRAME)
			hp -= 5.0 if rng.randf() < 0.5 else 60.0
			_net.event.emit({"t": "zhurt", "z": float(z.id), "by": 2.0, "hp": hp, "lost": float(z.lost | ([0, 0, 0, 2, 4, 8][rng.randi() % 6] if kind != 2 else 0)), "part": float(rng.randi() % 6)})
			hits += 1
		var ground := z.hole.origin.y
		_net.clock += 14.0
		await _run(0.1)
		t.check(z.climb == null and z.mode != Mode.RISE and absf(z.position.y - ground) < 0.5, "round %d, kind %d: mode %d, %.2f m over its hole" % [round_, kind, z.mode, z.position.y - ground])
		var head := z.body.joint("head").y - z.position.y
		t.check(head > 0.1 and head < 2.2, "its head is at %.2f m" % head)
	t.equal(hits, 200, "hits")
	# while it is in the ground the soil stops a bullet
	_reset()
	_net.clock = 500.0
	var low := _dig(1.0, 499.7)
	_zombies._process(FRAME)
	var chest := low.body.joint("spine_02")
	await (t as SceneTree).physics_frame
	var eye := low.draw + Vector3(0, 1.6, 6)
	var soil := _world.ray(eye, chest, Site.LAYER_WORLD)
	t.check(chest.y < low.draw.y - 0.2 and soil and _zombies.hit(eye, soil.position).is_empty(), "a shot at the chest hits the ground first")
	_net.clock = INF
	_reset()
	return true


func test_the_card_of_an_assault() -> bool:
	var ev := {"t": "assault_end", "sec": "home", "won": true, "why": "", "waves": 3.0, "time": 242.0, "left": 0.0, "boss": 7.0, "players": [{"id": 1.0, "kills": 4.0, "closed": 1.0}, {"id": 2.0, "kills": 19.0, "closed": 0.0}], "pay": 400.0}
	var names := func(id: int) -> String: return ["", "Anna", "Juris"][id]
	var lines := AssaultResult.lines(ev, names)
	t.equal(lines.size(), 5, "waves and time, two players, the boss, the pay: %s" % [lines])
	t.check("4:02" in lines[0] and "Juris" in lines[1] and "19" in lines[1] and "Anna" in lines[2] and "400" in lines[4], "%s" % [lines])
	t.equal(AssaultResult.lines(ev.merged({"why": "feint"}, true), names), [] as Array[String], "a feint has no card")
	var lost := ev.merged({"won": false, "left": 23.0, "pay": 0.0}, true)
	t.check("23" in AssaultResult.lines(lost, names)[0], "how many are left")
	t.equal([AssaultResult.is_witness(lost, 5, true, false, true), AssaultResult.is_witness(lost, 1, true, false, true), AssaultResult.is_witness(ev, 5, true, false, true)], [true, false, false], "who left in time is a witness")
	return true


func test_the_music_follows_the_player() -> bool:
	t.equal(ZombieVoices.levels("prep", 90.0, 0), Vector2.ZERO, "the warning begins silent")
	t.check(absf(ZombieVoices.levels("prep", 30.0, 0).x - 0.6) < 0.001, "60 s later: 60 %")
	t.equal(ZombieVoices.levels("wave", 8.0, 20), Vector2.ZERO, "silence before the first hand")
	t.equal([ZombieVoices.levels("wave", INF, 0).y, ZombieVoices.levels("wave", INF, 6).y, ZombieVoices.levels("wave", INF, 30).y], [0.0, 0.5, 1.0], "the fight by the dead round the player")
	t.check(absf(ZombieVoices.levels("rest", INF, 5).x - 0.3) < 0.001 and ZombieVoices.levels("idle", INF, 5) == Vector2.ZERO, "rest and end")
	return true


func test_two_fights_at_one_time() -> bool:
	await _start()
	_reset()
	_hud.titles.clear()
	var siege := {"t": "siege", "wave": 1.0, "waves": 3.0, "left": 9.0, "total": 9.0, "lives": 5.0, "next": 0.0, "r": 250.0}
	var horde := siege.merged({"st": "wave", "kind": "horde", "at": [900.0, 0.0, 0.0]})
	var assault := siege.merged({"st": "wave", "kind": "assault", "sec": "manor", "at": [20.0, 0.0, 0.0], "lives": 0.0})
	for order: Array in [[horde, assault], [assault, horde]]:
		_net.event.emit({"t": "welcome", "id": 1.0})
		for ev: Dictionary in order:
			_net.event.emit(ev)
		t.equal([_zombies.state.get("kind"), _zombies.fight().get("sec"), _hud.siege.state.get("sec")], ["horde", "manor", null], "each has its own state")
		_net.event.emit(assault.merged({"st": "idle"}, true))
		t.equal([_zombies.state.st, _zombies.fight().st, _zombies.assaults.size()], ["wave", "idle", 0], "the assault goes on as numbers: no fight here, the horde stays")
	t.equal(_hud.titles, ["Wave 1", "Wave 1"], "one title for each wave here")
	var boss := _add(7, _world.player.position + Vector3(9, 0, -20), {"hp": 1300.0, "max": 2600.0, "own": 2.0})
	_net.event.emit({"t": "welcome", "id": 1.0, "zombies": [{"id": 900.0, "k": 7.0, "v": 0.0, "p": [30.0, 0.0, 0.0], "yaw": 0.0, "hp": 1300.0, "max": 2600.0, "how": 0.0, "own": 2.0}], "assaults": [assault.merged({"boss": [900.0]})]})
	await _run(0.05)
	t.check(not _zombies.all.has(boss.id) and _hud.sector.bosses.size() == 1 and _hud.siege.bosses.is_empty(), "a late join: the boss is in the block of the sector")
	_net.event.emit({"t": "nosiege", "why": "fight"})
	t.equal(_hud.notes.back()[1], "A fight for a sector runs", "why the button does nothing")
	for row: Array in [["still", "Nobody fought the dead any more"], ["time", "It lasted too long"], [null, "Wave 1 of 3"]]:
		_net.event.emit(siege.merged({"st": "wave", "at": [20.0, 0.0, 0.0]}))
		_net.event.emit(siege.merged({"st": "lost", "at": [20.0, 0.0, 0.0]}).merged({"why": row[0]} if row[0] else {}))
		t.equal(_hud.subs.back(), row[1], "why the siege is lost")
	_reset()
	return true


func test_messages() -> bool:
	await _start()
	_reset()
	var at := _world.player.position
	var own := _add(3, at + Vector3(3, 0, -9))
	var other := _add(1, at + Vector3(-3, 0, -9), {"own": 2.0})
	await _run(1.0)
	var frame: PackedByteArray = _net.frames[0]
	t.equal([frame[0], frame[1], frame.size(), frame.decode_u16(2), frame[18]], [9, 1, 19, own.id, Mode.CRAWL], "frame 9: the own zombie with its mode")
	t.check(absf(frame.decode_s32(4) / 100.0 - (at.x + 3)) < 1.0, "its place")
	# frame 8 moves the zombie of the other page
	var data := PackedByteArray()
	data.resize(28)
	data[0] = 8
	data.encode_double(1, 10.0)
	data[9] = 1
	data.encode_u16(10, other.id)
	for i in 3:
		data.encode_s32(12 + 4 * i, roundi((at + Vector3(-3, 0, -8))[i] * 100.0))
	data.encode_s16(24, 15000)
	data[26] = Mode.RUN
	_net.zombies.emit(data)
	await _run(0.05)
	t.check(other.draw.distance_to(at + Vector3(-3, 0, -8)) < 0.02 and absf(other.yaw - 1.5) < 0.001 and other.mode == Mode.RUN, "frame 8 puts it there: %s" % other.draw)
	_net.event.emit({"t": "zown", "z": [[float(other.id), 1.0]]})
	await _run(1.5)
	t.check(other.position.distance_to(at + Vector3(-3, 0, -8)) > 1.0, "with a new owner it goes on from there")
	# the siege for the HUD
	var boss := _add(7, at + Vector3(9, 0, -20), {"hp": 1300.0, "max": 2600.0, "own": 2.0})
	_net.event.emit({"t": "siege", "st": "prep", "wave": 0.0, "waves": 10.0, "left": 0.0, "total": 0.0, "lives": 5.0, "next": 60.0, "boss": [], "from": [[0.0, 0.0, 90.0]]})
	t.equal(_hud.siege.state.st, "prep", "the HUD gets the state")
	_net.event.emit({"t": "siege", "st": "wave", "wave": 3.0, "waves": 10.0, "left": 23.0, "total": 23.0, "lives": 5.0, "next": 0.0, "boss": [float(boss.id)]})
	await _run(0.05)
	t.equal([_hud.siege.bosses.size(), _hud.siege.bosses[0].hp, _hud.siege.bosses[0].max], [1, 1300.0, 2600.0], "… and the health of the boss")
	t.equal(_zombies.siege_can(), "stop", "the siege can be stopped")
	_net.event.emit({"t": "zgone", "z": [float(boss.id)]})
	t.check(not _zombies.all.has(boss.id), "a zombie that is gone")
	# tiles come and go while no zombie is there: the ways keep nothing of them
	var ways: WayFinder = _zombies.ways
	var known := [ways._solids.size(), ways._doors.size(), ways._away.size()]
	for i in 3:
		var tile := Node3D.new()
		for solid in 4:
			var body := StaticBody3D.new()
			body.collision_layer = Site.LAYER_WORLD
			var shape := CollisionShape3D.new()
			shape.shape = BoxShape3D.new()
			body.add_child(shape)
			tile.add_child(body)
		_world.add_child(tile)
		t.equal(ways._solids.size(), known[0] + 4, "the bodies of a tile are known")
		tile.free()
	t.equal([ways._solids.size(), ways._doors.size(), ways._away.size()], known, "… and forgotten with it, without a zombie")
	_net.closed.emit("")
	t.check(_zombies.all.is_empty() and _zombies.state.st == "idle", "the end of the game clears all")
	_world.queue_free()
	for i in 3:
		await (t as SceneTree).process_frame
	return true
