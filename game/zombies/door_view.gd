class_name DoorView
extends Node3D
## A damaged leaf in pieces (web/src/destruction/leaf.js): it trembles under a blow, cracks, gets a hole, hangs from one hinge and falls
## into the room. No own material and no own program: the pieces of a door of the site are vertices of the shader of the doors with
## free places of its texture (`Site.take_slots`), those of a house of the territory are instances of the meshes `piece_<style>_<n>`
## (parts.js). A place of the leaf here is `closed`: x or z along it, y up, the third one through it.

const SHARDS := 6                 ## the pieces 6, 7, 8 fly out of the hole …
const LOCK := 9                   ## … and this one is the lock of a steel leaf
const FALL_S := 0.55
const JOLT := 0.016               ## rad: how far a blow opens the gap at the latch
const JOLT_S := 0.32
const LOOSE_S := 3.0              ## s until a shard lies still
const LIES := 0.05                ## m from the middle of a leaf that lies to the floor
const GRAVITY := 9.81

## A piece that flies by itself.
class Loose:
	var at: Vector3
	var turn := Basis.IDENTITY
	var velocity: Vector3
	var spin: Vector3
	var floor_y: float
	var time := 0.0

var door: Site.Door               ## a door of the site, or …
var town: Object                  ## … of the territory (TownHouses.Door)
var closed: Transform3D
var box: AABB
var how := "wood"
var ready_to_show := false
var width := 0.8
var height := 2.0
var hole_at := Vector3.INF        ## its middle in the closed pose, in the world

var _world: World
var _site: Site
var _slot := -1
var _wide := 0                    ## the axis along the leaf …
var _thin := 2                    ## … and through it
var _mid := Vector3.ZERO          ## the middle of the lower edge, in the frame of the leaf
var _in := Vector3.ZERO           ## through the leaf, away from the blows, in its frame
var _dmg := 0
var _need := 1
var _jolt := INF                  ## s since the last blow …
var _force := 1.0
var _held := false
var _fall := -1.0                 ## s since the leaf fell, −1 = it hangs
var _angle := PI / 2.0            ## … and how far it falls
var _loose: Dictionary[int, Loose] = {}
var _stale := true
var _asked := -1                  ## the dents of the mesh that the worker makes
var _drawn := Transform3D()
var _random := RandomNumberGenerator.new()
var _seed := 0


## `leaf` = a Site.Door or a TownHouses.Door.
func _init(world: World, leaf: Object, side: int) -> void:
	_world = world
	_site = world.site
	if leaf is Site.Door:
		door = leaf
		closed = door.closed
		box = door.box
		_random.seed = door.index + 1
	else:
		town = leaf
		closed = Transform3D(Basis(Vector3.UP, town.yaw), town.hinge)
		box = AABB(Vector3(0, 0, -town.size.z / 2.0), town.size)
		_random.seed = town.key + 1
	_seed = _random.seed
	_wide = 0 if box.size.x > box.size.z else 2
	_thin = 2 - _wide
	_mid = box.get_center()
	_mid.y = box.position.y
	set_side(side)
	name = "leaf_%d" % _seed


## `side` as the server gives it: the blows come from the side of (along z, −along x).
func set_side(side: int) -> void:
	_in = Vector3.ZERO
	# the axes of the server: along = the wide axis of the leaf, off = (along.z, −along.x)
	var along := closed.basis * _axis(_wide)
	_in = closed.basis.inverse() * -(Vector3(along.z, 0, -along.x) * side)


static func _axis(i: int) -> Vector3:
	return Vector3.RIGHT if i == 0 else Vector3.UP if i == 1 else Vector3.BACK


# ---------------------------------------------------------------- the pieces

## Asks the worker for the pieces. `dents`: the blows on a steel leaf.
func build(dents := 0) -> void:
	if town:
		_build_town()
		return
	if _asked == dents:
		return
	_asked = dents
	var destruction := _world.module(&"destruction")
	if _slot < 0:
		_slot = _site.take_slots(LOCK + 1)
	if destruction == null or _slot < 0:
		return
	var through := closed.basis * _axis(_thin)
	# in the frame of the worker the third number grows along the thin axis
	var side := signf((closed.basis * _in).dot(through))
	var pack: Pack = await destruction.leaf({"door": door.index, "slot": _slot, "dents": dents, "side": side})
	if pack == null or not is_inside_tree() or _asked != dents or pack.doc.meshes.is_empty():
		return
	how = pack.doc.how
	width = pack.doc.w
	height = pack.doc.h
	hole_at = closed * (_mid + Vector3(0, minf(float(pack.doc.hole.y), height - 0.45), 0))
	for node in get_children():
		node.queue_free()
	for m: Dictionary in pack.doc.meshes:
		var node := MeshInstance3D.new()
		node.mesh = _site.piece_mesh(pack, m)
		node.material_override = _site.piece_material(m.material, door.house)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_end = ZombieDoors.SHOWS
		add_child(node)
	var shadow := MeshInstance3D.new()
	shadow.mesh = _site.piece_mesh(pack, pack.doc.shadow)
	shadow.material_override = _site.piece_material("k16_shadow", door.house)
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	shadow.visibility_range_end = ZombieDoors.SHOWS
	add_child(shadow)
	ready_to_show = true
	_stale = true
	_put()
	_site.veil(door.index, true)


## The pieces of a style are meshes of the territory: its houses draw them (`pieces` of a door).
func _build_town() -> void:
	how = "wood" if town.tears() else "steel" if town.style == "metal" else "glass"
	width = town.size.x
	height = town.size.y
	hole_at = closed * (_mid + Vector3(0, height * 0.675, 0))
	ready_to_show = true
	_stale = true


## The leaf of the house is there again.
func remove() -> void:
	if town:
		town.pieces.clear()
		_touch_town()
		queue_free()
		return
	if _slot >= 0:
		_site.free_slots(_slot, LOCK + 1)
		_slot = -1
	_site.veil(door.index, false)
	queue_free()


# ---------------------------------------------------------------- the blows

func set_damage(dmg: int, need: int) -> void:
	if dmg == _dmg and need == _need:
		return
	var was := _dmg
	_dmg = dmg
	_need = need
	_stale = true
	if how == "steel" and dmg > 0 and door:
		build(dmg)
	if dmg >= need - 2 and was < need - 2:
		_open_hole(_jolt < 0.1)
	elif dmg < need - 2:
		_loose.clear()


## A blow lands now; `force` 1 = a fist.
func hit(force := 1.0, held := false) -> void:
	_jolt = 0.0
	_force = force
	_held = held


## The shards of the hole, or the lock of a steel leaf, fly into the room; `fresh` = they fly now, else they lie there.
func _open_hole(fresh: bool) -> void:
	var into := (closed.basis * _in).normalized()
	if how == "glass" or (town and how == "steel"):
		return
	var pieces: Array[int] = [6, 7, 8]
	if how == "steel":
		pieces = [LOCK]
	for piece in pieces:
		var l := Loose.new()
		l.velocity = into * _random.randf_range(1.6, 3.2) + Vector3(_random.randf_range(-0.7, 0.7), _random.randf_range(0.4, 1.4), _random.randf_range(-0.7, 0.7))
		l.spin = Vector3(_random.randf_range(-9, 9), _random.randf_range(-5, 5), _random.randf_range(-9, 9))
		l.floor_y = _floor_under(hole_at + into * 0.8) if hole_at.is_finite() else closed.origin.y
		_loose[piece] = l
		if not fresh:
			for i in 90:
				_fly(l, LOOSE_S / 90.0)


func _floor_under(at: Vector3) -> float:
	var hit := _world.ray(at, at + Vector3.DOWN * 3.0, Site.LAYER_WORLD)
	return hit.position.y if hit else (closed * _mid).y


## The leaf falls away from the blows; `now` = it lies there already.
func fall(now := false) -> void:
	if _fall >= 0.0:
		return
	_fall = FALL_S if now else 0.0
	_angle = _room_to_fall()
	_stale = true


## How far the leaf turns about its lower edge until it lies on the floor, or leans on what stands there.
func _room_to_fall() -> float:
	var shape := BoxShape3D.new()
	shape.size = Vector3(width * 0.8, height * 0.86, 0.03)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.collision_mask = Site.LAYER_WORLD
	var into := (closed.basis * _in).normalized()
	var foot := closed * _mid
	var across := Vector3.UP.cross(into)
	# the floor of the room can be lower than the threshold
	var end := _floor_under(foot + into * height * 0.85 + Vector3.UP * 0.6)
	var flat := PI / 2.0 + clampf(asin(clampf((foot.y - end - LIES) / height, -0.4, 0.4)), -0.3, 0.42)
	var angle := flat
	while angle > 0.35:
		var way := (Vector3.UP * cos(angle) + into * sin(angle)).normalized()
		var up := across.cross(way) * -1.0
		q.transform = Transform3D(Basis(across, way, across.cross(way)), foot + way * height * 0.54 + (up if up.y > 0.0 else -up) * 0.09)
		if _world.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty():
			break
		angle -= 0.1
	return angle


# ---------------------------------------------------------------- the frame

## The tile of its house went away.
func lost() -> bool:
	return town != null and _world.module(&"territory").houses.doors.get(town.key) != town


func fallen() -> bool:
	return _fall >= FALL_S


## The shards still fly, the leaf still moves.
func moves() -> bool:
	return _jolt < JOLT_S or (_fall >= 0.0 and _fall < FALL_S + 0.3) or _loose.values().any(func(l: Loose) -> bool: return l.time < LOOSE_S)


func step(delta: float) -> void:
	if _jolt < JOLT_S or _jolt == 0.0:
		_jolt += delta
		_stale = true
	if _fall >= 0.0 and _fall < FALL_S + 0.3:
		_fall += delta
		_stale = true
	for l: Loose in _loose.values():
		if l.time < LOOSE_S:
			_fly(l, delta)
			_stale = true
	if _pose() != _drawn:      # somebody opens the damaged door
		_stale = true
	if _stale and ready_to_show:
		_put()


func _fly(l: Loose, delta: float) -> void:
	l.time += delta
	l.velocity.y -= GRAVITY * delta
	l.at += l.velocity * delta
	var s := l.spin.length()
	if s > 0.01:
		l.turn = (Basis(l.spin / s, s * delta) * l.turn).orthonormalized()
	var ground := l.floor_y - hole_at.y + 0.03
	if l.at.y < ground and l.velocity.y < 0.0:
		l.at.y = ground
		l.velocity = Vector3(l.velocity.x * 0.5, -l.velocity.y * 0.22, l.velocity.z * 0.5)
		l.spin *= 0.45
		# it comes to lie on its broad side
		var up := l.turn * (closed.basis * _axis(_thin))
		var flat := up.cross(Vector3.UP * signf(up.y if up.y != 0.0 else 1.0))
		if flat.length() > 0.01:
			l.turn = Basis(flat.normalized(), minf(flat.length(), 1.0) * 0.6) * l.turn


## The whole leaf in this frame, in its own frame.
func _whole() -> Transform3D:
	var out := Transform3D.IDENTITY
	var along := _axis(_wide)
	var hinge := box.position[_wide] if absf(box.position[_wide]) < absf(box.end[_wide]) else box.end[_wide]
	if _jolt < JOLT_S:
		# the frame stops it at once: a short tremble
		var k := exp(-_jolt * 13.0) * cos(_jolt * 62.0) * JOLT * _force * (0.55 if _held else 1.0)
		var about := along * hinge
		var way := signf((Vector3.UP.cross(_mid * _axis(_wide) - about)).dot(_in))
		out = _about(about, Basis(Vector3.UP, maxf(k, -0.004) * way)) * out
	if _dmg >= _need - 1:
		# the upper hinge is loose: the side of the latch hangs, and the top leans into the room
		var low := along * hinge + Vector3.UP * (box.position.y + 0.25)
		var down := signf((_axis(_thin).cross(_mid - low)).y)
		out = _about(low, Basis(_axis(_thin), -0.034 * down)) * out
		out = _about(_mid, Basis(Vector3.UP.cross(_in).normalized(), 0.028)) * out
	if _fall >= 0.0:
		var t := minf(_fall / FALL_S, 1.0)
		var after := _fall - FALL_S
		var angle := _angle * t * t * (0.35 + 0.65 * t)
		if after > 0.0:
			angle -= 0.05 * absf(sin(after * 14.0)) * exp(-after * 11.0)
		var lift := Vector3.UP * (LIES * sin(minf(angle, PI / 2.0)))
		out = Transform3D(Basis.IDENTITY, lift + _in * 0.06 * t) * _about(_mid + _in * 0.02, Basis(Vector3.UP.cross(_in).normalized(), angle)) * out
	return out


static func _about(at: Vector3, turn: Basis) -> Transform3D:
	return Transform3D(turn, at - turn * at)


## How far a piece round the hole left its place.
func _crack(piece: int) -> Transform3D:
	if how != "wood" or piece >= SHARDS or _dmg < maxi(1, _need - 3) and _fall < 0.0:
		return Transform3D.IDENTITY
	var k := 1.0 + 0.9 * (_dmg - (_need - 3)) + (1.5 if _fall >= 0.0 else 0.0)
	var r := RandomNumberGenerator.new()
	r.seed = _seed * 16 + piece
	var side := -1.0 if piece == 2 or piece == 3 else 1.0 if piece >= 4 else 0.0
	var off := _axis(_wide) * (side * 0.0022 + r.randf_range(-0.0008, 0.0008)) + _in * r.randf_range(-0.001, 0.0055) + Vector3(0, -0.0015 if piece == 1 else 0.0, 0)
	var turn := Basis(Vector3.UP, r.randf_range(-0.006, 0.006)) * Basis(_axis(_thin), r.randf_range(-0.0025, 0.0025))
	return Transform3D(Basis.IDENTITY, off * k) * _about(_mid + Vector3(0, height / 2.0, 0), Basis.IDENTITY.slerp(turn, minf(k / 3.0, 1.0)))


func _put() -> void:
	_stale = false
	_drawn = _pose()
	var back := closed.affine_inverse()
	var whole := _drawn * _whole()
	if town:
		town.pieces.resize(LOCK if how == "wood" else 1)
	for piece in (town.pieces.size() if town else LOCK + 1):
		var to := whole * _crack(piece) * back
		if _loose.has(piece):
			var l := _loose[piece]
			to = Transform3D(l.turn, hole_at + l.at - l.turn * hole_at)
		if town:
			town.pieces[piece] = to * closed
		else:
			_site.place_slot(_slot + piece, closed.origin, to)
	if town:
		_touch_town()


func _touch_town() -> void:
	var territory := _world.module(&"territory")
	if territory:
		territory.houses.touch_doors()


func _pose() -> Transform3D:
	return town.pose() if town else door.pose()


## The way a → b goes through the hole.
func open(a: Vector3, b: Vector3) -> bool:
	if how != "wood" or _dmg < _need - 2 or _fall >= 0.0:
		return false
	var back := _drawn.affine_inverse()
	var p := back * a - _mid
	var q := back * b - _mid
	if p[_thin] * q[_thin] >= 0.0:
		return false
	var at := p.lerp(q, p[_thin] / (p[_thin] - q[_thin]))
	var up := (hole_at - closed * _mid).y
	return absf(at[_wide]) < 0.16 and absf(at.y - up) < 0.19
