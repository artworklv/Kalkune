extends RefCounted
## The module `fx` in the site: marks on what a shot hits, the marks go with their wall, the pieces round a crater.

var t: Object
var _cases: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/data/weapons.json"))


## A module `destruction` whose holes are everywhere.
class Fallen extends Node:
	func in_hole(_at: Vector3) -> bool:
		return true


func test_rubble_lies_as_in_the_old_game() -> bool:
	for c: Dictionary in _cases.hashes:
		var hash := FxRubble.pcg(int(c.v[0]), int(c.v[1]), int(c.v[2]))
		t.equal(hash, int(c.hash), "hash of %s" % [c.v])
		var rolls := FxRubble.Rolls.new(hash)
		for want: float in c.rolls:
			var got := rolls.next()
			t.check(absf(got - want) < 1e-9, "roll %s, not %s" % [got, want])
	return true


## A mark larger than its wall does not hang in the air.
func test_a_large_mark_ends_at_the_edge() -> bool:
	# a wall of 1 x 1 m in the plane z = 0; the mark of 2 m has its middle on it
	var wall := PackedVector3Array([Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(1, 1, 0), Vector3(0, 0, 0), Vector3(1, 1, 0), Vector3(0, 1, 0)])
	var frame := Transform3D(Basis.from_scale(Vector3(2, 2, 2)), Vector3(0.5, 0.5, 0))
	var out := FxMarks.cut(wall, frame, Rect2(0, 0, 1, 1))
	t.check(out != null and out.get_surface_count() == 1, "a mark on the wall")
	if out:
		var box := out.get_aabb()
		t.check(box.size.x < 1.05 and box.size.y < 1.05 and box.size.x > 0.95, "as large as the wall: %s" % box)
	return true


func test_marks_and_particles() -> bool:
	var tree: SceneTree = t
	var world := World.new()
	world.player = Player.new()
	var camera := Camera3D.new()
	camera.name = "Camera"
	world.player.add_child(camera)
	var wall := StaticBody3D.new()
	wall.collision_layer = Site.LAYER_WORLD
	wall.set_meta("surface", "brick")
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(4, 4, 0.2)
	wall.add_child(shape)
	world.add_child(wall)
	tree.root.add_child(world)
	tree.root.add_child(world.player)
	var fx: Node3D = load("res://fx/fx.gd").new()
	world.modules[&"fx"] = fx
	world.add_child(fx)
	await fx.setup(world)
	await tree.physics_frame
	var marks: FxMarks = fx.marks
	for i in 200:
		fx.impact(Vector3(-1.9 + 0.019 * i, 0.5, 0.1), Vector3.BACK, "brick", 1, Vector3.FORWARD)
	t.equal(marks.count, 200, "200 holes")
	fx.impact(Vector3(0, 0, 0.1), Vector3.BACK, "water", 1, Vector3.FORWARD)
	for i in FxMarks.HOLES + 10:
		fx.impact(Vector3(0, 0, 0.1), Vector3.BACK, "brick", 1, Vector3.FORWARD)
	t.equal(marks.count, FxMarks.HOLES, "the oldest holes go first")
	marks.clear()
	# a hole on a leaf turns with it
	var leaf := Node3D.new()
	world.add_child(leaf)
	fx.impact(Vector3(0.5, 0, 0), Vector3.BACK, "wood", 1, Vector3.FORWARD, leaf)
	t.check(leaf.get_child_count() == 1, "the hole is on the leaf")
	fx.impact(Vector3(1, 1, 0.1), Vector3.BACK, "brick", 1, Vector3.FORWARD)
	fx.blast(Vector3(-1, 0, 0.12), &"heat", "brick", Vector3.BACK, Vector3.FORWARD)
	await tree.process_frame
	# the wall falls: its marks go
	var hole := Fallen.new()
	world.modules[&"destruction"] = hole
	world.add_child(hole)
	await tree.physics_frame
	await tree.physics_frame
	marks.recheck()
	for i in 40:
		await tree.process_frame
	var left := 0
	for i in marks.count:
		left += int(marks._live[i])
	t.equal(left, 0, "no hole hangs in the air")
	fx.clear()
	world.queue_free()
	world.player.queue_free()
	return true
