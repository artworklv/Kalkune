extends RefCounted
## Local siege revision 1. Test the actual movement and attack signals
## without requiring the optional meshes on an ordinary checkout.

var t: Object

class Vapor extends RefCounted:
	var stopped := false

	func stop(_fade: float) -> void:
		stopped = true


class Effects extends ZombieEffects:
	var emitted: Array[Dictionary] = []
	var played: Array[String] = []
	var hiss: Vapor

	func voice(title: String, _at: Variant, _options: Dictionary) -> Object:
		played.append(title)
		hiss = Vapor.new()
		return hiss

	func particles(spec: Dictionary) -> void:
		emitted.append(spec)


class Arena extends ZombieBrain:
	var ceiling := INF

	func reach(from: Vector3, way: Vector3, most: float) -> float:
		if way.y > 0.0:
			return minf(most, (ceiling - from.y) / way.y)
		return most


func _spawn(role: String, allowed := true, family := -1) -> Zombie:
	var k: int = ZombieSpecialists.ROLES[role].family if family < 0 else family
	return Zombie.new({"id": 13, "k": k, "v": 0, "p": [0.0, 0.0, 0.0], "yaw": 0.0,
		"hp": 80, "max": 100, "own": 1, "how": 0, "specialist": role}, allowed)


func test_opt_in() -> bool:
	t.equal(ZombieSpecialists.ROLES.size(), 11, "the eleven local specialists")
	for role: String in ZombieSpecialists.ROLES:
		t.check(ZombieSpecialists.SKULLS.has(role), role + " has a fitted head target")
		var normal := _spawn(role, false)
		var local := _spawn(role)
		t.equal(normal.specialist, "", role + " is off by default")
		t.equal(normal.kind, ZombieKinds.KINDS[normal.k], role + " leaves the family alone")
		t.equal(local.specialist, role, role + " is selected on the local server")
		t.equal(local.kind.family, local.k, role + " belongs to its wire family")
		t.equal(_spawn(role, true, (local.k + 1) % 10).specialist, "", role + " cannot change families")
	t.equal(_spawn("unknown", true, 1).specialist, "", "an unknown revision is an ordinary runner")
	return true


## A face in front of the joint, halfway between two rows. Aiming at
## the shark's muzzle from the side misses the original human skull.
func test_aim() -> bool:
	var rig := ZombieRig.new()
	rig.clips = {"Idle1": [0, 2, 1.0, 1.0]}
	for bone: String in ZombieRig.LARGE:
		rig.rest.append(Vector3.ZERO)
	rig.rest[ZombieRig.LARGE.spine_02] = Vector3(0, 1.20, 0)
	rig.rest[ZombieRig.LARGE.neck_01] = Vector3(0, 1.48, 0)
	rig.rest[ZombieRig.LARGE.head] = Vector3(0, 1.64, 0)
	for frame in 2:
		for bone: String in ZombieRig.LARGE:
			var by := 0.36 if frame and bone == "head" else 0.0
			rig.poses.append_array(PackedFloat32Array([1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, by]))
	var look := {"id": "sharkhead", "source": "thin", "h": 1.8}
	var body := ZombieBody.new(_spawn("sharkhead").k, look, rig)
	body.yaw = 0.0
	var from := Vector3(3.0, 1.64, -0.43)
	body.pose("Idle1", 0.0)
	t.check(body.raycast(from, Vector3.LEFT, 5.0).is_empty(), "the snout has yet to reach this point")
	body.pose("Idle1", 0.5)
	var seen := {"to": body.transform(), "mix": body.mix(), "lost": 0}
	t.equal(body.raycast(from, Vector3.LEFT, 5.0).get("part"), "head", "at the muzzle")
	t.check(body.raycast(from, Vector3.LEFT, 2.0).is_empty(), "out of range")
	body.lost = ZombieKinds.HEAD
	t.check(body.raycast(from, Vector3.LEFT, 5.0).is_empty(), "after the cut")
	t.equal(body.raycast(from, Vector3.LEFT, 5.0, seen).get("part"), "head", "at the earlier pose")
	return true


func test_boss_caption() -> bool:
	var group = load("res://zombies/zombies.gd").new()
	var wave := {"st": "wave", "boss": [13.0]}
	var previous := I18n.language
	for choice: Array in I18n.LANGS:
		I18n.language = choice[0]
		for role: String in ZombieSpecialists.ROLES:
			t.check(I18n._texts[choice[0]].has(_spawn(role).title_key()), choice[0] + " " + role)
		group.all[13] = _spawn("pinhead")
		var title := I18n.text("z.special.pinhead")
		t.equal(group.bosses(wave)[0].name, title, "the giant has its own bar")
		group.all.erase(13)
		t.equal(group.bosses(wave)[0].name, title, "its name stays on the empty bar")
		group.all[13] = _spawn("pinhead", false)
		t.equal(group.bosses(wave)[0].name, I18n.text("z.brute"), "ordinary siege")
	I18n.language = previous
	group.ways.free()
	group.free()
	return true


func test_chase() -> bool:
	var runner := _spawn("sprinter")
	t.equal(ZombieSpecialists.speed(runner, 12.0), 4.6, "no burst without sight")
	runner.sees = true
	t.equal(ZombieSpecialists.speed(runner, 12.0), 9.2, "burst in the open")
	t.equal(ZombieSpecialists.stride(runner, 9.2), "Run2", "burst visible on the other page")
	runner.special -= 1.5
	t.equal(ZombieSpecialists.speed(runner, 7.0), 4.6, "breather after a burst")
	runner.special = 0.0
	t.equal(ZombieSpecialists.speed(runner, 1.0), 4.6, "no burst at arm's length")
	var shark := _spawn("sharkhead")
	t.equal(ZombieSpecialists.speed(shark, 10.0), 3.9, "no frenzy at full strength")
	shark.hp = shark.most / 2.0
	t.equal(ZombieSpecialists.speed(shark, 10.0), 6.8, "frenzy after a wound")
	t.equal(shark.kind.attacks, ["Bite"], "shark attacks mouth first")
	t.equal(_spawn("pinhead").kind.charge, 9.4, "charge of the large boss")
	return true


func test_takeoff() -> bool:
	var world := World.new()
	(t as SceneTree).root.add_child(world)
	var brain := Arena.new(world, null, Effects.new(world))
	var target := Vector3(0, 0, -4)
	var torn := _spawn("frog")
	torn.sees = true
	torn.special = 0.0
	torn.lost = ZombieKinds.LEG_L
	t.check(not brain._special(torn, target, 4.0, true), "a frog with a severed calf has to crawl")
	brain.ceiling = 3.0
	var high := _spawn("jumper")
	high.sees = true
	high.special = 0.0
	t.check(not brain._special(high, target, 4.0, true), "no head through a low ceiling")
	t.equal(high.special, 0.0, "a blocked jump saves its cooldown")
	for role: String in ["frog", "jumper"]:
		var z := _spawn(role)
		z.sees = true
		z.special = 0.0
		t.check(brain._special(z, target, 4.0, true), role + " takes off")
		t.equal(z.mode, ZombieKinds.Mode.AIR, "the leap is a real move")
		var half: float = z.hop.dur / 2.0
		brain._fly(z, half, false, 4.0)
		t.check(is_equal_approx(z.position.y, 0.89 if role == "frog" else 1.85), role + " at the apex")
		brain._fly(z, half, false, 2.0)
		t.check(z.position.is_equal_approx(Vector3(0, 0, -3.3)), role + " lands in reach")
		t.check(not brain._special(z, target, 4.0, true), role + " cannot jump twice at once")
		brain.ceiling = INF
	world.free()
	return true


func test_flight_clock() -> bool:
	var rig := ZombieRig.new()
	rig.clips = {"Leap": [0, 25, 0.8, 30]}
	for role: String in ["frog", "jumper"]:
		var z := _spawn(role)
		z.body = ZombieBody.new(z.k, {"h": 1.75}, rig)
		ZombieSpecialists.fly(z, 0.025)
		t.equal(z.body.base.time, 0.0, role + " starts at takeoff")
		var half := sqrt(2.0 * float(z.kind.apex) / ZombieBrain.GRAVITY)
		ZombieSpecialists.fly(z, half)
		z.body.advance(half)
		t.check(is_equal_approx(z.body.base.time, 0.4), role + " apex of a remote leap")
		ZombieSpecialists.fly(z, half * 1.2)
		t.check(z.body.base.time > 0.79 and z.body.base.time < 0.8, role + " waits for the landing packet")
		z.hop = {"t": 0.25}
		ZombieSpecialists.fly(z, half)
		t.check(is_equal_approx(z.body.base.time, 0.2), role + " owner follows the actual flight")
	return true


func test_special_attacks() -> bool:
	var world := World.new()
	(t as SceneTree).root.add_child(world)
	var effects := Effects.new(world)
	var brain := Arena.new(world, null, effects)
	var sent: Array[Dictionary] = []
	var acid: Array[Vector3] = []
	brain.says.connect(func(event: Dictionary) -> void: sent.append(event))
	brain.spits.connect(func(_from: Vector3, velocity: Vector3) -> void: acid.append(velocity))
	for role: String in ["gas", "vomit", "witch", "incubus"]:
		var z := _spawn(role)
		z.sees = true
		z.special = 0.0
		var distance := 3.5 if role == "gas" else 10.0
		brain.prey.feet = Vector3.FORWARD * distance
		t.check(brain._special(z, brain.prey.feet, distance, true), role + " winds up")
		t.equal(sent.back().t, "zatk", role + " starts with an attack")
		t.check(not brain._special(z, brain.prey.feet, distance, true), role + " has a cooldown")
		if role in ["witch", "incubus"]:
			t.equal(z.attack.a, ZombieKinds.Attack.SCREAM, role + " calls")
		else:
			t.equal(z.attack.a, ZombieKinds.Attack.SPIT, role + " spits")
			brain._spit(z)
			t.equal(sent.back().t, "zspit", role + " releases")
			t.equal(acid.size(), 0 if role == "gas" else 1, "only vomit makes an acid projectile")
	var visuals := ZombieSpecialists.new()
	visuals.fumes(Vector3.ZERO, 3.6, 5.0)
	visuals.step(0.1, effects)
	t.equal(effects.emitted.size(), 11, "seven billows and four clusters of droplets")
	t.equal(effects.played, ["smoke_loop"], "a nearby cloud has a warning hiss")
	for puff: Dictionary in effects.emitted:
		t.check(puff.p.length() <= 3.6, "each puff starts inside the danger zone")
	visuals.step(5.0, effects)
	t.check(visuals.clouds.is_empty(), "the cloud ends on time")
	t.check(effects.hiss.stopped, "the hiss stops when the cloud expires")
	visuals.fumes(Vector3.ZERO, 3.6, 5.0)
	visuals.step(0.1, effects)
	visuals.step(0.2, effects)
	t.equal(effects.played.size(), 2, "one loop per cloud")
	visuals.clear()
	t.check(effects.hiss.stopped, "leaving the siege stops a live loop")
	effects.emitted.clear()
	visuals.fumes(Vector3.RIGHT * 120.0, 3.6, 5.0)
	visuals.step(0.1, effects)
	t.check(effects.emitted.is_empty(), "a distant cloud costs no particles")
	t.equal(effects.played.size(), 2, "the distant cloud is silent")
	for role: String in ["gas", "vomit"]:
		var carrier := _spawn(role)
		carrier.yaw = 0.8
		ZombieSpecialists.wind_up(carrier, ZombieKinds.Attack.SPIT, Vector3.ZERO, effects)
		var direction: Vector3 = effects.emitted.back().dir
		t.check(direction.is_normalized() and direction.y < 0.0, role + " has a unit cone axis")
	var wounded := _spawn("succubus")
	ZombieSpecialists.mend(wounded, 95, effects)
	t.equal(wounded.hp, 95.0, "healing follows server HP")
	ZombieSpecialists.mend(wounded, 110, effects)
	t.equal(wounded.hp, 100.0, "no overheal")
	world.free()
	return true
