class_name TurretBody
extends Node3D
## The picture of one turret: its parts in three levels, the turn of the head, the lamp, the recoil, the legs that fold out, the wreck. There are
## no clips: `step` turns the nodes. The place and the state come from the server, so all pages see the same.

const NEAR := 9.0                 ## m: all triangles below it
const MIDDLE := 25.0              ## m: the middle level below it, then two far meshes
const FAR := 220.0
const MARGIN := 1.0
const NAMED := 5.0                ## m: the strip with the name of the owner
const SWEEP := deg_to_rad(60.0)   ## to each side while it looks round …
const SWEEP_S := 8.0              ## s for the way and back …
const REST_S := 0.6               ## … with a rest at each end
const DROOP: Dictionary[StringName, float] = {&"hot": -15.0, &"empty": -25.0, &"off": -12.0, &"building": -20.0}      ## degrees of the muzzle
const PITCH := Vector2(-20.0, 45.0)      ## degrees
const RAISE := 45.0               ## degrees in a second up and down, at least
const KICK := 0.03                ## m
const SHAKE := deg_to_rad(0.4)
const FOLD_S := 3.4               ## s for the legs; the server needs 4
const LEANS := Vector3(0.22, 0.0, -0.32)      ## of the head of a wreck: rad about x, y, z
const SINK := 0.10                ## m that its tube goes down
const ROCK := 0.24                ## rad: the mount after a blow of a boss
const GREEN := Color(0.16, 1.0, 0.25)
const ORANGE := Color(1.0, 0.36, 0.03)

signal clicked(title: String, level: float, rate: float)      ## a sound at its place

var turn := 0.0                   ## of the head in the world, rad
var facing := 0.0                 ## of the tripod
var pitch := 0.0
var speed := 0.0                  ## rad/s of the head now
var level := -1                   ## 0, 1, 2; −1 = not drawn
var lit := 0.0                    ## the lamp, 0..1
var solid: StaticBody3D
var k := 0

var _models: TurretModels
var _head := Node3D.new()
var _axis := Node3D.new()
var _slide := Node3D.new()        ## the gun: it goes back at a shot
var _shown: Array[Array] = [[], [], []]      ## the nodes of each level
var _lamp: MeshInstance3D
var _strip: MeshInstance3D
var _loose: Array[Node3D] = []    ## hub, yaw, lid: instead of the complete meshes
var _legs: Array[Node3D] = []
var _lid: Node3D
var _marks: Dictionary[String, Node3D] = {}      ## the empties: muzzle, case, laser, label
var _raise := 0.0                 ## rad/s of the pitch now
var _kick := 0.0
var _hit := 0.0                   ## the shake after a blow, 1..0
var _folded := 1.0                ## 1 = the legs lie at the tube, 0 = it stands
var _broken := 0.0                ## 0 = it stands, 1 = a wreck
var _open := 0.0                  ## the lid
var _was := &""
var _apart := false
var _glow := Color.BLACK
var _clock := 0.0
var _clicks := 0
var _rock := 0.0                  ## after a blow, 1..0 …
var _push := Vector3.FORWARD      ## … this way
var _weak := 0                    ## the leg that gives way when it breaks
var _side := 0.0                  ## the side of the sweep at the last chirp


func _init(models: TurretModels, kind: int) -> void:
	_models = models
	k = kind
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_head)
	_head.position = TurretModels.HEAD
	_head.add_child(_axis)
	_axis.position = TurretModels.AXIS
	_axis.add_child(_slide)
	solid = StaticBody3D.new()
	solid.collision_layer = Site.LAYER_WORLD
	solid.collision_mask = 0
	solid.set_meta("surface", "metal")
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(0.5, 1.35, 0.5)
	shape.position.y = 0.675
	solid.add_child(shape)
	add_child(solid)
	if models:
		_build()


func _build() -> void:
	var gun: String = "tur_gun_" + TurretModels.GUNS[k]
	for i in 2:
		var by := "_1" if i else ""
		for row: Array in [[self, "tur_base"], [_head, "tur_head"], [_axis, "tur_pitch"], [_slide, gun]]:
			var node := _models.part(row[1] + by)
			node.position = Vector3.ZERO
			row[0].add_child(node)
			_shown[i].append(node)
			if i == 0:
				for role: String in ["muzzle", "case", "laser", "label", "lamp"]:
					var mark := GunModels.part(node, role)
					if mark:
						_marks[role] = mark
	for row: Array in [[self, "far_base"], [_head, "far_" + TurretModels.GUNS[k]]]:
		var node := _models.part(row[1])
		row[0].add_child(node)
		_shown[2].append(node)
	_lamp = _models.lamp()
	_lamp.position = Vector3.ZERO
	_axis.add_child(_lamp)
	for list in _shown:
		for node: Node3D in list:
			node.visible = false
	_lamp.visible = false


# ---------------------------------------------------------------- what the module tells it

## The name of the owner on the box.
func paint(text: String) -> void:
	if _models == null or text.is_empty():
		return
	if _strip == null:
		_strip = _models.strip()
		_marks.label.add_child(_strip)
	var port := SubViewport.new()
	port.size = Vector2i(256, 56)
	port.disable_3d = true
	port.render_target_update_mode = SubViewport.UPDATE_ONCE
	var back := ColorRect.new()
	back.color = Color("cfc6a4")
	back.size = port.size
	port.add_child(back)
	var word := Glyphs.label(text, 40, 800, Color("2b2a22"))
	word.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	word.size = port.size
	word.clip_text = true
	word.rotation = -0.02
	port.add_child(word)
	for old in _strip.get_children():
		old.queue_free()
	_strip.add_child(port)
	(_strip.get_surface_override_material(0) as ShaderMaterial).set_shader_parameter("albedo_map", port.get_texture())


## One round went out: back with the gun, a shake of the head.
func kick() -> void:
	_kick = 1.0


## A blow of a zombie: `way` = away from it, `power` 1 = a boss. The mount rocks over its feet, and when it breaks it falls that way.
func hit(way := Vector3.ZERO, power := 0.45) -> void:
	_hit = 1.0
	way.y = 0.0
	if way.length_squared() < 1e-6:
		return
	_push = way.normalized()
	_rock = maxf(_rock, power)
	var best := -INF
	for i in 3:
		var leg := (Basis(Vector3.UP, facing + i * TAU / 3.0) * Vector3.FORWARD).dot(_push)
		if leg > best and _broken == 0.0:
			best = leg
			_weak = i


## The lid of the box, while somebody fills it.
func open_lid(on: bool) -> void:
	if on != (_open > 0.0):
		clicked.emit("ak_mag_out" if on else "ak_mag_in", 0.7, 0.8)
	_open = 1.0 if on else 0.0


func mark(title: String) -> Transform3D:
	if _marks.has(title):
		return _marks[title].global_transform
	return _axis.global_transform * Transform3D(Basis.IDENTITY, Vector3(0, TurretModels.BORE, -0.6))


func muzzle() -> Vector3:
	return mark("muzzle").origin


## The way of the barrel.
func ahead() -> Vector3:
	return -_axis.global_basis.z


# ---------------------------------------------------------------- each frame

## `target` = the place that it aims at, INF = none; `now` = the time of the server; `eye` = the camera, `zoom` = 1 for its usual field.
func step(delta: float, t: Turret, now: float, target: Vector3, eye: Vector3, zoom := 1.0) -> void:
	_clock += delta
	if _was != t.st:
		_enter(t)
	_turn(delta, t, now, target)
	_folded = move_toward(_folded, 0.0 if t.st != &"building" else 1.0 - 0.96 * clampf(_clock / FOLD_S, 0.0, 1.0), delta * (2.0 if t.st != &"building" else 9.0))
	_broken = move_toward(_broken, 1.0 if t.wreck() else 0.0, delta * (2.6 if t.wreck() else 0.8))
	_kick = move_toward(_kick, 0.0, delta * 9.0)
	_hit = move_toward(_hit, 0.0, delta * 3.0)
	_rock = move_toward(_rock, 0.0, delta * 1.2)      # the word that it broke comes 0.1 to 0.3 s after the blow: it still leans then
	_place()
	_level(eye, zoom)
	if level >= 0:
		_shine(t)
	if level >= 0 and _apart:
		_pose_parts(delta)


func _enter(t: Turret) -> void:
	var first := _was == &""
	_was = t.st
	_clock = 0.0
	_clicks = 0
	if first:
		facing = t.yaw
		turn = t.aim
		_folded = 1.0 if t.st == &"building" else 0.0
		_broken = 1.0 if t.wreck() else 0.0
		pitch = deg_to_rad(DROOP.get(t.st, 0.0))
	solid.collision_layer = 0 if t.wreck() else Site.LAYER_WORLD


## The way of the head while nothing is there: the same for all pages at one time of the server.
static func sweep(t: Turret, now: float) -> float:
	var most := minf(SWEEP, deg_to_rad(float(t.kind.arc) / 2.0))
	var s := fposmod(now + t.id * 1.7, SWEEP_S) / SWEEP_S * 2.0      ## 0..1 there, 1..2 back
	var part := clampf((fmod(s, 1.0) * SWEEP_S / 2.0 - REST_S / 2.0) / (SWEEP_S / 2.0 - REST_S), 0.0, 1.0)
	part = smoothstep(0.0, 1.0, part) * 2.0 - 1.0
	return t.yaw + most * (part if s < 1.0 else -part)


func _turn(delta: float, t: Turret, now: float, target: Vector3) -> void:
	var most := deg_to_rad(float(t.kind.turn))
	var to := turn
	var up := deg_to_rad(DROOP.get(t.st, 0.0))
	if t.st == &"scan":
		to = sweep(t, now) if t.mode != "off" else t.yaw
		if target.is_finite():
			var way := target - (position + TurretModels.HEAD + TurretModels.AXIS)
			to = atan2(-way.x, -way.z)
			up = atan2(way.y - TurretModels.BORE, Vector2(way.x, way.z).length())
		else:
			var side := signf(wrapf(to - t.yaw, -PI, PI))
			if side != _side and absf(speed) < 0.2 and absf(wrapf(to - t.yaw, -PI, PI)) > 0.3:
				_side = side
				clicked.emit("tur_chirp", 1.0, 1.0)
	elif t.st == &"empty":      # it waits in its middle, the same on each page
		to = t.yaw
	up = clampf(up, deg_to_rad(PITCH.x - 5.0), deg_to_rad(PITCH.y))
	if t.st == &"building":
		speed = 0.0
		turn = t.yaw
		facing = t.yaw
	elif t.wreck() or t.st == &"off":
		speed = move_toward(speed, 0.0, most * 3.0 * delta)
	else:
		# a start and a stop: the motor goes a little too far and comes back
		var want := clampf(wrapf(to - turn, -PI, PI) * 9.0, -most, most)
		speed = move_toward(speed, want, most * 5.0 * delta)
	turn = wrapf(turn + speed * delta, -PI, PI)
	var raise := maxf(deg_to_rad(RAISE), most * 0.6)
	_raise = move_toward(_raise, clampf((up - pitch) * 9.0, -raise, raise), raise * 6.0 * delta)
	pitch += _raise * delta


func _place() -> void:
	var tremble := (_kick * SHAKE + _hit * 0.02) * sin(_clock * 90.0)
	var by := _broken * _broken
	# the whole of a wreck leans over its bent leg; what stands is upright
	var weak := Basis(Vector3.UP, _weak * TAU / 3.0)
	basis = Basis(Vector3.UP, facing) * weak * Basis(Vector3.RIGHT, -0.34 * by) * Basis(Vector3.BACK, 0.12 * by) * weak.transposed()
	if _rock > 0.0:                   # over at once, back slowly, and once past the middle
		basis = Basis(Vector3.UP.cross(_push).normalized(), ROCK * _rock * cos((1.0 - _rock) * 3.4) * (1.0 - _broken)) * basis
	_head.position.y = TurretModels.HEAD.y - SINK * by + 0.02 * sin(_clock * 8.0) * _folded
	_head.rotation = Vector3(tremble * 0.6, turn - facing + tremble, 0)
	_axis.rotation.x = pitch + (_kick * SHAKE) * sin(_clock * 70.0)
	_slide.position.z = KICK * _kick * _kick
	if _broken > 0.0:
		_head.rotation += LEANS * by
		_axis.rotation.x = lerpf(_axis.rotation.x, -0.62, by)


## A camera that sees less sees it larger.
func _level(eye: Vector3, zoom: float) -> void:
	var d := global_position.distance_to(eye) * zoom
	var want := -1
	var borders := [NEAR, MIDDLE, FAR]
	for i in 3:
		if d < borders[i] + (MARGIN if level == i else 0.0):
			want = i
			break
	var apart := _models != null and want >= 0 and want < 2 and (_folded > 0.02 or _broken > 0.0 or _open > 0.0 or _lid != null and _lid.rotation.z > 0.01)
	if _strip:
		_strip.visible = d < NAMED
	if want == level and apart == _apart:
		return
	level = want
	_apart = apart
	if _models == null:
		return
	if apart and _loose.is_empty():
		_make_loose()
	for i in 3:
		for node: Node3D in _shown[i]:
			node.visible = i == level
	_lamp.visible = level == 0 or level == 1
	for node in _loose + _legs:
		node.visible = apart
	if apart:                         # the legs and the box alone, the rest as before
		_shown[level][0].visible = false
		_shown[level][1].visible = false


func _make_loose() -> void:
	var hub := _models.part("tur_hub")
	add_child(hub)
	var yaw := _models.part("tur_yaw")
	yaw.position = Vector3.ZERO
	_head.add_child(yaw)
	_lid = _models.part("tur_lid")
	_head.add_child(_lid)
	_loose.assign([hub, yaw, _lid])
	for i in 3:
		var holder := Node3D.new()
		holder.rotation.y = i * TAU / 3.0
		add_child(holder)
		var leg := _models.part("tur_leg")
		holder.add_child(leg)
		_legs.append(leg)


func _pose_parts(delta: float) -> void:
	_lid.rotation.z = lerpf(_lid.rotation.z, 2.0 * _open, 1.0 - exp(-9.0 * delta))
	var low := 0.0
	for i in 3:
		# one after the other: at the tube, then out
		var part := clampf(_folded * 1.6 - 0.3 * i, 0.0, 1.0)
		part = part * part * (3.0 - 2.0 * part)
		_legs[i].rotation = Vector3(-0.52 * part, 0, 0)
		low = maxf(low, part)
	if _was == &"building":
		var n := 1 + int(_clock / FOLD_S * 5.0)
		if n > _clicks and n < 6:
			_clicks = n
			clicked.emit(["bipod", "bipod", "bipod", "kpvt_cover", "ar_bolt"][n - 1], 0.9, [0.8, 0.86, 0.92, 1.1, 0.8][n - 1])
	if _broken > 0.0:                 # a leg gave way: the tube falls toward it
		var by := _broken * _broken * (1.0 + 0.12 * sin(_broken * 9.0) * (1.0 - _broken))
		_legs[_weak].rotation = Vector3(0.62 * by, 0.0, 0.3 * by)
		for node: Node3D in [_loose[0]] + _legs.map(func(n: Node3D) -> Node3D: return n.get_parent()):
			node.position.y = -SINK * by


## The lamp: each state has its own rhythm, for those who do not see the colours well.
func _shine(t: Turret) -> void:
	var s := Time.get_ticks_msec() / 1000.0
	var on := 0.0
	var color := GREEN
	match t.st:
		&"scan":
			if t.target or t.aims:
				on = 1.0
			elif TurretWarn.hunts(t):        # three short ones: it fires at strangers too
				var beat := fmod(s, 2.0)
				on = float(beat < 0.6 and fmod(beat, 0.24) < 0.12)
			elif t.mode == "zombies":
				on = float(fmod(s, 2.0) < 0.35)
		&"hot":
			color = ORANGE
			on = float(fmod(s, 0.25) < 0.125)
		&"empty":
			color = ORANGE
			var part := fmod(s, 1.8)
			on = float(part < 0.14 or part > 0.28 and part < 0.42)
	lit = on
	var glow := color * on
	if glow == _glow or _lamp == null:
		return
	_glow = glow
	var glass := _lamp.get_surface_override_material(0) as ShaderMaterial
	glass.set_shader_parameter("albedo", Color(color.r * 0.3, color.g * 0.3, color.b * 0.3) if on else Color(0.16, 0.16, 0.15))
	glass.set_shader_parameter("glow", Vector3(glow.r, glow.g, glow.b) * 6.0)
