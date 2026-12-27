class_name Grenades
extends Node3D
## The hand grenades in the world (grenades.js): the flight with its bounces, the blast with its splinters, the smoke. The
## page of the thrower decides the way (`gmove` at each bounce, `gboom` at the end); the others fly by the same rule from
## the same start.

const KINDS: Array[Dictionary] = [
	{"id": "f1", "r": 0.028, "radius": 14.0, "spin": 9.0, "hard": 0.36},
	{"id": "rgd5", "r": 0.028, "radius": 9.0, "spin": 10.0, "hard": 0.4},
	{"id": "rdg2", "r": 0.023, "radius": 0.0, "spin": 6.0, "hard": 0.25}]
const SMOKE := 2
const STEP := 1.0 / 120.0
const TELL_V := 0.8            ## m/s: slower bounces are not told
const HOLD_S := 2.5            ## s: a grenade without an answer of the server goes
const SMOKE_S := 40.0
const SMOKE_R := 4.6
const PUFF_S := 0.085
const RAYS := 26               ## splinters that show
const SEEN := 60.0             ## m: nobody sees the holes of the splinters farther away

class Grenade:
	extends Ballistics.Body
	var id := 0
	var own := false
	var k := 0
	var t := 0.0
	var end := INF
	var left := 0.0
	var done := 0.0            ## s since its end, 0 = it flies
	var laid := false
	var axis := Vector3.RIGHT
	var spin := 0.0
	var node: Node3D

var combat: Combat
var flying: Dictionary[int, Grenade] = {}
var waiting: Array[Grenade] = []        ## own ones that the server has not numbered yet
var clouds: Array[Dictionary] = []      ## {p, left, age, t, sound}


func _init(weapons: Combat) -> void:
	combat = weapons
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func _start(own: bool, k: int, o: Vector3, v: Vector3, fuse: float) -> Grenade:
	var g := Grenade.new()
	g.own = own
	g.k = k
	g.p = o
	g.v = v
	g.r = KINDS[k].r
	g.hard = KINDS[k].hard
	g.end = fuse
	g.spin = KINDS[k].spin
	g.axis = (Vector3(-v.z, 0, v.x).normalized() + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized() * 0.35).normalized()
	g.node = combat.models.held(KINDS[k].id)
	if g.node == null:
		g.node = Node3D.new()
	for role: String in ["pin", "lever", "cap"]:        # it flies without them
		var part := GunModels.part(g.node, role)
		if part:
			part.free()
	g.node.position = o
	add_child(g.node)
	return g


## The own throw, at once; its number comes with `add`.
func launch(k: int, o: Vector3, v: Vector3) -> void:
	waiting.append(_start(true, k, o, v, INF))


## The event `gren`.
func add(ev: Dictionary, own: bool) -> void:
	var g: Grenade = null
	for x in waiting:
		if own and x.k == int(ev.k):
			g = x
			break
	if g:
		waiting.erase(g)
	else:
		g = _start(own, int(ev.k), Combat.vec(ev.o), Combat.vec(ev.v), ev.fuse)
	g.id = int(ev.id)
	g.end = g.t + float(ev.fuse)
	flying[g.id] = g


func move(ev: Dictionary) -> void:
	var g: Grenade = flying.get(int(ev.id))
	if g and not g.own:
		g.p = Combat.vec(ev.p)
		g.v = Combat.vec(ev.v)
		g.rest = g.v == Vector3.ZERO


func _remove(g: Grenade) -> void:
	g.node.queue_free()
	flying.erase(g.id)
	waiting.erase(g)


func clear() -> void:
	for g: Grenade in flying.values() + waiting:
		_remove(g)
	for c in clouds:
		if c.sound:
			c.sound.stop()
	clouds.clear()


func _fly(g: Grenade, dt: float) -> void:
	g.t += dt
	g.left += minf(dt, 0.1)
	var hit := {}
	while g.left >= STEP:
		g.left -= STEP
		if g.own and not g.rest and combat.break_glass(g.p, g.p + g.v * STEP + g.v.normalized() * g.r, g.v.normalized()):
			g.v *= 0.7
		var h := Ballistics.step_grenade(g, STEP, combat.trace.reach)
		if h and (hit.is_empty() or h.speed > hit.speed):
			hit = h
		if g.rest:
			break
	if hit:
		if hit.speed > 0.5:
			combat.sound(&"grenade_bounce", [g.p, not hit.soft, minf(1.0, hit.speed / 7.0)])
		# it tumbles slower, least on earth
		g.spin = minf(g.spin * (0.35 if hit.soft else 0.75), g.v.length() / g.r * 0.5)
		if g.own and g.id and (hit.speed > TELL_V or g.rest):
			combat.tell({"t": "gmove", "id": g.id, "p": Combat.point(g.p), "v": Combat.point(g.v)})
	g.node.position = g.p
	if not g.rest:
		g.node.basis = Basis(g.axis, g.spin * dt) * g.node.basis
	elif not g.laid:
		# at rest the long axis lies on the floor
		g.laid = true
		var lie := g.node.basis.y
		lie.y = 0.0
		g.node.basis = Basis(Quaternion(Vector3.UP, lie.normalized() if lie.length_squared() > 1e-4 else Vector3.RIGHT))
	if g.k == SMOKE and g.t > 0.6 and randf() < dt * 30.0:
		_puff(g.p, 0.15, 0.7, 1.6)


func _puff(p: Vector3, from: float, to: float, life: float, alpha := 0.55) -> void:
	combat.fx_call(&"particles", [{"p": p, "v": Vector3(0, 0.5, 0), "spread": 0.6, "tile": 17, "color": 0xb9b7ae, "alpha": alpha, "size": [from, to], "life": life, "drag": 1.2, "spin": 0.4}])


func step(dt: float) -> void:
	if dt <= 0.0:
		return
	for g in waiting.duplicate():
		_fly(g, dt)
		if g.t > HOLD_S:
			_remove(g)
	for g: Grenade in flying.values():
		if g.done > 0.0:
			g.done += dt
			if g.done > (SMOKE_S if g.k == SMOKE and g.laid else HOLD_S):
				_remove(g)
			continue
		_fly(g, dt)
		if g.t >= g.end:
			g.done = 0.001
			if g.own:
				combat.grenade_ends(g)
	_smoke(dt)


## The event `gblast`: the blast, or the cloud. Returns its place.
func end(ev: Dictionary) -> Vector3:
	var p := Combat.vec(ev.p)
	var k := int(ev.k)
	var g: Grenade = flying.get(int(ev.id))
	if g and k != SMOKE:
		_remove(g)
	elif g:
		g.p = p            # the pot lies in its cloud
		g.laid = true
		g.done = 0.001
	if k == SMOKE:
		add_cloud(p, SMOKE_S)
	else:
		_blast(k, p)
	return p


func _blast(k: int, p: Vector3) -> void:
	var ground := combat.trace.reach(p + Vector3(0, 0.15, 0), Vector3.DOWN, 0.8)
	if ground.is_empty():
		ground = combat.trace.nearest(p, 1.5)
	combat.flash("frag", p + Vector3(0, 0.4, 0))
	combat.fx_call(&"blast", [p, &"frag" if k == 0 else &"frag_small", ground.surface if ground else "", ground.normal if ground else Vector3.ZERO])
	if p.distance_to(combat.view.origin) < SEEN:
		var from := p + Vector3(0, 0.12, 0)
		for i in int(RAYS * (1.0 if k == 0 else 0.6)):
			var way := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized()
			way.y = absf(way.y) * 0.8 - 0.08
			way = way.normalized()
			var hit := combat.trace.reach(from, way, KINDS[k].radius * 0.7)
			if hit and hit.dist > 0.5:
				combat.fx_call(&"impact", [hit.position, hit.normal, hit.surface, 0, way, hit.node])
	combat.sound(&"grenade_blast", [p])


func add_cloud(p: Vector3, left: float) -> void:
	clouds.append({"p": p, "left": left, "age": SMOKE_S - left, "t": 0.0, "sound": combat.sound(&"smoke", [p])})


func _smoke(dt: float) -> void:
	for i in range(clouds.size() - 1, -1, -1):
		var c := clouds[i]
		c.left -= dt
		c.age += dt
		if c.left < 8.0 and c.sound:         # the pot is empty, the cloud stays
			c.sound.stop()
			c.sound = null
		if c.left <= 0.0:
			clouds.remove_at(i)
			continue
		if c.left < 5.0:                     # the last puffs fade by themselves
			continue
		c.t += dt
		var r := SMOKE_R * minf(1.0, 0.15 + c.age / 5.0)
		while c.t > PUFF_S:
			c.t -= PUFF_S
			var a := randf() * TAU
			var far := sqrt(randf()) * r
			var book := randf() < 0.35         # soft clouds hide, a few curls between them give the form
			var at: Vector3 = c.p + Vector3(cos(a) * far, 0.4 + randf() * minf(2.4, r * 0.6), sin(a) * far)
			combat.fx_call(&"particles", [{"p": at, "v": Vector3(cos(a) * 0.2, 0.14, sin(a) * 0.2), "tile": 17 if book else 0, "color": 0xb4b2aa if book else 0xc6c4bc,
				"alpha": 0.6 if book else 0.95, "size": [0.8, 2.4] if book else [2.6, 5.4], "life": [5.0, 7.5], "drag": 0.7, "spin": 0.2}])
		if randf() < dt * 14.0:
			_puff(c.p + Vector3(0, 0.1, 0), 0.12, 0.9, 1.3, 0.8)
