extends RefCounted
## The people behind a wall (#133): how high they are, that their feet and hands stay where they belong, and that nobody jumps.

const Players := preload("res://tests/test_players.gd")
const FRAME := 1.0 / 60.0
const LOW := 1.02                 ## m: 8 cm less than the wall
const WALL := 0.39                ## m from his post to the sacks

var t: Object
var _base: Object


func _actor(look: int, w: int) -> Actor:
	if _base == null:
		_base = Players.new()
		_base.t = t
	var a: Actor = await _base._actor(look, w)
	await CoverClips.make(a.body, t as SceneTree)
	a.position = Vector3.ZERO
	return a


func _top(a: Actor) -> float:
	var top := 0.0
	for p: Dictionary in Actor.BODY:
		if p.part != "head":                 # its capsule is longer than the skull
			for end in a.capsule(p):
				top = maxf(top, end.y + float(p.r))
	var head := a.bone_world("head").origin
	return maxf(top, (head + a.bone_world("neck_01").origin.direction_to(head) * 0.2).y + 0.02)


func _state(more := {}) -> Actor.State:
	var st := Actor.State.new()
	st.wall = 0.0
	for key: String in more:
		st.set(key, more[key])
	return st


func _palm(a: Actor, side: String) -> Vector3:
	var hand := a.bone_world("hand_" + side).origin
	return hand + hand.direction_to(a.bone_world("middle_01_" + side).origin) * CoverClips.PALM


func test_a_hidden_person_is_lower_than_the_wall() -> bool:
	for body: Array in [[0, 11], [2, 8], [6, 1], [7, 9]]:
		var a := await _actor(body[0], body[1])
		var hidden := _state({"cover": 1.0})
		_base._run(a, hidden, 1.0)
		var top := 0.0
		var ahead := 0.0
		for i in 300:
			if i == 60:
				a.reload(false)
			_base._run(a, hidden, FRAME)
			top = maxf(top, _top(a))
			ahead = maxf(ahead, -a.muzzle_world().z)
			for p: Dictionary in Actor.BODY:
				for end in a.capsule(p):
					ahead = maxf(ahead, -end.z + float(p.r) * 0.6)
		t.check(top < LOW, "look %d: he waits and loads below %.2f m: %.2f" % [body[0], LOW, top])
		t.check(ahead < WALL + 0.05, "no limb and no gun in the wall: %.2f m of %.2f" % [ahead, WALL])
		var run := _state({"low": true, "velocity": Vector3(0, 0, -2.8), "wall": NAN})
		_base._run(a, run, 0.6)
		top = 0.0
		for i in 60:
			_base._run(a, run, FRAME)
			top = maxf(top, _top(a))
		t.check(top < LOW, "look %d: he runs bent: %.2f" % [body[0], top])
		a.free()
	return true


## Down and up again, also back in the middle of the way: his feet stay, and no bone jumps.
func test_he_comes_up_and_goes_down_on_the_spot() -> bool:
	for body: Array in [[0, 1], [6, 8]]:
		var a := await _actor(body[0], body[1])
		var st := _state({"cover": 1.0})
		_base._run(a, st, 1.0)
		var feet := [a.bone_world("ball_l").origin, a.bone_world("ball_r").origin]
		var head := a.bone_world("head").origin
		var slides := 0.0
		var jump := 0.0
		for i in 240:
			st.cover = 1.0 if i < 30 or i > 100 and i < 115 or i > 180 else 0.0
			_base._run(a, st, FRAME)
			slides = maxf(slides, maxf(feet[0].distance_to(a.bone_world("ball_l").origin), feet[1].distance_to(a.bone_world("ball_r").origin)))
			jump = maxf(jump, head.distance_to(a.bone_world("head").origin))
			head = a.bone_world("head").origin
		t.check(slides < 0.02, "look %d: his feet slide %.3f m" % [body[0], slides])
		t.check(jump < 0.09, "the head moves %.3f m in a frame at most" % jump)
		# a shot that is here already
		_base._run(a, st, 0.5)
		st.cover = 0.0
		st.quick = true
		_base._run(a, st, 0.23)
		t.check(a.bone_world("head").origin.y > 1.45, "up for a shot after 0.2 s: %.2f" % a.bone_world("head").origin.y)
		a.free()
	return true


func test_the_hands_stay_at_the_sack() -> bool:
	for look: int in [0, 6]:
		var a := await _actor(look, 9)
		var sack := Transform3D.IDENTITY
		var st := _state({"task": &"SackCarry", "velocity": Vector3(0, 0, -1.6), "wall": NAN})
		_base._run(a, st, 0.5)
		var off := 0.0
		for i in 80:
			_base._run(a, st, FRAME)
			sack = a.skeleton.global_transform * a.between_palms()
			for side: String in ["l", "r"]:
				var at: Vector3 = sack.affine_inverse() * _palm(a, side)
				off = maxf(off, at.distance_to(CoverClips.GRIP * Vector3(1.0 if side == "l" else -1.0, 1, 1)))
			t.check(sack.basis.y.y > 0.97, "the sack stays level")
		t.check(off < 0.02, "look %d: a hand is %.3f m beside its place at the sack" % [look, off])
		t.check(a._gun_node.visible and a._gun_node.global_position.z > 0.05, "his gun hangs on the back")
		# it goes down to its height, and his feet stay
		st = _state()
		_base._run(a, st, 0.5)
		for i in 3:
			st.task = StringName("SackPut%d" % i)
			st.task_t = 0.0
			_base._run(a, st, 0.4)
			var foot := a.bone_world("ball_l").origin
			var slides := 0.0
			while st.task_t < CoverClips.PUT:
				st.task_t += FRAME
				_base._run(a, st, FRAME)
				slides = maxf(slides, foot.distance_to(a.bone_world("ball_l").origin))
				sack = a.skeleton.global_transform * a.between_palms()
				if absf(st.task_t - CoverClips.PUT_DOWN + 0.05) < FRAME:
					t.check(absf(sack.origin.y - CoverClips.PUTS[i]) < 0.05, "the sack comes to %.1f m: %.2f" % [CoverClips.PUTS[i], sack.origin.y])
			t.check(slides < 0.02, "his feet slide %.3f m" % slides)
		a.free()
	return true


## The gun of the gunner follows the height of the wall: the slot, the top of a straight piece, a torn one.
func test_the_gun_follows_the_height_of_the_wall() -> bool:
	for look: int in [0, 6]:
		var a := await _actor(look, 11)
		var over: Array[float] = []
		for high: float in [0.66, 0.72, 0.92, 1.1]:
			_base._run(a, _state({"mounted": true, "sill": high}), 1.5)
			over.append(a.muzzle_world().y - high)
		t.check(over.max() - over.min() < 0.03, "look %d: the muzzle is as high over each wall: %s" % [look, over])
		a.free()
	return true


func test_end() -> bool:
	if _base:
		_base._world.free()
	return true
