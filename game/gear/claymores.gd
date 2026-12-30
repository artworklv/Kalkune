class_name Claymores
extends Node3D
## The Claymores (#282): those that stand, the outline of the one in the hand, the blast. The server has the trigger and the damage; the page
## of the owner measures the free way of the balls, because only it knows the walls.
##
## `TurretPlan` draws the outline with its fan. It asks its owner for `kinds`, `rules`, `all`, `models` and `ground()`: here a mine answers.

const REACH := 2.2                 ## m: to take one back
const FLAT := 0.82                 ## of the normal of the ground: a steeper place does not hold it
const FAR := 8.0                   ## m: from here on the light model
const PEPPER := 26                 ## balls whose marks show
const EYE := Vector3(0, 0.15, 0)

class Mine:
	var id := 0
	var by := 0
	var at := Vector3.ZERO
	var yaw := 0.0
	var near: Node3D
	var far: Node3D

var kinds: Array = [{"arc": 60.0, "range": 22.0}]
var rules := {"height": 0.15}
var models: Object = self
var all := {}                      ## for TurretPlan: no turret turns here
var mines: Dictionary[int, Mine] = {}
var rule := {}
var plan: TurretPlan
var holding := false               ## the key is down: the outline shows

var _world: World
var _combat: Combat
var _wants := false                ## the key went up before the fan was ready
var _warned := ""


func _init(world: World, combat: Combat) -> void:
	_world = world
	_combat = combat
	name = "Claymores"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func open(field: Dictionary) -> void:
	rule = field.get("claymore", {})
	if rule:
		kinds = [{"arc": rule.arc, "range": rule.range}]
	if plan == null:
		plan = TurretPlan.new(_world, self)
		add_child(plan)


func ground() -> WorksGround:
	return null


## The corners of the pale mine of the outline.
func corners(_k: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	var node := _combat.models.held("claymore_far")
	if node == null:
		return BoxMesh.new().get_faces()
	add_child(node)
	for m: MeshInstance3D in ([node] if node is MeshInstance3D else []) + node.find_children("*", "MeshInstance3D", true, false):
		var place := node.global_transform.affine_inverse() * m.global_transform
		for p in m.mesh.get_faces():
			out.append(place * p)
	node.queue_free()
	return out


# ---------------------------------------------------------------- the mines of the server

func clear() -> void:
	for id: int in mines.keys():
		remove(id)
	stop()


func add(ev: Dictionary, first := false) -> void:
	remove(int(ev.id))
	var m := Mine.new()
	m.id = int(ev.id)
	m.by = int(ev.by)
	m.at = Combat.vec(ev.p)
	m.yaw = float(ev.yaw)
	mines[m.id] = m
	_dress(m)
	if first:
		return
	_combat.sound(&"play", ["claymore_set", null if m.by == _combat.my_id() else m.at])
	get_tree().create_timer(float(rule.get("arm", 2.0))).timeout.connect(func() -> void:
		if mines.get(m.id) == m:
			_combat.sound(&"play", ["claymore_arm", m.at]))


## The models load after the first mines of a late page.
func _dress(m: Mine) -> void:
	var near := _combat.models.held("claymore")
	if near == null:
		return
	m.near = near
	m.far = _combat.models.held("claymore_far")
	var up := _slope(m.at)
	var turn := Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, m.yaw)
	for node: Node3D in [m.near, m.far]:
		if node:
			node.transform = Transform3D(turn, m.at)
			add_child(node)


func _slope(at: Vector3) -> Vector3:
	var hit := _world.ray(at + Vector3(0, 0.5, 0), at - Vector3(0, 0.5, 0), Site.LAYER_WORLD)
	return hit.normal if hit and hit.normal.y > FLAT else Vector3.UP


func remove(id: int) -> void:
	var m: Mine = mines.get(id)
	if m == null:
		return
	for node: Node3D in [m.near, m.far]:
		if node:
			node.queue_free()
	mines.erase(id)


## It goes off: the blast behind, the balls in front.
func blast(ev: Dictionary) -> void:
	var mine := int(ev.by) == _combat.my_id()
	remove(int(ev.id))
	var at := Combat.vec(ev.p) + EYE
	var turn := Basis(Vector3.UP, float(ev.yaw))
	var way := turn * Vector3.FORWARD
	_combat.fx_call(&"blast", [at, &"frag", "grass", Vector3.UP, Vector3.ZERO, -1, 0.0])
	_combat.flash("c4", at + way * 0.3 + Vector3(0, 0.3, 0), 0.7)
	_combat.sound(&"blast", ["claymore", at, false])
	var half := deg_to_rad(float(kinds[0].arc)) / 2.0
	for i in PEPPER:
		var ball := turn * Basis(Vector3.UP, randf_range(-half, half)) * Basis(Vector3.RIGHT, randf_range(-0.05, 0.12)) * Vector3.FORWARD
		var hit := _combat.trace.reach(at, ball, float(kinds[0].range))
		if hit and hit.door < 0:
			_combat.fx_call(&"impact", [hit.position, hit.normal, hit.surface, 1, ball, hit.node])
	var broke: Dictionary = _combat._break_round(at, 3.0, 0.0, mine)
	_combat._break_list({"g": _combat._panes(at + way, 5.0), "l": broke.l, "m": broke.m}, at)
	_combat._shove(at, 2.5, mine)
	var destruction := _world.module(&"destruction")
	if destruction:
		destruction.quake(at, 0.8)


# ---------------------------------------------------------------- the one in the hand

func _may() -> bool:
	var player := _world.player
	return _combat.alive and _combat._is_active() and not _combat.page_open and not _combat.wheel.open and not _combat.throw_view.active and _combat.lent == null and not _combat.binoculars.busy \
		and _combat.seat().is_empty() and not player.swims and not player.on_ladder and player._vault.is_empty() and player.on_floor


## The key: held = the outline, its end puts the mine down.
func key(down: bool) -> void:
	if rule.is_empty() or not down and not holding:
		return
	if not down:
		_wants = true
		return
	if not _may():
		return
	if _combat.bag.get("claymore", 0) <= 0:
		_combat.note([{"icon": "claymore", "cls": "ban"}, {"icon": "shop"}], _combat.text("mine.none"))
		return
	holding = true
	_wants = false
	_combat.trigger(false)
	plan.begin(0)


func stop() -> void:
	holding = false
	_wants = false
	if plan:
		plan.end()


func step(_dt: float) -> void:
	for m: Mine in mines.values():
		if m.near == null:
			_dress(m)
		if m.near and m.far:
			var close := m.at.distance_to(_combat.view.origin) < FAR
			m.near.visible = close
			m.far.visible = not close
	if not holding:
		return
	if not _may():
		stop()
		return
	var view := _combat.view
	plan.move(view.origin, -view.basis.z, _world.player.global_position, _world.player.yaw, 0)
	var why := _bad()
	plan.paint(why.is_empty())
	var hud := _world.module(&"hud")
	if hud:
		hud.offer(&"claymore", "claymore", "" if why.is_empty() else "ban", _combat.text("mine.put" if why.is_empty() else "mine." + why))
	if not _wants or plan._next < TurretPlan.RAYS:
		return
	if why:
		_combat.note([{"icon": "claymore", "cls": "ban"}], _combat.text("mine." + why))
	else:
		var free := []
		for i in int(rule.rays):
			free.append(snappedf(plan.reach[roundi(float(i) / (int(rule.rays) - 1) * (TurretPlan.RAYS - 1))], 0.01))
		_combat.tell({"t": "mine", "p": Combat.point(plan.pose.origin), "yaw": snappedf(plan.pose.basis.get_euler().y, 0.001), "f": free})
		_combat._act("Use")
	stop()


## Why the mine cannot stand there, "" = it can.
func _bad() -> String:
	if not plan.visible:
		return "ground"
	var at := plan.pose.origin
	var hit := _world.ray(at + Vector3(0, 0.6, 0), at - Vector3(0, 0.4, 0), Site.LAYER_WORLD)
	if hit.is_empty() or hit.normal.y < FLAT:
		return "ground"
	var territory := _world.module(&"territory")
	if territory and territory.water_depth(at) > 0.05:
		return "ground"
	if _world.ray(_combat.view.origin, at + EYE, Site.LAYER_WORLD):
		return "wall"
	return ""


# ---------------------------------------------------------------- for the use key and the maps

func aimed(from: Vector3, to: Vector3) -> Mine:
	var best: Mine = null
	var least := REACH
	for m: Mine in mines.values():
		var pair := Geometry3D.get_closest_points_between_segments(from, from + from.direction_to(to) * REACH, m.at, m.at + Vector3(0, 0.2, 0))
		var d := from.distance_to(pair[0])
		if pair[0].distance_to(pair[1]) < 0.25 and d < least:
			least = d
			best = m
	return best


func usable(from: Vector3, to: Vector3) -> Dictionary:
	var m := aimed(from, to) if _combat.alive and _combat.seat().is_empty() else null
	if m == null:
		return {}
	var mine := m.by == _combat.my_id()
	return {"rank": UseKey.CHARGE, "dist": from.distance_to(m.at), "dead": not mine, "parts": [{"icon": "claymore"}] + ([] if mine else [{"icon": "people"}]),
		"text": _combat.text("mine.take" if mine else "mine.other"), "use": func() -> void:
			if mine:
				_combat.tell({"t": "mineback", "id": m.id})
				_combat._act("Take")}


func map_marks() -> Array:
	return mines.values().filter(func(m: Mine) -> bool: return m.by == _combat.my_id()).map(func(m: Mine) -> Dictionary: return {"kind": "mine", "x": m.at.x, "z": m.at.z})
