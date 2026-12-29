extends RefCounted
## Small details with a large effect (#256): the horde by direction, the weight of the heavy gun, the steps of the giant, a true warning.

class Loop extends RefCounted:
	var volume := 0.0
	var part := 1.0
	var at := Vector3.ZERO
	var stopped := false

	func set_mix(to: float, _cut := 0.0, _s := 0.5) -> void:
		volume = to

	func quiet(to: float, _s: float) -> void:
		part = to

	func move(to: Vector3, _s := 1.0) -> void:
		at = to

	func stop(_fade := 0.5) -> void:
		stopped = true

class Effects extends ZombieEffects:
	var made: Array[Loop] = []
	var heard: Array[Array] = []     ## [title, volume]
	var ear := Vector3.ZERO

	func ears() -> Vector3:
		return ear

	func voice(_title: String, at: Variant, _options: Dictionary) -> Object:
		made.append(Loop.new())
		made[-1].at = at
		return made[-1]

	func sound(title: String, _at: Variant = null, volume := 1.0, _delay := 0.0, _rate := 1.0) -> void:
		heard.append([title, volume])

	func quake(_at: Vector3, _power: float) -> void:
		pass

var t: Object


static func _zombie(id: int, at: Vector3, mode := ZombieKinds.Mode.WALK) -> Zombie:
	var z := Zombie.new({"id": id, "k": 0, "v": 0, "p": [at.x, at.y, at.z], "yaw": 0.0, "hp": 100, "max": 100, "lost": 0, "how": 0, "own": 1})
	z.draw = at
	z.mode = mode
	return z


## `n` zombies in the direction `degrees` (0 = north, 90 = east), `far` m away.
static func _crowd(all: Dictionary[int, Zombie], n: int, degrees: float, far := 40.0) -> void:
	for i in n:
		var a := deg_to_rad(degrees)
		var id := all.size() + 1
		all[id] = _zombie(id, Vector3(sin(a), 0, -cos(a)) * (far + 0.01 * i))


func test_the_horde_is_heard_where_it_is() -> bool:
	var fx := Effects.new(null)
	var h := HordeSound.new(fx)
	var all: Dictionary[int, Zombie] = {}
	_crowd(all, 10, 180.0, 5.0)
	h.step(0.1, all)
	t.equal([h.nearest.size(), fx.made.size()], [10, 0], "ten zombies have voices of their own, and there is no loop")
	_crowd(all, 45, 90.0)
	h.step(0.1, all)
	t.equal([h.nearest.size(), fx.made.size()], [10, 1], "the others are one loop")
	t.check(fx.made[0].at.normalized().dot(Vector3.RIGHT) > 0.99 and fx.made[0].volume == 1.0, "in the east, as loud as it gets: %s %s" % [fx.made[0].at, fx.made[0].volume])
	_crowd(all, 45, 270.0)
	_crowd(all, 45, 0.0)
	_crowd(all, 45, 180.0)
	h.step(0.1, all)
	t.equal(fx.made.size(), 4, "four loops, never more")
	t.check(is_equal_approx(fx.made.reduce(func(sum: float, l: Loop) -> float: return sum + l.volume * l.volume, 0.0), 1.0), "and all together are as loud as one")
	all.clear()
	for i in 25:
		h.step(0.1, all)
	t.check(fx.made.all(func(l: Loop) -> bool: return l.stopped), "nobody is there: the loops stop")
	return true


func test_a_border_between_two_sides_has_no_jump() -> bool:
	var most := 0.0
	var was := HordeSound.shares(0.0)
	for i in 721:
		var now := HordeSound.shares(deg_to_rad(i * 0.5))
		t.check(is_equal_approx(now[0] + now[1] + now[2] + now[3], 1.0), "the parts of a zombie at %.1f° make one zombie" % (i * 0.5))
		for k in 4:
			most = maxf(most, absf(now[k] - was[k]))
		was = now
	t.check(most < 0.03, "no step is larger than 3 %% for half a degree: %.3f" % most)
	t.equal([HordeSound.shares(deg_to_rad(34.0))[0], HordeSound.shares(deg_to_rad(45.0))[0], HordeSound.shares(deg_to_rad(56.0))[0]].map(func(x: float) -> float: return snappedf(x, 0.01)), [1.0, 0.5, 0.0], "20° wide")
	t.equal([HordeSound.loudness(5.0), HordeSound.loudness(22.5), HordeSound.loudness(60.0)], [0.0, 0.5, 1.0], "silent up to 5, full from 40 on")
	return true


func test_only_the_nearest_call() -> bool:
	var fx := Effects.new(null)
	var voices := ZombieVoices.new(fx)
	var all: Dictionary[int, Zombie] = {}
	_crowd(all, 30, 0.0, 12.0)
	voices.ambience(0.1, all, "", INF, Vector3.ZERO)
	for id in all:
		voices._budget = 100.0
		all[id].voice_in = 0.0
		voices.step(all[id], 0.1, 0.0)
	t.equal(fx.heard.size(), HordeSound.NEAREST, "30 stand there, the nearest ten call")
	voices.clear()
	return true


func test_the_others_are_quiet_before_a_roar() -> bool:
	var fx := Effects.new(null)
	var voices := ZombieVoices.new(fx)
	var all: Dictionary[int, Zombie] = {}
	_crowd(all, 60, 0.0, 12.0)
	voices.ambience(0.1, all, "", INF, Vector3.ZERO)
	voices.roar(Vector3(0, 0, -20))
	t.equal([fx.made[0].part, fx.heard[-1]], [0.4, ["boss_brute_roar", 1.0]], "8 dB less, and he is as loud as before")
	voices._say("z_idle", Vector3(0, 0, -5))
	t.equal(fx.heard[-1], ["z_idle", 0.4], "a call too")
	for i in 5:
		voices.ambience(0.1, all, "", INF, Vector3.ZERO)
	voices._say("z_idle", Vector3(0, 0, -5))
	t.equal([fx.made[0].part, fx.heard[-1]], [1.0, ["z_idle", 1.0]], "0.4 s later they are back")
	voices.roar(Vector3(0, 0, -200))
	t.equal(fx.made[0].part, 1.0, "a roar far away silences nobody")
	voices.clear()
	return true


func test_the_steps_of_the_giant() -> bool:
	t.check(is_equal_approx(rad_to_deg(GiantSteps.jolt(0.0)), 0.3) and is_equal_approx(rad_to_deg(GiantSteps.jolt(20.0)), 0.15) and GiantSteps.jolt(40.0) == 0.0, "0.3° at his feet, nothing from 40 m on")
	var world := World.new()
	var player := Player.new()
	world.player = player
	var steps := GiantSteps.new(world)
	for i in 20:
		steps.step(Vector3.ZERO, 1.0)
	t.check(player.punch.length() <= GiantSteps.MOST + 1e-6 and player.punch.length() > 0.0, "many steps do not add up: %.2f°" % rad_to_deg(player.punch.length()))
	Options.opts.shake = 0
	player.punch = Vector2.ZERO
	steps.step(Vector3.ZERO, 1.0)
	t.equal(player.punch, Vector2.ZERO, "the option switches it off")
	Options.opts.shake = 100
	var most := 0.0
	for i in 40:
		most = maxf(most, GiantSteps.height(0.05, i * 0.005))
	t.check(absf(most - 0.05) < 0.001 and GiantSteps.height(0.05, 0.21) < 0.0, "a thing hops 5 cm and is down after 0.2 s: %.3f" % most)
	steps.free()
	player.free()
	world.free()
	return true
