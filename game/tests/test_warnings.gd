extends RefCounted
## A survivor warns of a zombie in the back of the player (#256), and only when it is true.

const Folk := preload("res://tests/test_folk.gd")
const Ground := preload("res://tests/driving_ground.gd")

var t: Object
var _f: Object


func _zombie_at(id: int, at: Vector3, more := {}) -> Zombie:
	var z := Zombie.new({"id": id, "k": 0, "v": 0, "p": [at.x, at.y, at.z], "yaw": 0, "hp": 100, "max": 100, "lost": 0, "how": 0, "own": 1}.merged(more, true))
	z.mode = ZombieKinds.Mode.WALK
	_f._zombies.all[id] = z
	return z


func _begin() -> FolkWarnings:
	if _f == null:
		_f = Folk.new()
		_f.t = t
		_f.room = Ground.room(t)      # other suites leave houses and cameras in the root
		await _f._start()
	_f._zombies.all.clear()
	_f._world.player.position = Vector3.ZERO
	_f._world.player.camera.global_transform = Transform3D(Basis.IDENTITY, Vector3(0, 1.6, 0))      # he looks to −z
	_f._tell({"t": "welcome", "id": 1, "players": [], "npcs": [], "quests": [], "crates": [], "folk": [_f._one({"p": [3, 0, -4], "st": "stand"})]})
	_f._run(0.1)
	_f._hud.lines.clear()
	return FolkWarnings.new(_f._folk, _f._world)


func _after(w: FolkWarnings, seconds: float) -> int:
	for i in int(seconds / 0.05):
		w.step(0.05)
	return _f._hud.lines.size()


func test_only_a_true_danger_gets_a_warning() -> bool:
	for row: Array in [["before him", Vector3(0, 0, -4), {}], ["at his side", Vector3(4, 0, 0.3), {}], ["too far", Vector3(0, 0, 6.5), {}], ["another floor", Vector3(0, 3, 3), {}], ["it sleeps", Vector3(0, 0, 3), {}]]:
		var w := await _begin()
		var z := _zombie_at(5, row[1], row[2])
		if row[0] == "it sleeps":
			z.act = ZombieKinds.Act.SLEEP
		t.equal(_after(w, 1.0), 0, row[0])
	var w := await _begin()
	var z := _zombie_at(5, Vector3(0.5, 0, 4))
	z.mode = ZombieKinds.Mode.DEAD
	t.equal(_after(w, 1.0), 0, "it is dead")
	z.mode = ZombieKinds.Mode.RUN
	t.equal(_after(w, 0.5), 1, "it runs at his back")
	t.equal(_f._hud.lines[0][0], "Ruta:", "by name")
	_f._net.seated = true
	_zombie_at(6, Vector3(0, 0, 3))
	t.equal(_after(w, 5.0), 1, "no word to who sits in a car")
	_f._net.seated = false
	return true


func test_a_wall_between_them() -> bool:
	var w := await _begin()
	_zombie_at(5, Vector3(0, 0, 4))
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(20, 6, 0.3)
	wall.add_child(shape)
	wall.position = Vector3(0, 0, 2)
	_f._world.add_child(wall)
	await (t as SceneTree).physics_frame
	await (t as SceneTree).physics_frame
	t.equal(_after(w, 1.0), 0, "behind a wall it is no danger")
	wall.free()
	await (t as SceneTree).physics_frame
	await (t as SceneTree).physics_frame
	t.equal(_after(w, 1.0), 1, "without the wall it is")
	return true


func test_the_pause_and_the_words() -> bool:
	var w := await _begin()
	for id in range(5, 9):
		_zombie_at(id, Vector3(0.2 * id, 0, 3))
	t.equal([_after(w, 2.8), _after(w, 0.6)], [1, 2], "3 s between two warnings")
	_after(w, 6.5)
	t.equal(_after(w, 1.0), 4, "one for each zombie, and none again")
	t.check(range(1, 4).all(func(i: int) -> bool: return _f._hud.lines[i][1] != _f._hud.lines[i - 1][1]), "never the same words twice: %s" % [_f._hud.lines])
	for lang: String in ["en", "lv", "ru"]:
		for i in FolkWarnings.TEXTS:
			t.check(I18n._texts[lang].has("warn.behind.%d" % i), "%s %d" % [lang, i])
	return true


func test_a_wounded_survivor_says_nothing() -> bool:
	var w := await _begin()
	_f._folk.all[60001].state = "down"
	_zombie_at(5, Vector3(0, 0, 3))
	t.equal(_after(w, 1.0), 0, "he has other cares")
	_f.room.queue_free()
	return true
