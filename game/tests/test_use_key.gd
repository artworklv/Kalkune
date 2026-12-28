extends RefCounted
## Which thing gets the use key when several are in reach, in each order of the modules.

const Ground := preload("res://tests/front_ground.gd")

var t: Object


func _thing(title: String, dist: float, rank := UseKey.THING) -> Dictionary:
	return {"title": title, "dist": dist, "rank": rank}


func _best(list: Array, far := 2.6, door := false) -> String:
	var got := {}
	for turned: bool in [false, true]:
		var typed: Array[Dictionary] = []
		typed.assign(list)
		if turned:
			typed.reverse()
		got[UseKey.choose(typed, far, door).get("title", "door" if door else "")] = true
	return "/".join(got.keys())


func test_the_order() -> bool:
	var wounded := _thing("wounded", 0.0, UseKey.WOUNDED)
	var charge := _thing("charge", 1.9, UseKey.CHARGE)
	var hole := _thing("hole", 0.0, UseKey.HOLE)
	var car := _thing("car", 1.2)
	var flare := _thing("flare", 0.0, UseKey.REST)
	t.equal(_best([flare, car, hole, charge, wounded]), "wounded", "somebody dies")
	t.equal(_best([flare, car, hole, charge]), "charge", "the charge on the hole, also when it is farther than the hole")
	t.equal(_best([flare, car, hole]), "hole", "the hole before a vehicle")
	t.equal(_best([hole], 1.0, true), "hole", "… and before a door")
	t.equal(_best([flare, car]), "car", "the flare after all")
	t.equal(_best([flare], 1.0, true), "door", "… also after a door")
	t.equal(_best([flare]), "flare", "alone it is there")
	t.equal(_best([_thing("near", 0.5), _thing("far", 1.5)]), "near", "of two things the nearest one")
	t.equal(_best([_thing("behind", 2.0)], 1.0, true), "door", "nothing behind a door")
	t.equal(_best([charge], 1.0), "", "no charge behind a wall")
	t.equal([wounded, charge, hole, car, flare, {}].map(UseKey.before_vehicle), [true, true, true, true, false, false], "what the seats of a vehicle wait for")
	return true


func test_a_hole_and_the_flare_have_their_rank() -> bool:
	var tree: SceneTree = t
	var world := World.new()
	tree.root.add_child(world)
	world.player = Player.new()
	world.player.add_child(Camera3D.new())
	world.player.get_child(0).name = "Camera"
	world.add_child(world.player)
	world.player.set_physics_process(false)
	var s := Ground.open()
	world.add_child(s)
	s.set_process(false)
	s.setup(world)
	var hole: Array = s.row("sidings").breach[0]
	world.player.position = Vector3(hole[0], hole[1], hole[2])
	Ground.row(s, "sidings", "contested", {"stage": {"n": 2, "holes": [1, 1], "zombies": 9, "lives": 0}})
	t.equal(s.usable(Vector3.ZERO, Vector3.ZERO).get("rank"), UseKey.HOLE, "a hole")
	world.player.position = Ground.at(s, "sidings")
	for stage: Dictionary in [{"n": 3}, {"n": 3, "left": 20.0}]:
		Ground.row(s, "sidings", "contested", {"stage": stage})
		t.equal(s.usable(Vector3.ZERO, Vector3.ZERO).get("rank"), UseKey.REST, "the flare, ready")
	world.free()
	return true
