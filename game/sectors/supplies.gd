class_name Supplies
extends Node3D
## The crates with health and a vest at the strongpoints (#112). A crate always stands there: shut with a white cross while it is full, with
## its lid open after somebody took it, and shut without a cross while its sector gives nothing. The boards are instances of one box in the
## material and the vertex form of the walls (`Sacks.alike`): one draw call for a crate and no new render pipeline.

const BACK_S := 600.0              ## s until a used crate is full again, as on the server
const SHOWS := 120.0               ## m
const NEAR := 1.6                  ## m: the same reach as the use key has
const AT := 1.5                    ## m: a crate of the server so near to a strongpoint belongs to it
const OPEN_S := 0.45               ## s for the lid
const SIDE := Vector3(0.96, 0.46, 0.58)
const AREA := AABB(Vector3(-1, -0.2, -1), Vector3(2, 2, 2))

class Box:
	var id := 0                      ## of the server while it is full
	var back_at := 0                 ## ms: full again; 0 = not known
	var shut := false                ## the sector gives nothing now
	var locked := false              ## … the server took the full crate away
	var lid := 0.0                   ## 0 shut .. 1 open
	var place := Transform3D()
	var node: MultiMeshInstance3D
	var drawn := ""

var boxes: Dictionary[String, Box] = {}

var _world: World
var _sectors: Sectors
var _look_in := 0.0


func _init(world: World) -> void:
	_world = world
	name = "Supplies"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


## A new link: the crates that are full come after this. The time of the empty ones stays.
func begin() -> void:
	_sectors = _world.module(&"sectors") as Sectors
	if _sectors == null or not _sectors.gifts:
		clear()
		return
	for id in _sectors.rows:
		if not boxes.has(id):
			boxes[id] = Box.new()
		boxes[id].id = 0
		boxes[id].locked = false
		boxes[id].shut = _sectors.rows[id].st != "free"
	_look_in = 0.0


func clear() -> void:
	for id in boxes:
		if boxes[id].node:
			boxes[id].node.queue_free()
	boxes.clear()


## The server puts crate `id` at `at`. False = it is not at a strongpoint.
func put(id: int, at: Vector3) -> bool:
	for sec in boxes:
		var p := _sectors.rows[sec].sp
		if Vector2(p.x - at.x, p.z - at.z).length() < AT:
			var b := boxes[sec]
			b.id = id
			b.back_at = 0
			b.shut = false
			b.locked = false
			return true
	return false


## Crate `id` is gone: somebody took it, or `by` 0 = its sector gives nothing any more. False = it is not at a strongpoint.
func off(id: int, by: int) -> bool:
	for sec in boxes:
		var b := boxes[sec]
		if b.id == id:
			b.id = 0
			b.shut = by == 0
			b.locked = b.shut
			b.back_at = Time.get_ticks_msec() + int(BACK_S * 1000.0) if by else 0
			return true
	return false


## s until the crate is full, 0 = not known.
static func left(b: Box) -> float:
	return maxf(0.0, (b.back_at - Time.get_ticks_msec()) / 1000.0) if b.back_at else 0.0


## What a player at `feet` reads at a crate that has nothing for him; the use key does nothing there.
func usable(feet: Vector3) -> Dictionary:
	for sec in boxes:
		var b := boxes[sec]
		if b.id or b.node == null or Vector2(b.place.origin.x - feet.x, b.place.origin.z - feet.z).length() >= NEAR or absf(b.place.origin.y - feet.y) >= 1.8:
			continue
		if b.shut:
			return {"rank": UseKey.REST, "dist": 0.0, "dead": true, "parts": [{"icon": "vest", "cls": "ban"}], "text": I18n.text("crate.shut")}
		var s := left(b)
		var parts: Array = [{"icon": "vest", "cls": "dim"}, &"timer"]
		if s > 0.0:
			parts.append(PeopleUi.clock(s))
		return {"rank": UseKey.REST, "dist": 0.0, "dead": true, "parts": parts, "text": I18n.text("crate.empty")}
	return {}


func step(delta: float, eye: Vector3) -> void:
	_look_in -= delta
	if _look_in <= 0.0:
		_look_in = 0.5
		_look(eye)
	for sec in boxes:
		var b := boxes[sec]
		if b.node == null:
			continue
		b.lid = move_toward(b.lid, 0.0 if b.id or b.shut else 1.0, delta / OPEN_S)
		_draw(b)


## Crates near the eye get their boards when the ground and the material are there.
func _look(eye: Vector3) -> void:
	var works := _world.module(&"works")
	for sec in boxes:
		var b := boxes[sec]
		var s := _sectors.rows[sec]
		var far := s.sp.distance_to(eye)
		b.shut = b.id == 0 and (b.locked or s.st != "free")
		if b.node and far > SHOWS + 20.0:
			b.node.queue_free()
			b.node = null
			b.drawn = ""
		elif b.node == null and far < SHOWS and works:
			var sacks: Sacks = works.sacks()
			if sacks == null:
				works.load_models()
				continue
			var hit := _world.ray(s.sp + Vector3(0, 1.5, 0), s.sp + Vector3(0, -4, 0), Site.LAYER_WORLD)
			if hit:
				b.place = Transform3D(Basis(Vector3.UP, s.yaw), hit.position)
				b.lid = 0.0 if b.id or b.shut else 1.0
				_make(b, sacks)


func _make(b: Box, sacks: Sacks) -> void:
	b.node = Boards.node(sacks, b.place, AREA)
	add_child(b.node)


func _draw(b: Box) -> void:
	var key := "%.3f %s" % [b.lid, b.shut]
	if key == b.drawn:
		return
	b.drawn = key
	Boards.fill(b.node, boards(b.lid, not b.shut))


## The boards of a crate: [Transform3D of a box with the side 1, tone]. Its front is −z, the lid turns round its back edge.
static func boards(lid: float, cross: bool) -> Array[Array]:
	var out: Array[Array] = []
	var high := SIDE.y / 3.0
	for i in 3:
		var y := 0.03 + high * (i + 0.5)
		for k: float in [-1.0, 1.0]:
			Boards.add(out, Transform3D(), Vector3(0, y, k * SIDE.z / 2.0), Vector3(SIDE.x, high - 0.012, 0.024), Boards.WOOD + 0.7 * (i % 2) - 0.3)
			Boards.add(out, Transform3D(), Vector3(k * SIDE.x / 2.0, y, 0), Vector3(0.024, high - 0.012, SIDE.z), Boards.WOOD - 0.6 * (i % 2))
	Boards.add(out, Transform3D(), Vector3(0, 0.045, 0), Vector3(SIDE.x - 0.02, 0.03, SIDE.z - 0.02), Boards.INSIDE)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			Boards.add(out, Transform3D(), Vector3(x * 0.40, 0.03 + SIDE.y / 2.0, z * (SIDE.z / 2.0 + 0.022)), Vector3(0.075, SIDE.y, 0.024), Boards.DARK)
		Boards.add(out, Transform3D(), Vector3(x * (SIDE.x / 2.0 + 0.03), 0.33, 0), Vector3(0.04, 0.035, 0.26), Boards.DARK)      # a handle
		Boards.add(out, Transform3D(), Vector3(x * 0.3, 0.015, 0), Vector3(0.09, 0.03, SIDE.z), Boards.DARK)                   # a foot
	if cross:
		_cross(out, Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3(0, 0.26, -SIDE.z / 2.0 - 0.014)))
	var hinge := Transform3D(Basis(Vector3.RIGHT, 1.95 * smoothstep(0.0, 1.0, lid)), Vector3(0, SIDE.y + 0.045, SIDE.z / 2.0))
	for i in 4:
		Boards.add(out, hinge, Vector3(0, 0, -SIDE.z * (i + 0.5) / 4.0), Vector3(SIDE.x + 0.03, 0.026, SIDE.z / 4.0 - 0.01), Boards.WOOD + 0.5 * (i % 2))
	for x: float in [-0.36, 0.36]:
		Boards.add(out, hinge, Vector3(x, -0.022, -SIDE.z / 2.0), Vector3(0.07, 0.02, SIDE.z - 0.08), Boards.DARK)
		Boards.add(out, hinge, Vector3(x, 0.005, -SIDE.z - 0.012), Vector3(0.05, 0.09, 0.012), Boards.INSIDE)                    # a lock
	if cross:
		_cross(out, hinge * Transform3D(Basis(), Vector3(0, 0.014, -SIDE.z / 2.0)))
	return out


## A white cross on a dark board; +y of `on` is out of the wood.
static func _cross(out: Array[Array], on: Transform3D) -> void:
	Boards.add(out, on, Vector3(0, 0.004, 0), Vector3(0.36, 0.012, 0.36), Boards.DARK)
	Boards.add(out, on, Vector3(0, 0.011, 0), Vector3(0.28, 0.012, 0.09), Boards.WHITE)
	Boards.add(out, on, Vector3(0, 0.012, 0), Vector3(0.09, 0.012, 0.28), Boards.WHITE)


## [sector, "full", "empty" or "shut", s until it is full, it is drawn] of the crates that show, for the tests.
func stats() -> Array:
	return boxes.keys().filter(func(sec: String) -> bool: return boxes[sec].node != null or boxes[sec].back_at > 0).map(func(sec: String) -> Array:
		var b := boxes[sec]
		return [sec, "full" if b.id else "shut" if b.shut else "empty", roundi(left(b)), b.node != null])
