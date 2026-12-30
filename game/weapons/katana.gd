class_name Katana
extends Node3D
## The katana of the own player (#259). Hold fire and draw a line with the mouse, let go, and the blade goes along it: the plane through
## the eye and the line. This page finds what the edge meets, the server has the effort, the damage and the order. `horde.slice` divides the
## dead at the same plane.

const HEAVY := 0.38                ## s of a held button …
const LONGEST := 1.2               ## … and then it goes by itself
const LISTEN := 0.1                ## s: the last way of the mouse that counts, and the slow start of the camera
const LEAST := 12.0                ## px
const SLOW := 0.2                  ## of the usual turn of the view in the first LISTEN s
const WALK := 0.75
const FULL := 100.0
const REST_S := 0.6
const REST := 30.0
const BLOCK := 0.30
const BLOCK_READY := 0.45
const BLOCK_COST := 20.0
const BLOODY := 12.0               ## s that the blade is wet
const RAYS := 17                   ## over the sweep
const DRAWN := 1.05                ## rad: the arc of the picture before and after the part that cuts
const THROUGH := 0.55
const BEFORE := 0.85               ## the part of the sweep that is over when the page tells the server: no body parts before the edge was there
const TRAIL := 26
## s from the release to the first contact, the length of the sweep, to the next cut; half of the sweep (rad), reach (m), damage in order, stop of the hands (s).
const CUTS: Array[Dictionary] = [
	{"contact": 0.09, "sweep": 0.08, "ready": 0.43, "half": 0.654, "reach": 1.8, "dmg": [85, 65], "wood": 60.0, "effort": 18.0, "stop": 0.030},
	{"contact": 0.16, "sweep": 0.12, "ready": 0.76, "half": 0.96, "reach": 2.05, "dmg": [180, 145, 110, 80], "wood": 150.0, "effort": 36.0, "stop": 0.055}]

var combat: Combat
var hands: KatanaView
var phase := "idle"                ## idle, charge, sweep, back, block
var angle := 0.0                   ## of the line: 0 = to the right, a quarter = up
var effort := FULL
var _spent := -9.0                 ## when it went down
var _now := 0.0
var _t := 0.0                      ## s of the phase
var _held := false
var _mouse: Array[Array] = []      ## [s, way]
var _drawn := false                ## the mouse gave a direction
var _next_side := 0.0
var _n := 0
var _cut := {}                     ## the stroke on its way: {rule, o, d, a, right, up, n, done}
var _stop := 0.0
var _ready_at := 0.0
var _block_at := -9.0
var _wet := 0.0
var _drip := 0.0
var _marks: Array[float] = []      ## s: the strokes beside the dot, one for each body
var _page: Control
var _arc := MeshInstance3D.new()


func _init(weapons: Combat) -> void:
	combat = weapons
	name = "Katana"


func _ready() -> void:
	_n = int(Time.get_unix_time_from_system()) % 1000000 * 100      # a page that joins again goes on counting
	hands = KatanaView.new(combat.hands, combat._throw_data)
	_page = Control.new()
	_page.set_anchors_preset(Control.PRESET_FULL_RECT)
	_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page.draw.connect(_draw_page)
	var layer := CanvasLayer.new()
	layer.layer = 13
	add_child(layer)
	layer.add_child(_page)
	_arc.mesh = ImmediateMesh.new()
	_arc.top_level = true
	_arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_arc.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_arc.layers = GunModels.LAYER_OWN
	_arc.custom_aabb = AABB(Vector3.ONE * -16384.0, Vector3.ONE * 32768.0)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_fog = true
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	_arc.material_override = m
	add_child(_arc)


func holds() -> bool:
	return combat.alive and Arsenal.is_blade(combat.current)


## The factor of the turn of the view.
func slow() -> float:
	return SLOW if phase == "charge" and _t < LISTEN else 1.0


func walk() -> float:
	return WALK if phase == "charge" else 1.0


func left() -> float:
	return minf(FULL, effort + maxf(0.0, _now - _spent - REST_S) * REST)


func _spend(much: float) -> void:
	effort = maxf(0.0, left() - much)
	_spent = _now


# ---------------------------------------------------------------- the input

func press(down: bool) -> void:
	_held = down
	if down:
		_begin()
	elif phase == "charge":
		_release()


func _may() -> bool:
	return holds() and combat._is_active() and not combat.page_open and not combat.wheel.open and not combat.throw_view.active and combat.lent == null and combat.seat().is_empty() \
		and not true in combat._on_the_way().values() and combat.world.player._vault.is_empty() and not combat.world.player.on_ladder and not combat.world.player.swims


func _begin() -> void:
	if not _may() or phase in ["charge", "sweep", "block"] or _now < _ready_at:
		return
	_go("charge")
	_mouse.clear()
	_drawn = false
	angle = _next_side
	combat.sound(&"play", ["cloth", null, 0.5])


func moved(by: Vector2) -> void:
	if phase == "charge":
		_mouse.append([_now, by])


func block() -> void:
	if not _may() or phase in ["sweep", "block"] or _now < _block_at + BLOCK_READY or left() < 1.0:
		return
	_block_at = _now
	_go("block")
	combat.tell({"t": "block"})
	combat.sound(&"play", ["cloth", null, 0.6, 0.0, null, 1.2])


## Death, a seat, another gun, a lost mouse: nothing goes on by itself.
func cancel() -> void:
	_held = false
	_cut = {}
	_stop = 0.0
	if phase != "idle":
		_go("idle")


func _go(next: String) -> void:
	phase = next
	_t = 0.0


## The way of the mouse in the last LISTEN s; it stays when the hand stops.
func _aim_line() -> void:
	while _mouse and _mouse[0][0] < _now - LISTEN:
		_mouse.pop_front()
	var way := Vector2.ZERO
	for m in _mouse:
		way += m[1]
	if way.length() >= LEAST:
		angle = atan2(-way.y, way.x)
		_drawn = true


func _release() -> void:
	var heavy := _t >= HEAVY
	var rule := CUTS[int(heavy)]
	if left() + 0.5 < rule.effort:        # no strength: the arms sink
		_go("back")
		_ready_at = _now + 0.3
		combat.sound(&"play", ["amb_breath", null, 0.5])
		return
	if not _drawn:                        # clicks go to and fro
		_next_side = PI if _next_side == 0.0 else 0.0
	_spend(rule.effort)
	_ready_at = _now + float(rule.ready)
	_n += 1
	var eye := combat.view
	var d := -eye.basis.z.normalized()
	_cut = {"rule": rule, "heavy": heavy, "o": eye.origin, "d": d, "a": angle, "plane": plane_of(eye.origin, d, angle), "way": way_of(d, angle), "done": false, "gone": 0, "n": _n}
	combat.tell({"t": "slash", "n": _n, "held": snappedf(_t, 0.01), "o": Combat.point(eye.origin), "d": Combat.unit(d), "a": snappedf(angle, 0.001)})
	_go("sweep")
	combat.sound(&"play", ["z_swing", null, 1.0 if heavy else 0.7, maxf(0.0, float(rule.contact) - 0.09), null, 0.8 if heavy else 1.15])


# ---------------------------------------------------------------- the plane

## The same rule as `plane` in src/game/blade.rs. The way of the blade on the screen, in the world.
static func way_of(d: Vector3, a: float) -> Vector3:
	var flat := maxf(Vector2(d.x, d.z).length(), 1e-3)
	var right := Vector3(-d.z / flat, 0, d.x / flat)
	var up := Vector3(-d.x * d.y / flat, flat, -d.z * d.y / flat)
	return right * cos(a) + up * sin(a)


static func plane_of(o: Vector3, d: Vector3, a: float) -> Plane:
	return Plane(d.cross(way_of(d, a)).normalized(), o)


# ---------------------------------------------------------------- the frame

func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	_now += dt
	_wet = maxf(0.0, _wet - dt)
	for i in range(_marks.size() - 1, -1, -1):
		_marks[i] -= dt
	if _marks and _marks[-1] <= 0.0:
		_marks.clear()
	if phase != "idle" and not _may() and phase != "back":
		cancel()
	if _stop > 0.0:
		_stop -= dt                       # the hands feel the bone; the world goes on
	else:
		_t += dt
	match phase:
		"charge":
			_aim_line()
			if _t >= LONGEST:
				_release()
		"sweep":
			var rule: Dictionary = _cut.rule
			var over := _over()
			if over > 0.0 and not _cut.has("met"):
				_cut.met = sweep(_cut.o, _cut.d, _cut.a, rule)
				_cut.met.z.resize(mini(_cut.met.z.size(), rule.dmg.size()))
			while _cut.has("met") and _cut.gone < _cut.met.z.size() and over >= _cut.met.z[_cut.gone][4]:
				_gash(_cut.met.z[_cut.gone], _cut.gone)
				_cut.gone += 1
			if not _cut.done and _t >= rule.contact:
				_cut.done = true
				_meet()
			if over >= 1.0:
				_go("back")
		"back":
			if _now >= _ready_at:
				_go("idle")
				if _held:
					_begin()
		"block":
			if _t >= BLOCK:
				_ready_at = _block_at + BLOCK_READY
				_go("back")
	_draw_arc()
	_page.queue_redraw()


## The part of the sweep that is over.
func _over() -> float:
	var rule: Dictionary = _cut.rule
	return (_t - rule.contact) / rule.sweep + BEFORE


## After FirstPerson.update, while the hands are free for it.
func show_hands(dt: float) -> void:
	var rule: Dictionary = _cut.get("rule", CUTS[int(_t >= HEAVY)])
	var k := 0.0
	match phase:
		"charge":
			k = _t / HEAVY
		"sweep":
			k = clampf(_over(), 0.0, 1.0)
		"back":
			k = clampf(1.0 - (_ready_at - _now) / 0.3, 0.0, 1.0)
		"block":
			k = _t / BLOCK
	hands.show_blade(phase, _cut.a if phase in ["sweep", "back"] and _cut else angle, k, rule.half, 0.0 if _stop > 0.0 else dt)
	var gore := GunModels.part(combat.hands.gun, "blood") if combat.hands.gun else null
	if gore:
		gore.visible = _wet > 0.0 and not Options.opts.lessGore
	_drip -= dt
	if gore and gore.visible and _wet > BLOODY - 5.0 and _drip <= 0.0:
		_drip = randf_range(0.12, 0.4)
		combat.fx_call(&"particles", [{"n": 1, "p": combat.view * hands.along(KatanaView.LONG * randf_range(0.8, 1.0)), "v": Vector3.ZERO, "tile": ZombieEffects.Tile.DROP, "color": 0x4a0707, "size": 0.006, "life": 0.7, "gravity": 1.0, "stretch": 0.02}])


# ---------------------------------------------------------------- the contact

## What the edge meets, from the beginning of the sweep to its end: {z: [[id, part, at, how far, the part of the sweep]], wall: {}, tree: []}.
func sweep(o: Vector3, d: Vector3, a: float, rule: Dictionary) -> Dictionary:
	var way := way_of(d, a)
	var zombies := combat.world.module(&"zombies")
	var out := {"z": [], "wall": {}, "tree": []}
	var seen := {}
	for i in RAYS:
		var turn := lerpf(-rule.half, rule.half, i / float(RAYS - 1))
		var ray := (d * cos(turn) + way * sin(turn)).normalized()
		var hit := combat.trace.reach(o, ray, rule.reach)
		var far: float = hit.dist if hit else rule.reach
		var plants := combat.world.module(&"plants")
		if plants and out.tree.is_empty():
			var trunk: Array = plants.trees.through(o, o + ray * far)
			if trunk:
				far = minf(far, trunk[0].s)
				out.tree = [ray, far]
		if zombies:
			for id: int in zombies.all:
				var z: Zombie = zombies.all[id]
				if z.body == null or z.draw.distance_squared_to(o) > 16.0:
					continue
				var h := z.body.raycast(o, ray, far)
				if h.is_empty():
					continue
				for p in z.body.parts:                 # an arm before the chest does not stop the edge
					if _worth(p.part) > _worth(h.part) and not z.body.gone(p.part):
						var ends := z.body.capsule(p)
						var s := Actor.ray_capsule(o, ray, ends[0], ends[1], p.r)
						if s >= 0.0 and s <= far:
							h = {"part": p.part, "position": o + ray * s, "dist": s}
				if not seen.has(id):
					seen[id] = [id, h.part, h.position, h.dist, inverse_lerp(-rule.half - DRAWN, rule.half + THROUGH, turn)]
					out.z.append(seen[id])
				elif _worth(h.part) > _worth(seen[id][1]):
					seen[id][1] = h.part
					seen[id][2] = h.position
		if far < rule.reach * 0.92:
			out.wall = hit if hit else out.wall
			if absf(turn) < 0.35 or far < 0.8:        # stone, glass or a trunk stops the blade there
				break
	return out


## The part that counts when the edge goes through several: the head, then the body.
static func _worth(part: String) -> int:
	return 3 if part == "head" else 2 if part in ["chest", "pelvis"] else 1


## The edge is at the body `h` of `sweep`, the number `k` of this stroke.
func _gash(h: Array, k: int) -> void:
	combat.world.module(&"zombies").blade(h[0], h[1], h[2], _cut.plane, _cut.way)
	_marks.append(0.5)
	_wet = BLOODY
	combat.sound(&"play", ["z_limb", h[2], 0.8])
	if k:
		return
	_stop = _cut.rule.stop
	combat.sound(&"play", ["z_claw", h[2], 0.9, 0.0, null, 0.9])
	combat.sound(&"impact", ["flesh", h[2]])
	_kick(1.0 if _cut.heavy else 0.55)
	if not Options.opts.lessGore:
		var hud := combat.world.module(&"hud")
		if hud:
			hud.blood(22.0 if _cut.heavy else 10.0)


func _meet() -> void:
	var rule: Dictionary = _cut.rule
	var o: Vector3 = _cut.o
	var d: Vector3 = _cut.d
	var met: Dictionary = _cut.met
	var zombies := combat.world.module(&"zombies")
	var list: Array = met.z
	var ev := {"t": "cut", "n": _cut.n, "z": list.map(func(h: Array) -> Array: return [h[0], ZombieKinds.wire(h[1])])}
	if zombies and zombies.slice_dead(o, d, _cut.plane, _cut.way, rule) and list.is_empty():
		_stop = rule.stop * 0.6
		_wet = BLOODY
	if list.is_empty():
		_wood(met, rule, ev)
	combat.tell(ev)


## A trunk, a fence, a wall.
func _wood(met: Dictionary, rule: Dictionary, ev: Dictionary) -> void:
	var o: Vector3 = _cut.o
	if met.tree:
		ev.tr = combat.world.module(&"plants").shot(o, o + met.tree[0] * (met.tree[1] + 0.4), rule.wood).tr.slice(0, 1)
		_stop = rule.stop
		_kick(0.8)
		return
	var hit: Dictionary = met.wall
	if hit and hit.get("body") and hit.body.has_meta("log"):      # a trunk that lies
		ev.tr = [[hit.body.get_meta("log"), 1, 5]]
		_stop = rule.stop
		_kick(0.8)
		return
	if hit.is_empty():
		return
	var territory := combat.world.module(&"territory")
	var strength: float = territory.thing_strength(hit.thing) if territory and hit.get("thing", -1) >= 0 else 0.0
	if strength > 0.0:
		ev.th = [[hit.thing, strength]]
	combat.fx_call(&"impact", [hit.position, hit.normal, hit.surface, Arsenal.KATANA, _cut.d, hit.node])
	combat.sound(&"play", ["hit_metal" if hit.surface in ["metal", "steel"] else "hit_wood" if hit.surface == "wood" else "hit_wall", hit.position, 1.0, 0.0, null, 1.25])
	_stop = rule.stop
	_kick(0.7)


## The view goes a little with the blade, and comes back.
func _kick(k: float) -> void:
	if combat.world.module(&"destruction") and combat.world.module(&"destruction").has_method("quake"):
		combat.world.module(&"destruction").quake(combat.view.origin, 0.10 * k)


# ---------------------------------------------------------------- the server

func take(ev: Dictionary) -> void:
	match ev.t:
		"welcome":
			effort = FULL
			cancel()
		"blade":
			if int(ev.n) == _n:
				effort = float(ev.e)
				_spent = _now
				if not ev.z and int(ev.dead) == 0:
					return
				if int(ev.dead) > 1:
					combat.sound(&"play", ["ui_kill"])
		"parry":
			var own := int(ev.id) == combat.my_id()
			var zombies := combat.world.module(&"zombies")
			var at: Vector3 = combat.view * Vector3(0, -0.05, -0.5) if own else zombies.near_hand(int(ev.z)) if zombies else Vector3.INF
			if own:
				effort = float(ev.e)
				_spent = _now
				_stop = 0.05
				_kick(0.8)
			if at.is_finite():
				combat.sound(&"play", ["hit_metal", null if own else at, 1.0, 0.0, null, 1.4])
				combat.fx_call(&"particles", [{"n": 14, "p": at, "dir": Vector3.UP, "cone": 1.3, "speed": [1.0, 4.0], "tile": ZombieEffects.Tile.SPARK, "color": 0xffc070, "size": 0.006, "life": 0.35, "gravity": 1.0, "stretch": 0.05}])
			if ev.fresh and zombies:
				zombies.thrown_back(int(ev.z))


# ---------------------------------------------------------------- the picture

## The bright trail of the edge: the plane of the stroke, as far as the blade went.
func _draw_arc() -> void:
	var mesh: ImmediateMesh = _arc.mesh
	mesh.clear_surfaces()
	if _cut.is_empty() or not phase in ["sweep", "back"] or not holds():
		return
	var rule: Dictionary = _cut.rule
	var head := _over() if phase == "sweep" else 1.0 + _t / float(rule.sweep)
	var fade := clampf(1.0 - (head - 1.0) / 0.9, 0.0, 1.0)
	if head <= 0.0 or fade <= 0.0:
		return
	var view := combat.view * combat.hands.transform
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in TRAIL + 1:
		var k := i / float(TRAIL)
		var at := lerpf(maxf(0.0, head - 0.75), minf(1.0, head), k)
		var pose := KatanaView.on_way(_cut.a, lerpf(-rule.half - DRAWN, rule.half + THROUGH, at))
		var light := k * k * fade * (0.55 if _cut.heavy else 0.36)
		mesh.surface_set_color(Color(0.86, 0.93, 1.0, light))
		mesh.surface_add_vertex(view * (pose * Vector3(0, KatanaView.LONG, 0.0)))
		mesh.surface_set_color(Color(0.60, 0.75, 1.0, 0.0))
		mesh.surface_add_vertex(view * (pose * Vector3(0, KatanaView.LONG * 0.42, 0.0)))
	mesh.surface_end()


## The line through the dot, the strength under it, and a stroke for each body of the last cut.
func _draw_page() -> void:
	if not holds():
		return
	var c := _page.size / 2.0
	if phase == "charge":
		var heavy := _t >= HEAVY
		var way := Vector2(cos(angle), -sin(angle))
		var long := lerpf(46.0, 120.0, clampf(_t / HEAVY, 0.0, 1.0))
		var color := Color(1.0, 0.80, 0.33, 0.95) if heavy else Color(1, 1, 1, 0.8)
		for side: float in [-1.0, 1.0]:
			_page.draw_line(c + way * 12.0 * side, c + way * long * side, Color(0, 0, 0, 0.45), 5.0, true)
			_page.draw_line(c + way * 12.0 * side, c + way * long * side, color, 3.0 if heavy else 2.0, true)
		_page.draw_line(c + way * long, c + way * (long - 11.0) + way.orthogonal() * 7.0, color, 2.5, true)
		_page.draw_line(c + way * long, c + way * (long - 11.0) - way.orthogonal() * 7.0, color, 2.5, true)
	var e := left() / FULL
	if e < 0.995:
		_page.draw_arc(c, 40.0, PI * 0.25, PI * 0.75, 24, Color(0, 0, 0, 0.4), 6.0, true)
		_page.draw_arc(c, 40.0, PI * 0.75 - PI * 0.5 * e, PI * 0.75, 24, Color(1, 0.35, 0.24, 0.95) if left() < CUTS[0].effort else Color(0.95, 0.92, 0.85, 0.9), 3.5, true)
	for i in _marks.size():
		var at := c + Vector2(34.0 + 11.0 * i, -26.0)
		var a := clampf(_marks[i] / 0.25, 0.0, 1.0)
		_page.draw_line(at + Vector2(-4, 8), at + Vector2(4, -8), Color(0, 0, 0, 0.5 * a), 6.0, true)
		_page.draw_line(at + Vector2(-4, 8), at + Vector2(4, -8), Color(1.0, 0.28, 0.2, a), 3.0, true)
