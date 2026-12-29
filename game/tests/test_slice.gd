extends RefCounted
## The cut core (#259): a blade goes through the dead, and each part that hangs together falls by itself.

const Zombies := preload("res://tests/test_zombies.gd")

var t: Object
var _base := Zombies.new()
var _horde: ZombieHorde


func _start() -> void:
	_base.t = t
	await _base._start()
	_base._reset()
	_horde = _base._zombies.horde


func _body(kind := 0, look := 0, clip := "Idle1", at := Vector3(24, -0.96, -12)) -> ZombieBody:
	var body := _horde.create(kind, look)
	body.loop(clip)
	_horde.move(body, 0.1, at, 0.4)
	return body


## What the graphics card shows at a place of the skin: the pieces that keep it.
func _owners(pieces: Array[ZombieBody], place: Vector3, part: String) -> int:
	return pieces.filter(func(b: ZombieBody) -> bool:
		return b.cut.ends.has(part) and b.cut.planes.all(func(p: Plane) -> bool: return p.distance_to(place) >= 0.0)).size()


func test_eight_directions_through_each_rig() -> bool:
	await _start()
	for k in ZombieKinds.KINDS.size():
		for turn in 8:
			var body := _body(k, turn, "Crawl" if ZombieKinds.KINDS[k].has("low") else "Idle1")
			var ends := body.capsule(body.parts[1])
			var at := (ends[0] + ends[1]) / 2.0
			var way := Vector3(cos(turn * PI / 8.0), sin(turn * PI / 8.0), 0.0)
			var plane := Plane(way.cross(Vector3.BACK).normalized(), at)
			var was := body.transform()
			var whole := body.open_cut()
			var pieces := _horde.slice(body, plane, at, way)
			var title := "%s, stroke %d" % [ZombieKinds.KINDS[k].id, turn]
			t.check(pieces.size() >= 2, "%s: %d pieces" % [title, pieces.size()])
			var most := 0.0
			for b in pieces:
				var near: Plane = was * b.cut.planes[0]
				most = maxf(most, minf(absf(near.d - plane.d) + near.normal.distance_to(plane.normal), absf(near.d + plane.d) + near.normal.distance_to(-plane.normal)))
			t.check(most < 0.001, "%s: the skin parts at the plane of the blade: %.4f" % [title, most])
			# each place in the body belongs to one piece: no hole and no limb twice
			var wrong := []
			for part in whole.ends:
				for i in 5:
					var p := whole.ends[part][0].lerp(whole.ends[part][1], i / 4.0)
					if absf((was * p - at).dot(plane.normal)) > 0.02 and _owners(pieces, p, part) != 1:
						wrong.append([part, i, _owners(pieces, p, part)])
			t.equal(wrong, [], title)
			for b in pieces:
				_horde.dispose(b)
	t.equal(_horde._cut_rows.size(), ZombieBody.CUT_ROWS, "all rows are free again")
	return true


func test_a_waist_cut_gives_a_chest_and_legs() -> bool:
	await _start()
	var body := _body()
	var at := body.joint("spine_02")
	var pieces := _horde.slice(body, Plane(Vector3.UP, at), at, Vector3.RIGHT)
	var upper := pieces.filter(func(b: ZombieBody) -> bool: return b.cut.ends.has("head"))[0] as ZombieBody
	var lower := pieces.filter(func(b: ZombieBody) -> bool: return b.cut.ends.has("calf_l"))[0] as ZombieBody
	t.check(upper != lower and upper.cut.ends.has("chest") and lower.cut.ends.has("calf_r") and not lower.cut.ends.has("head"), "two halves: %s and %s" % [upper.cut.ends.keys(), lower.cut.ends.keys()])
	# they fall apart, and the skin goes with the capsules
	var tree: SceneTree = t
	for i in 90:
		await tree.physics_frame
		_horde.begin(1.0 / 60.0)
	var high := upper.middle().y
	t.check(high < at.y - 0.3 and high > -1.2, "the upper half lies on the ground: %.2f" % high)
	t.check(upper.middle().distance_to(lower.middle()) > 0.12, "they lie apart: %.2f m" % upper.middle().distance_to(lower.middle()))
	var row := 4 * (ZombieRig.STATE * upper.row)
	t.equal(_horde._state[row + 15], 2.0 + upper.cut.row, "its row tells the shader where its cuts are")
	var cuts := 4 * ZombieRig.STATE * (ZombieHorde.ROWS + upper.cut.row)
	var normal := Vector3(_horde._state[cuts + 20], _horde._state[cuts + 21], _horde._state[cuts + 22])
	var place := upper.transform() * upper.cut.moves[upper.cut.anchors[0]] * (upper.cut.planes[0].normal * upper.cut.planes[0].d)
	t.check(absf(normal.dot(place) - _horde._state[cuts + 23]) < 0.001, "the plane went with the piece")
	# a second stroke through what lies there
	var hit := upper.capsule(upper.parts.filter(func(p: Dictionary) -> bool: return p.part == "chest")[0])
	var middle := (hit[0] + hit[1]) / 2.0
	var along := (hit[1] - hit[0]).normalized()
	var more := _horde.slice(upper, Plane(along, middle), middle, along.cross(Vector3.UP + Vector3.BACK * 0.1).normalized())
	t.check(more.size() >= 2 and more.all(func(b: ZombieBody) -> bool: return b.cut.planes.size() == 2 or b.cut.planes.size() == 1), "it is cut again: %d pieces" % more.size())
	_base._reset()
	return true


func test_many_cuts_stay_inside_the_limit() -> bool:
	await _start()
	for i in 14:
		var body := _body(0, i, "Idle1", Vector3(20 + i, -0.96, -12))
		var at := body.joint("spine_02")
		var pieces := _horde.slice(body, Plane(Vector3(0.6, 0.8, 0), at), at, Vector3(0.8, -0.6, 0))
		t.check(pieces.size() >= 2, "body %d is cut" % i)
	t.check(_horde.corpses.filter(func(b: ZombieBody) -> bool: return b.cut != null).size() <= ZombieBody.CUT_ROWS, "no more pieces than rows")
	var parts := _horde.falling().reduce(func(n: int, b: ZombieBody) -> int: return n + b.parts.size(), 0) as int
	t.check(parts <= 11 * 2 * ZombieHorde.LIVE_RAGDOLLS, "%d parts move" % parts)
	_base._reset()
	t.equal(_horde._cut_rows.size(), ZombieBody.CUT_ROWS, "all rows are free again")
	return true


func test_a_lost_limb_does_not_come_back() -> bool:
	await _start()
	var body := _body()
	_horde.set_lost(body, ZombieKinds.ARM_L)
	body.soil = 0.7
	var at := body.joint("spine_02")
	var pieces := _horde.slice(body, Plane(Vector3.UP, at), at, Vector3.RIGHT)
	t.check(pieces.all(func(b: ZombieBody) -> bool: return not b.cut.ends.has("lowerarm_l") and b.lost == ZombieKinds.ARM_L and b.soil == 0.7), "the arm is gone on each piece, and the earth stays")
	t.equal(pieces.filter(func(b: ZombieBody) -> bool: return ZombieHorde._holds(b, 1)).size(), 1, "one piece has its stump")
	_base._reset()
	return true
