class_name Rockets
extends Node3D
## The grenades of the RPG-7 in flight (game.js): out of the tube at 115 m/s, the motor starts after 11 m and burns to
## 294 m/s. The page of the shooter decides where it explodes and tells `boom`; at a low graze it glances off (`deflect`).

const OWN_SHOW := 1.5          ## m: the own rocket starts at the eye and shows after this way
const REMOTE_HOLD := 1.0       ## s: a rocket of another player waits at the wall for its end
const MOTOR: Array[float] = [0.15, 1.0, 0.3]      ## the light of the motor in each stage

class Rocket:
	var own := false
	var o: Vector3               ## start and way of the leg
	var d: Vector3
	var t0 := 0.0
	var t1 := 0.0
	var v := 0.0                 ## the speed of a leg after a glance
	var turns := 0
	var s := 0.0
	var reach := 0.0
	var end := {}                ## what stands at the end of the leg
	var before: Vector3
	var stage := 0
	var axis := Vector3.ZERO
	var rate := 0.0
	var exploded := -1.0
	var node: Node3D
	var sound: Object
	var light: Object

var combat: Combat
var rule: Dictionary = Ballistics.ROCKET
var flying: Dictionary[int, Rocket] = {}
var _now := 0.0


func _init(weapons: Combat) -> void:
	combat = weapons
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


static func facing(way: Vector3) -> Basis:
	return Basis.looking_at(way, Vector3.UP if absf(way.y) < 0.99 else Vector3.RIGHT)


func add(rid: int, o: Vector3, d: Vector3, own: bool, muzzle: Vector3) -> void:
	var r := Rocket.new()
	r.own = own
	r.o = o
	r.d = d.normalized()
	r.t0 = _now
	r.t1 = _now
	r.before = o
	r.node = combat.models.model("pg7v")
	if r.node == null:
		r.node = Node3D.new()
	r.node.transform = Transform3D(facing(r.d), o)
	r.node.visible = not own
	add_child(r.node)
	combat.flash("rpg7", o)
	r.light = combat.flash("rocket", o, MOTOR[0])
	r.sound = combat.sound(&"loop", ["rocket_fly_loop", o])
	if own:
		combat.fx_call(&"muzzle", [muzzle, r.d, Arsenal.RPG, true])
	_look_ahead(r, Ballistics.rocket_dist(rule, rule.life))
	flying[rid] = r


func _look_ahead(r: Rocket, length: float) -> void:
	r.end = combat.trace.reach(r.o, r.d, length)
	r.reach = r.end.dist if r.end else length
	# glass always fires the fuze
	var glass := combat.world.module(&"glass")
	if glass and glass.has_method("first_pane"):
		var pane: Dictionary = glass.first_pane(r.o, r.o + r.d * r.reach)
		if pane:
			r.reach = r.o.distance_to(pane.position)
			r.end = {}
	var territory := combat.world.module(&"territory")
	if territory and territory.has_method("glass_at"):
		var t: float = territory.glass_at(r.o, r.o + r.d * r.reach)
		if t < r.reach:
			r.reach = t
			r.end = {}


func _dist(r: Rocket) -> float:
	return (_now - r.t1) * r.v if r.turns else Ballistics.rocket_dist(rule, _now - r.t0)


func step(dt: float) -> void:
	_now += dt
	for rid: int in flying.keys():
		var r := flying[rid]
		if r.exploded >= 0.0:
			if _now - r.exploded > 2.0:          # the server refused the blast
				remove(rid)
			continue
		var s := _dist(r)
		if r.own:
			var at := _meets(r, minf(s, r.reach))
			if at < 0.0 and s >= r.reach:
				if _glance(rid, r):
					continue
				at = r.reach - 0.05
			if at >= 0.0:
				_explode(rid, r, at)
				continue
		else:
			var late := r.reach / r.v if r.turns else Ballistics.rocket_time(rule, r.reach)
			if _now - r.t1 - late > REMOTE_HOLD or _now - r.t0 > rule.life:
				remove(rid)
				continue
			s = minf(s, r.reach)
		r.s = s
		_show(r, dt)


## Somebody or a trunk on the way since the last frame: its distance on the leg, or −1.
func _meets(r: Rocket, to: float) -> float:
	if to <= r.s:
		return -1.0
	var from := r.o + r.d * r.s
	var hit := combat.trace.living(from, r.o + r.d * to)
	var at: float = r.s + hit.dist if hit else -1.0
	var plants := combat.world.module(&"plants")
	if plants and plants.has_method("wall"):
		var trunk: float = r.s + plants.wall(from, r.o + r.d * to)
		if trunk < to and (at < 0.0 or trunk < at):
			at = maxf(r.s, trunk - 0.05)
	return at


func _show(r: Rocket, dt: float) -> void:
	var at := r.o + r.d * r.s
	r.node.position = at
	if r.axis:
		r.node.basis = Basis(r.axis, r.rate * dt) * r.node.basis
	if r.s > OWN_SHOW:
		r.node.visible = true
	var stage := Ballistics.rocket_stage(rule, _now - r.t0)
	if r.light:
		r.light.position = at - r.d * 0.5
		r.light.gain = MOTOR[stage]
	if r.sound:
		r.sound.move(at)
	var lit := Ballistics.rocket_dist(rule, rule.ignite)
	if stage > 0 and r.stage == 0 and (r.turns or r.s >= lit):
		var from := at if r.turns else r.o + r.d * lit
		combat.fx_call(&"ignite", [from, r.d])
		combat.fx_call(&"trail", [from, at, stage])
	else:
		combat.fx_call(&"trail", [r.before, at, stage])
	r.before = at
	r.stage = stage


func _explode(rid: int, r: Rocket, at: float) -> void:
	var p := r.o + r.d * at
	combat.fx_call(&"trail", [r.before, p, Ballistics.rocket_stage(rule, _now - r.t0), false])
	r.node.visible = false
	if r.sound:
		r.sound.stop()
		r.sound = null
	r.exploded = _now         # until the server answers it stays where it hit
	combat.rocket_ends(rid, p, r.d)


## The own rocket is at the surface: with a low graze the fuze does not fire. True = it flies on.
func _glance(rid: int, r: Rocket) -> bool:
	if r.turns >= Ballistics.GLANCE_COUNT or r.end.is_empty():
		return false
	var out := Ballistics.rocket_glance(r.d, r.end.normal, randf)
	if out == Vector3.ZERO:
		return false
	var p: Vector3 = r.end.position + r.end.normal * 0.08
	combat.tell({"t": "deflect", "id": rid, "p": Combat.point(p), "d": Combat.unit(out), "n": Combat.unit(r.end.normal)})
	turn(rid, p, out, r.end)
	return true


## A new leg from `p` along `d`, slower and tumbling. `at` = the surface.
func turn(rid: int, p: Vector3, d: Vector3, at: Dictionary) -> void:
	var r: Rocket = flying.get(rid)
	if r:
		combat.fx_call(&"trail", [r.before, p, Ballistics.rocket_stage(rule, _now - r.t0), false])
		r.before = p
		r.v = Ballistics.GLANCE_KEEP * (r.v if r.turns else Ballistics.rocket_speed(rule, _now - r.t0))
		r.o = p
		r.d = d
		r.t1 = _now
		r.turns += 1
		r.s = 0.0
		r.node.basis = facing(d)
		r.axis = d.cross(Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized()).normalized()
		r.rate = randf_range(10.0, 20.0)
		_look_ahead(r, r.v * maxf(0.0, rule.life - (_now - r.t0)))
	combat.fx_call(&"glance", [at.position, at.normal, d, at.surface])
	combat.sound(&"glance", [p, d])
	combat.flash("glance", p)


## The rocket is gone; its last way, or down when nobody knows it.
func remove(rid: int) -> Vector3:
	var r: Rocket = flying.get(rid)
	if r == null:
		return Vector3.DOWN
	if r.sound:
		r.sound.stop()
	if r.light:
		r.light.end()
	r.node.queue_free()
	flying.erase(rid)
	return r.d


func clear() -> void:
	for rid: int in flying.keys():
		remove(rid)
