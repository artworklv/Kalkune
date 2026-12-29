class_name Fence
extends RefCounted
## A low fence, a low wall or a closed low gate that a player on foot can vault over. Only its form counts: a steep face before him, a thin top,
## free air over it and a free place on the ground behind it.

const LOW := 0.5              ## m over the ground at its foot: a jump takes what is lower
const HIGH := 1.55            ## the wire fences of the gardens are up to 1.5 m high
const UPHILL := 0.35          ## m: the foot of the fence is at most this much over or under the feet
const THICK := 0.6
const REACH := 0.95           ## m from the axis of the player to the face …
const REACH_RUN := 0.2        ## … and the way of this time (s)
const FACING := 0.7           ## he looks at it: 45°
const RAYS: Array[float] = [0.45, 0.75, 1.05]
const ASIDE: Array[float] = [0.0, 0.2, -0.2, 0.4, -0.4]      ## m along the fence: beside a post
const BEHIND: Array[float] = [0.55, 0.7, 0.4]                ## m from the back to the axis of the player …
const BEHIND_RUN: Array[float] = [0.9, 0.7, 0.55, 0.4]       ## … after a run
const DROP := 1.6             ## m from the foot of the fence down to the ground behind it
const OVER := 0.04            ## m: the feet pass this high over the top
const TUCKED := 0.26          ## m: the radius of the body on the way over
const SKY := 1.7              ## m of free air over the top: an opening in a wall has less
const MOVABLE := 16 | 256 | 512      ## vehicles and trunks: nobody lands in them

static var _body := CapsuleShape3D.new()


## With the keys of `Ledge.at`: `fence` = its height over the ground at its foot, `land` = the feet behind it, `up` = its top over the feet.
static func at(world: World, feet: Vector3, forward: Vector3) -> Dictionary:
	var player := world.player
	if player == null or not world.is_inside_tree():
		return {}
	var mask := player.collision_mask
	var way := Vector3(forward.x, 0, forward.z).normalized()
	var speed := maxf(0.0, player.velocity.dot(way))
	var hit := {}
	for high in RAYS:
		var from := feet + Vector3(0, high, 0)
		var met := world.ray(from, from + way * (REACH + REACH_RUN * speed), mask)
		if met and absf(met.normal.y) < 0.35 and (hit.is_empty() or feet.distance_squared_to(met.position) < feet.distance_squared_to(hit.position)):
			hit = met
	if hit.is_empty():
		return {}
	var out := -Vector3(hit.normal.x, 0, hit.normal.z).normalized()
	if out.dot(way) < FACING:
		return {}
	var face: Vector3 = hit.position
	var before := _down(world, face - out * 0.12, feet.y + 0.45, feet.y - 1.0, mask)
	if is_nan(before) or absf(before - feet.y) > UPHILL + 0.02:
		return {}
	var along := Vector3(-out.z, 0, out.x)
	for aside in ASIDE:
		var win := _over(world, face + along * aside, out, along, before, mask, speed > Player.RUNS)
		if win:
			win.dist = maxf(0.0, (face - feet).dot(out) + win.width / 2.0)
			win.up = win.sill - feet.y
			return win
	return {}


## The way over the fence at one place of its face, {} = not there.
static func _over(world: World, face: Vector3, out: Vector3, along: Vector3, before: float, mask: int, run: bool) -> Dictionary:
	# from this height a ray that starts in a higher wall finds nothing, and the body does not fit over it
	var from := before + HIGH + 0.01
	var top := -INF
	var peak := 0.03             # how deep its highest place is
	var thick := 0.05
	for i in 9:
		var deep := 0.03 + 0.075 * i
		var y := _down(world, face + out * deep, from, before + LOW, mask)
		if not is_nan(y):
			thick = deep + 0.03
			if y > top:
				top = y
				peak = deep
	if thick > THICK:
		return {}
	for s: float in [-0.22, 0.22]:         # the points of the pickets beside it
		var y := _down(world, face + along * s + out * peak, from, before + LOW, mask)
		if not is_nan(y):
			top = maxf(top, y)
	if is_inf(top):
		top = _edge(world, face, out, before, mask)
		if is_nan(top):
			return {}
	var middle := face + out * thick / 2.0
	var sky := Vector3(middle.x, top + 0.03, middle.z)
	if world.ray(sky, sky + Vector3(0, SKY, 0), mask):
		return {}
	var start := face - out * (TUCKED + 0.08)
	start.y = top + OVER
	if not _fits(world, start, Player.CROUCH_H, mask):
		return {}
	for behind: float in BEHIND_RUN if run else BEHIND:
		var land := face + out * (thick + behind)
		land.y = start.y
		if not _way_free(world, start, land, mask):
			continue
		var ground := world.ray(land, Vector3(land.x, before - DROP, land.z), mask)
		if ground.is_empty() or ground.normal.y < 0.6 or ground.position.y > top - 0.3:
			continue
		land.y = ground.position.y
		if _fits(world, land + Vector3(0, TUCKED * (1.0 / ground.normal.y - 1.0), 0), Player.STAND_H, mask):
			return {"fence": top - before, "centre": middle, "along": along, "out": out, "width": thick, "lat": 0.0, "sill": top, "rest": false, "jump": true, "land": land}
	return {}


## The top of a wire without a thickness, which no ray down can meet; NAN = it is higher than HIGH.
static func _edge(world: World, face: Vector3, out: Vector3, before: float, mask: int) -> float:
	var meets := func(y: float) -> bool:
		var p := Vector3(face.x, y, face.z)
		return not world.ray(p - out * 0.1, p + out * 0.1, mask).is_empty()
	var low := maxf(face.y, before + LOW)
	var high := before + HIGH + 0.01
	if meets.call(high) or not meets.call(low):
		return NAN
	while high - low > 0.015:
		var y := (low + high) / 2.0
		if meets.call(y):
			low = y
		else:
			high = y
	return high


## The height of what a ray down meets between two heights, NAN = nothing.
static func _down(world: World, p: Vector3, from: float, to: float, mask: int) -> float:
	var hit := world.ray(Vector3(p.x, from, p.z), Vector3(p.x, to, p.z), mask)
	return hit.position.y if hit else NAN


static func _query(feet: Vector3, high: float, mask: int) -> PhysicsShapeQueryParameters3D:
	_body.radius = TUCKED
	_body.height = high
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _body
	q.transform.origin = feet + Vector3(0, high / 2.0 + 0.02, 0)
	q.collision_mask = mask | MOVABLE
	return q


static func _fits(world: World, feet: Vector3, high: float, mask: int) -> bool:
	return world.get_world_3d().direct_space_state.intersect_shape(_query(feet, high, mask), 1).is_empty()


static func _way_free(world: World, a: Vector3, b: Vector3, mask: int) -> bool:
	var q := _query(a, Player.CROUCH_H, mask)
	q.motion = b - a
	return world.get_world_3d().direct_space_state.cast_motion(q)[0] >= 1.0
