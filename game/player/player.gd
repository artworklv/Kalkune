class_name Player
extends CharacterBody3D
## The own player: the movement numbers of the old game (main.js `controls`, `step`). `position` = the feet.

const GRAVITY := 20.0
const RADIUS := 0.3
const STAND_H := 1.75
const CROUCH_H := 0.88
const PRONE_H := 0.62
const EYE_DROP := 0.12
const PRONE_EYE := 0.42
const EYE_SPEED := 5.0
const JUMP := 5.2
const CLIMB := 1.8
const TOP_BAND := 0.85
const STEP_UP := 0.32
const REACH := 2.4
const LOWEST := -60.0        ## m: the Daugava is near −27
# deep water: he swims where it is deeper than SWIM_IN over his feet (until SWIM_OUT); without a key he rises and floats
# with FLOAT m of water over the feet
const SWIM_IN := 1.35
const SWIM_OUT := 1.2
const FLOAT := 1.42
const SWIM := 5.0
const SWIM_FAST := 7.0
const SWIM_DAMP := 3.0
const AIR := 20.0            ## s under water, as on the server (it does the damage)
const AIR_BACK := 4.0        ## how much faster the air comes back
const PRONE_WATER := 0.25    ## m: nobody lies down in deeper water
const WADE_SLOW := 0.55      ## the part of the speed that deep water takes
const WADE_FULL := 0.6       ## m
# the look round a corner: the body stays behind the wall, only the head and the gun go aside
const PEEK_SIDE := 0.45      ## m
const PEEK_DROP := 0.07
const PEEK_ROLL := 0.21      ## rad
const PEEK_HEAD := 0.16      ## m: the radius of the head
const PEEK_STEPS := 6
# out of a window: over the sill and through the opening, on a fixed curve without collision
const VAULT_THROUGH := 0.2   ## s from the glass to the place behind it
const VAULT_NEAR := 0.35     ## m from the glass to the axis of the player when his shoulder meets it
const VAULT_OVER := 0.04     ## m: the feet pass this high over the sill
const VAULT_SPEED := 3.0     ## m/s behind the window
const VAULT_RUN := 4.5
const VAULT_LIFT := 1.2
# over a low fence: one hand on its top, down to the ground behind it, on a curve without collision
const RUNS := 3.6            ## m/s: faster than a walk
const FENCE_S := 0.52        ## s over 0.8 m …
const FENCE_MORE := 0.14     ## … and the time more at 1.35 m
const FENCE_TOP := Vector2(0.42, 0.62)      ## the part of the time when he is over the fence: early from near, late from far
const FENCE_OUT := 2.0       ## m/s behind it from a stand; from a run his own speed
const FENCE_FALL := 0.5      ## m under his start: deeper he falls
const FENCE_NEAR := 0.95     ## m: from farther away he first runs on
const FENCE_DIP := 0.18      ## m: the head stays low over the fence
const FENCE_TILT := Vector3(-0.1, 0.07, 0.1)      ## rad: the view down, its roll to the hand; m: the body swings away from the hand
# the gun on a window sill: he stands at the sill and turns only so far as the gun turns there
const MOUNT_EYE := 0.4       ## m: the eye over the sill
const MOUNT_YAW := 0.87
const MOUNT_DOWN := -0.8
const MOUNT_UP := 0.45
const MOUNT_STEP := 0.5      ## s: the step to the sill
const MOUNT_LEAN := 0.15     ## m: the eye before the glass
const LEAN_MOST := 0.6
# a spectator flies through the walls
const FLY := 8.0
const FLY_FAST := 20.0
const FLY_BOX := AABB(Vector3(-4000, -40, -2000), Vector3(6800, 340, 4900))

var site: Site
var world: World             ## null in a test of the movement alone
var ladders: Array[Dictionary] = []
var yaw := 0.0
var pitch := 0.0
var crouched := false
var prone := false
var on_ladder := false
var active := false
## Who takes the mouse now (the world map): the view stands while this is not empty.
var blind: Dictionary[StringName, bool] = {}
var on_floor := false
var flies := false           ## a spectator
var peek := 0.0              ## round a corner: −1 = left .. 1 = right
var swims := false
var under := false           ## the head is under water
var air := AIR               ## s
var mounted := false         ## the gun lies on a sill …
var sill := NAN              ## … this high above the feet
var window := {}             ## the window or the sandbag wall before him (`Ledge.at`), {} = none
var punch := Vector2.ZERO    ## the view after a hit (yaw, pitch), only visual
var seat: Object             ## who moves him and his view in place of this script: the module `vehicles` in a seat (seats.gd)
const LOOK_EVERY := 0.1     ## s between two looks for a window, a wall or a fence before him
var _look_in := 0.0
## The keys, so that a test can press them without a keyboard.
var keys: Dictionary[StringName, bool] = {}

var _eye := STAND_H - EYE_DROP
var _spent: Array[StringName] = []      ## keys whose press did something else: they count again after their release
var _lies := 0.0             ## 0 = upright .. 1 = he lies: the limits of the view close in
var _stay_down := false      ## the option crouchToggle: he stays down until the next press
var _air := 0.0
var _vault := {}
var _tilt := Vector3.ZERO    ## of the view at a fence: pitch, roll (rad), to the right (m)
var _mount := {}
var _lean := Vector3.ZERO
var _head := SphereShape3D.new()
var _bubbles := 0.0
var _dived := 0.0            ## s under water without a breath
var _capsule := CapsuleShape3D.new()
var _shape := CollisionShape3D.new()

@onready var camera: Camera3D = $Camera


func _ready() -> void:
	_capsule.radius = RADIUS
	_shape.shape = _capsule
	add_child(_shape)
	collision_layer = 0
	collision_mask = Site.LAYER_WORLD | Site.LAYER_DOORS | Site.LAYER_PANES
	_head.radius = PEEK_HEAD
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	floor_max_angle = acos(0.35)
	floor_snap_length = STEP_UP
	safe_margin = 0.01
	_set_height(STAND_H)


func place(feet: Vector3, turn: float) -> void:
	position = feet
	velocity = Vector3.ZERO
	yaw = turn


## He lives again, upright, at this place.
func revive(feet: Vector3, turn: float) -> void:
	_vault = {}
	_end_mount()
	prone = false
	_stay_down = false
	_lies = 0.0
	crouched = false
	_set_height(STAND_H)
	_eye = STAND_H - EYE_DROP
	air = AIR
	punch = Vector2.ZERO
	pitch = 0.0
	place(feet, turn)
	reset_physics_interpolation()
	active = true


## Into a seat: no lying, no window, no gun on a sill.
func leave_stance() -> void:
	_stay_down = false
	_lies = 0.0
	_vault = {}
	_end_mount()
	prone = false
	peek = 0.0
	swims = false


## Nothing meets him while he sits in a vehicle.
func set_solid(on: bool) -> void:
	_shape.disabled = not on


func crouch_now() -> void:
	crouched = true
	_set_height(CROUCH_H)


## Out of a seat: upright where there is room.
func stand_up() -> void:
	_set_height(CROUCH_H)
	crouched = true
	if _free(STAND_H):
		crouched = false
		_set_height(STAND_H)
	_eye = _capsule.height - EYE_DROP


func forward() -> Vector3:
	return Vector3(-sin(yaw), 0, -cos(yaw))


func look(d_yaw: float, d_pitch: float) -> void:
	if seat:
		seat.look(d_yaw, d_pitch)
		return
	yaw = wrapf(yaw + d_yaw, -PI, PI)
	pitch = clampf(pitch + d_pitch, lerpf(-1.5, -0.35, _lies), lerpf(1.5, 0.6, _lies))
	if _mount:
		yaw = _mount.yaw + clampf(wrapf(yaw - _mount.yaw, -PI, PI), -_turns(), _turns())
		pitch = clampf(pitch, MOUNT_DOWN, MOUNT_UP)


## How far the gun turns on what it lies on.
func _turns() -> float:
	return _mount.window.get("turn", MOUNT_YAW)


func toggle_prone() -> void:
	if prone:
		_rise()
	elif on_floor and not flies and _depth() < PRONE_WATER:
		_end_mount()
		prone = true
		crouched = false
		_set_height(PRONE_H)


## The key to get up: it says why he stays down.
func _rise() -> void:
	var hud := world.module(&"hud") if world else null
	if not get_up() and hud:
		hud.note([{"icon": "stand", "cls": "ban"}], I18n.text("hud.noRoom"))


func get_up() -> bool:
	for h: float in [STAND_H, CROUCH_H]:
		if _free(h):
			prone = false
			crouched = h == CROUCH_H
			_set_height(h)
			return true
	return false


## He stands or lies on his own feet: not in a seat, in the air behind a car, in a window.
func on_foot() -> bool:
	return seat == null and _vault.is_empty()


## He can use doors and things: not a spectator, not a dead player.
func can_act() -> bool:
	var net := world.module(&"net") if world else null
	return active and not flies and (net == null or net.mode != "play" or net.alive)


## The door in front of the eye, or −1.
func aimed_door() -> int:
	if seat or not can_act():
		return -1
	var eye := camera.global_position
	var hit := world.touch(eye, eye - camera.global_basis.z * REACH)
	return hit.door if hit else -1


func _unhandled_input(event: InputEvent) -> void:
	for action in _spent.duplicate():
		if event.is_action_released(action):
			_spent.erase(action)
	if not active:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and blind.is_empty():
		if not _of_weapons(&"wheel_open", false) and not _of_weapons(&"page_open", false):
			var opts := Options.opts
			var by: float = 0.0022 * _of_weapons(&"sensitivity", opts.sens / 100.0)      # the guns count with the options themselves
			var way: Vector2 = event.screen_relative / DisplayServer.screen_get_scale()      # the picture of the canvas has another scale
			look(-way.x * by, way.y * (by if opts.invertY else -by))
	if event.is_echo() or seat or _of_weapons(&"page_open", false):
		return
	if _mount:
		for action: StringName in [&"forward", &"back", &"left", &"right", &"jump", &"crouch", &"prone", &"sill"]:
			if event.is_action_pressed(action):
				_end_mount()
				if action == &"sill":
					return
	elif event.is_action_pressed("sill"):
		start_mount()
	if event.is_action_pressed("jump") and start_vault():
		_stay_down = false
		_spent.append(&"jump")           # no second jump behind the window
		return
	if Options.opts.crouchToggle and not prone and event.is_action_pressed("crouch"):
		_stay_down = not _stay_down
	elif event.is_action_pressed("jump") or event.is_action_pressed("sprint"):
		_stay_down = false      # a jump or a run stands him up
	if event.is_action_pressed("prone"):
		toggle_prone()
	elif prone and (event.is_action_pressed("jump") or event.is_action_pressed("crouch")):
		_spent.append(&"jump" if event.is_action_pressed("jump") else &"crouch")      # this press gets up: no jump, no crouch
		_rise()


func _held(action: StringName) -> bool:
	return keys.get(action, false) or (active and not action in _spent and Input.is_action_pressed(action) and not _of_weapons(&"page_open", false))


## A value of the module `weapons`, or `usual` without it.
func _of_weapons(key: StringName, usual: Variant) -> Variant:
	var weapons := world.module(&"weapons") if world else null
	var value: Variant = weapons.get(key) if weapons else null
	return usual if value == null else value


func _sound(title: String, volume := 1.0) -> void:
	var audio := world.module(&"audio") if world else null
	if audio:
		audio.play(title, null, volume)


func _physics_process(delta: float) -> void:
	if site == null or seat:
		return
	if flies:
		_fly(delta)
		return
	var territory := world.module(&"territory") if world else null
	if territory and not territory.ready_at(position.x, position.z, position.y):
		velocity = Vector3.ZERO            # the ground or the rooms round him are still loading
		return
	if position.y < LOWEST and world:
		var spawn: Dictionary = world.meta.spawn
		place(Vector3(spawn.x, spawn.y + 0.05, spawn.z), PI)
	_look_in -= delta
	if _look_in <= 0.0:                    # for the hint of the HUD; who jumps or lays his gun down looks again
		_look_in = LOOK_EVERY
		_see_window()
	if _vault:
		_move_vault(delta)
		return
	var deep := _depth()
	swims = not on_ladder and deep > (SWIM_OUT if swims else SWIM_IN)
	breathe(delta, _water(global_position + Vector3(0, _eye, 0)) > 0.0)
	var ladder := _ladder()
	var facing := not ladder.is_empty() and cos(yaw - float(ladder.yaw)) > 0.3
	on_ladder = not ladder.is_empty() and (position.y > ladder.z0 + 0.15 or (_held("forward") and facing))
	if swims:
		_swim(delta, deep)
	elif _mount:
		_hold_mount(delta)
	else:
		_controls(delta, ladder, 1.0 - WADE_SLOW * smoothstep(0.0, WADE_FULL, _pond()))
	var damping := exp(-(SWIM_DAMP if swims else 6.0) * delta)
	if on_ladder or swims:
		velocity *= damping
	elif on_floor:
		velocity.x *= damping
		velocity.z *= damping
	else:
		velocity.y -= GRAVITY * delta
		var air := 1.0 + (damping - 1.0) * 0.1
		velocity.x *= air
		velocity.z *= air
	floor_snap_length = STEP_UP if on_floor and not on_ladder and not swims else 0.0
	motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
	move_and_slide()
	if on_ladder and not crouched:
		_duck()
	on_floor = is_on_floor() and not on_ladder and not swims


func _move_eye(delta: float) -> void:
	var want: float = PRONE_EYE if prone else sill + MOUNT_EYE if mounted else _capsule.height - EYE_DROP
	_eye = move_toward(_eye, want, EYE_SPEED * delta)
	_move_peek(delta)
	# at a sill the eye leans to the gun
	var to := Vector3.ZERO
	if _mount:
		to = Ledge.point(world, _mount.window, -float(_mount.window.get("lean", MOUNT_LEAN)), _mount.window.lat, 0.0) - position
		to.y = 0.0
	_lean = _lean.lerp(to.limit_length(LEAN_MOST), 1.0 - exp(-12.0 * delta))
	_move_tilt(delta)
	camera.position = _lean + Vector3(cos(yaw), 0, -sin(yaw)) * (PEEK_SIDE * peek + _tilt.z) + Vector3(0, _eye - FENCE_DIP * _tilt.z / FENCE_TILT.z - PEEK_DROP * absf(peek), 0)


## The view moves with each frame, not with the steps of the physics.
func _process(delta: float) -> void:
	if seat == null:
		show_view(delta)


func show_view(delta: float) -> void:
	if site:
		_move_eye(delta)
	var lay := _lies
	_lies = move_toward(_lies, float(prone), delta / 0.25)
	if _lies > lay:
		look(0.0, 0.0)
	punch *= exp(-delta / 0.1)
	var off: Vector2 = _of_weapons(&"view_offset", Vector2.ZERO) + punch
	camera.rotation = Vector3(pitch + off.y + _tilt.x, yaw + off.x, float(_of_weapons(&"view_roll", 0.0)) - PEEK_ROLL * peek + _tilt.y)


## Free flight through the walls.
func _fly(delta: float) -> void:
	var way := Vector3(0, float(_held("jump")) - float(_held("crouch")), 0)
	way += Vector3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch)) * (float(_held("forward")) - float(_held("back")))
	way += Vector3(cos(yaw), 0, -sin(yaw)) * (float(_held("right")) - float(_held("left")))
	position = (position + way * (FLY_FAST if _held("sprint") else FLY) * delta).clamp(FLY_BOX.position, FLY_BOX.end)
	velocity = Vector3.ZERO
	on_floor = false


# ---------------------------------------------------------------- the water

## The depth of the water over the feet (m).
func _depth() -> float:
	return _water(global_position)


## Only the mud of the pond makes him slow.
func _pond() -> float:
	var plants := world.module(&"plants") if world else null
	return plants.water_depth(global_position) if plants else 0.0


func _water(at: Vector3) -> float:
	var deep := 0.0
	for title: StringName in [&"territory", &"plants"]:
		var m := world.module(title) if world else null
		if m and m.has_method("water_depth"):
			deep = maxf(deep, m.water_depth(at))
	return deep


func _swim(delta: float, deep: float) -> void:
	if prone and not get_up():
		return
	if crouched and _free(STAND_H):
		crouched = false
		_set_height(STAND_H)
	_air = 0.0
	var more := deep - FLOAT
	# at the surface a level look swims along it; a look down dives
	var dive := 0.0 if more < 0.1 and pitch > -0.35 else pitch
	var way := (forward() * cos(dive) + Vector3(0, sin(dive), 0)) * (float(_held("forward")) - float(_held("back")))
	way += Vector3(cos(yaw), 0, -sin(yaw)) * (float(_held("right")) - float(_held("left")))
	way.y += float(_held("jump")) - float(_held("crouch"))
	if more < 0.1:
		way.y = minf(way.y, 0.0)          # no jump out of the water
	velocity += way.normalized() * (SWIM_FAST if _held("sprint") else SWIM) * delta
	if more < 0.0:
		velocity.y += more * 9.0 * delta
	elif absf(way.y) < 0.1:
		velocity.y += minf(more * 4.0, 1.5) * delta


## The air that goes out under water, the gasp of a player who comes up without much of it.
func breathe(delta: float, wet: bool) -> void:
	var was := under
	under = wet
	_bubbles -= delta
	if under:
		if _bubbles <= 0.0:
			if can_act():
				_sound("bubbles", 0.7 if _dived > 0.0 else 1.0)
			_bubbles = randf_range(3.0, 6.0)
		_dived += delta
	else:
		if was and _dived > 1.5 and can_act():
			if seat == null:
				_sound("swim", 0.8)
			if air < 13.0:
				_sound("gasp", 1.0 if air < 6.0 else 0.6)
		_dived = 0.0
	air = clampf(air + (-delta if under else AIR_BACK * delta), 0.0, AIR)


# ---------------------------------------------------------------- round a corner

func _move_peek(delta: float) -> void:
	var run: bool = _held("sprint") and not _of_weapons(&"aiming", false) and Vector2(velocity.x, velocity.z).length() > 2.0
	var can := not (prone or swims or on_ladder or run or _vault or _mount) and _air < 0.2
	var want := float(_held("peek_right")) - float(_held("peek_left")) if can else 0.0
	if want == 0.0 and absf(peek) < 0.001:
		peek = 0.0
		return
	peek += (want - peek) * (1.0 - exp(-13.0 * delta))
	# as far as there is room, also when he walks along a wall with the head aside
	for i in range(1, ceili(absf(peek) * PEEK_STEPS) + 1):
		if not _head_free(signf(peek) * minf(absf(peek), float(i) / PEEK_STEPS)):
			peek = signf(peek) * (i - 1.0) / PEEK_STEPS
			return


func _head_free(part: float) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _head
	q.transform.origin = global_position + Vector3(cos(yaw), 0, -sin(yaw)) * PEEK_SIDE * part + Vector3(0, _eye - PEEK_DROP * absf(part), 0)
	q.collision_mask = collision_mask | 16
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


# ---------------------------------------------------------------- the windows

func _on_foot() -> bool:
	return on_floor and not (prone or swims or on_ladder or flies or _vault)


func _see_window() -> void:
	window = Ledge.at(world, position, forward()) if world and _on_foot() else {}


## Out of the window or over the wall before him; whole glass breaks when the body meets it.
func start_vault() -> bool:
	_see_window()
	if not window.get("jump", false):
		return false
	_end_mount()
	if window.has("fence"):
		_start_fence()
		return true
	_vault = {"t": 0.0, "from": position, "window": window, "up": window.get("up_s", 0.2 + 0.1 * maxf(0.0, window.sill - position.y)), "broke": false, "speed": VAULT_RUN if _held("sprint") else VAULT_SPEED}
	_leave_ground()
	return true


func _leave_ground() -> void:
	velocity = Vector3.ZERO
	crouched = true
	_set_height(CROUCH_H)
	_sound("jump")
	_sound("cloth")
	var players := world.module(&"players")
	if players:
		players.act("Vault")


## He runs or stands before a low fence: the left hand goes to its top, the gun aside.
func _start_fence() -> void:
	var out: Vector3 = window.out
	var way: Vector3 = window.land - position
	var long := Vector2(way.x, way.z).length()
	var speed := maxf(0.0, velocity.dot(out))
	var time := FENCE_S + FENCE_MORE * clampf((window.up - 0.8) / 0.55, 0.0, 1.0)
	if speed > RUNS:
		time = clampf(long / speed, 0.5, time)
	time = snappedf(time, 1.0 / Engine.physics_ticks_per_second)      # whole steps: the last one is no shorter
	_vault = {"t": 0.0, "from": position, "window": window, "time": time, "top": clampf(_flat(position, window.centre) / maxf(long, 0.01), FENCE_TOP.x, FENCE_TOP.y), "in": speed, "speed": maxf(speed, FENCE_OUT)}
	_leave_ground()
	var weapons := world.module(&"weapons")
	if weapons and weapons.has_method("vault"):
		weapons.vault(Ledge.point(world, window, 0.0, 0.0, 0.0) - Vector3(-out.z, 0, out.x) * 0.28, out, time)


## Up to the top, over it with the legs aside, down on the ground; the speed goes through without a jerk.
func _move_fence(delta: float) -> void:
	var w: Dictionary = _vault.window
	var from: Vector3 = _vault.from
	var time: float = _vault.time
	_vault.t = minf(_vault.t + delta, time)
	on_floor = false
	var u: float = _vault.t / time
	var land: Vector3 = w.land
	land.y = maxf(land.y, from.y - FENCE_FALL)
	var over := Ledge.point(world, w, 0.0, 0.0, VAULT_OVER)
	var top: float = _vault.top
	var most := Vector2(land.x - from.x, land.z - from.z).length() / time
	if u < top:
		var k := u / top
		var long := _flat(from, over)
		position = from.lerp(over, _glide(k, _vault.in, most, long / (top * time)))
		var late := clampf(1.0 - FENCE_NEAR / maxf(long, 0.01), 0.0, 0.5)
		position.y = lerpf(from.y, over.y, smoothstep(late, 0.92, k))
	else:
		var k := (u - top) / (1.0 - top)
		position = over.lerp(land, _glide(k, most, _vault.speed, _flat(over, land) / ((1.0 - top) * time)))
		position.y = lerpf(over.y, land.y, maxf(0.0, k * 1.25 - 0.25) ** 2)
		if k > 0.3 and crouched:
			crouched = false
			_set_height(STAND_H)
	if u < 1.0:
		return
	velocity = w.out * float(_vault.speed)
	on_floor = w.land.y >= land.y - 0.02
	punch.y -= 0.05
	_vault = {}


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(b.x - a.x, b.z - a.z).length()


## The part of a way at the part `k` of its time, with the speeds `a` at its start and `b` at its end; `mean` = way / time. It never goes back.
static func _glide(k: float, a: float, b: float, mean: float) -> float:
	var m := maxf(mean, 0.01)
	var from := minf(a / m, 2.5)
	var to := minf(b / m, 2.5)
	return ((from + to - 2.0) * k + 3.0 - 2.0 * from - to) * k * k + from * k


## The view dips and rolls to the hand, most over the fence, and comes back at the landing.
func _move_tilt(delta: float) -> void:
	var want := Vector3.ZERO
	if _vault.has("time"):
		want = FENCE_TILT * sin(PI * clampf(_vault.t / _vault.time * 1.15, 0.0, 1.0))
	elif _tilt.length_squared() < 1e-8:
		_tilt = Vector3.ZERO
		return
	_tilt = _tilt.lerp(want, 1.0 - exp(-22.0 * delta))


func _move_vault(delta: float) -> void:
	if _vault.has("time"):
		_move_fence(delta)
		return
	var w: Dictionary = _vault.window
	var near := Ledge.point(world, w, -minf(w.dist, w.get("near", VAULT_NEAR)), w.lat, VAULT_OVER)
	_vault.t += delta
	on_floor = false
	if _vault.t < _vault.up:
		var k: float = _vault.t / _vault.up
		var from: Vector3 = _vault.from
		position = from.lerp(near, k * k * (3.0 - 2.0 * k))
		position.y = lerpf(from.y, near.y, 1.0 - (1.0 - k) * (1.0 - k))
		return
	if not _vault.broke:
		_vault.broke = true
		Ledge.smash(world, w, 0.55)
	var k := minf(1.0, (_vault.t - _vault.up) / float(w.get("through_s", VAULT_THROUGH)))
	position = near.lerp(w.land, k)
	position.y = w.land.y
	if k < 1.0:
		return
	velocity = w.out * float(_vault.speed) + Vector3(0, VAULT_LIFT, 0)
	_vault = {}                # `_controls` stands him up where there is room


## The gun lies on the sill of the window or on the wall before him, on its bipod if it has one.
func start_mount() -> bool:
	_see_window()
	if not window.get("rest", false) or str(_sill_gun()).is_empty():
		return false
	_stay_down = false
	if crouched and _free(STAND_H):
		crouched = false
		_set_height(STAND_H)
	_mount = {"window": window, "yaw": atan2(-window.out.x, -window.out.z), "t": 0.0}
	mounted = true
	sill = window.sill - position.y
	look(0.0, 0.0)
	_sound("cloth")
	# the barrel goes out through the glass
	Ledge.smash(world, window, 0.25)
	return true


func _sill_gun() -> String:
	var weapons := world.module(&"weapons")
	return weapons.sill_gun() if weapons and weapons.has_method("sill_gun") else ""


func _end_mount() -> void:
	_mount = {}
	mounted = false
	sill = NAN


## The step to the sill in place of `_controls`; then he stands.
func _hold_mount(delta: float) -> void:
	_mount.t += delta
	var to := Ledge.point(world, _mount.window, -float(_mount.window.get("near", VAULT_NEAR)), _mount.window.lat, 0.0) - position
	to.y = 0.0
	var step: bool = _mount.t < MOUNT_STEP
	velocity.x = to.x * 8.0 if step else 0.0
	velocity.z = to.z * 8.0 if step else 0.0
	_air = 0.0 if on_floor else _air + delta
	sill = _mount.window.sill - position.y
	if _air > 0.2 or to.length() > 1.5 or _sill_gun().is_empty() or Ledge.gone(world, _mount.window):
		_end_mount()


## A climber whose head meets a ceiling crouches; a closed lid only stops him.
func _duck() -> void:
	for i in get_slide_collision_count():
		var hit := get_slide_collision(i)
		if hit.get_normal().y < -0.5 and not hit.get_collider().has_meta("door"):
			crouched = true
			_set_height(CROUCH_H)
			return


func _controls(delta: float, ladder: Dictionary, wade: float) -> void:
	var fwd := forward()
	var side := Vector3(-fwd.z, 0, fwd.x)
	# no sprint with the gun at the eye (the key holds the breath then)
	var sprint: bool = _held("sprint") and not prone and not _of_weapons(&"aiming", false)
	var accel := (1.0 if on_floor or on_ladder else 0.25) * (4.5 if prone else 9.0 if crouched else 30.0 if sprint else 17.0) \
		* (1.0 - 0.4 * absf(peek)) * float(_of_weapons(&"move_factor", 1.0)) * wade
	var at_top: bool = on_ladder and position.y > ladder.z1 - 0.45
	var wish := Vector3.ZERO
	if _held("forward") and (not on_ladder or at_top):
		wish += fwd
	if _held("back") and not on_ladder:
		wish -= fwd
	if _held("left"):
		wish -= side
	if _held("right"):
		wish += side
	velocity += wish.normalized() * accel * delta
	if on_ladder:
		var middle := Vector2(ladder.cx - position.x, ladder.cz - position.z)
		var aside: bool = position.y > ladder.z1 - TOP_BAND and middle.length() > 0.2
		if aside and not _held("forward"):
			velocity.y = maxf(0.0, (ladder.z1 - 0.43 - position.y) * 8.0)
		else:
			velocity.y = (float(_held("forward") and not at_top) - float(_held("back") and not aside)) * CLIMB
		if not at_top or not _held("forward"):
			velocity.x += middle.x * 8.0 * delta
			velocity.z += middle.y * 8.0 * delta
	elif on_floor and _held("jump") and not prone:
		velocity.y = JUMP
		on_floor = false
	_air = 0.0 if on_floor else _air + delta
	if prone and (on_ladder or _air > 0.3):
		get_up()
	if prone:
		return
	var down := _stay_down if active and Options.opts.crouchToggle else _held("crouch")
	if down and not crouched:
		crouched = true
		_set_height(CROUCH_H)
	elif crouched and not down and _free(STAND_H):
		crouched = false
		_set_height(STAND_H)


func _set_height(h: float) -> void:
	_capsule.height = h
	_shape.position.y = h / 2.0


## A capsule of the height `h` fits at the place of the player.
func _free(h: float) -> bool:
	var shape := CapsuleShape3D.new()
	shape.radius = RADIUS - 0.02
	shape.height = h
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = Transform3D(Basis.IDENTITY, global_position + Vector3(0, h / 2.0 + 0.06, 0))
	q.collision_mask = collision_mask
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


## The ladder whose zone has the player; with `back` held also 0.6 m round its top (a curb stands round a roof hatch).
func _ladder() -> Dictionary:
	for l in ladders:
		var p: Vector3 = l.inverse * position
		var m := 0.6 if _held("back") and position.y > l.z1 - TOP_BAND else 0.0
		if p.x > l.x0 - 0.1 - m and p.x < l.x1 + 0.1 + m and p.z > l.y0 - 0.15 - m and p.z < l.y1 + 0.1 + m and position.y > l.z0 - 0.2 and position.y < l.z1:
			return l
	return {}


## The ladders of the meta: those of house 16 stand in house 20 too, those of the towers have their own frame.
static func ladders_of(meta: Dictionary, kv: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for l: Dictionary in meta.ladders:
		out.append(_ladder_in(l, Transform3D.IDENTITY, 0.0, l.look))
		if int(l.h) == 0:
			out.append(_ladder_in(l, frame(meta.k20), meta.k20.yaw, l.look))
	var hatches := out.size()
	out.append(_ladder_in(meta.wt.ladder, frame(meta.wt), meta.wt.yaw, PI / 2.0))
	for l: Dictionary in kv.ladders:
		var part: Dictionary = kv.parts[int(l.part)]
		out.append(_ladder_in(l, frame(part), part.yaw, l.look))
	for l in out.slice(hatches):
		l.tower = true               # no hatch at its top
	return out


static func frame(d: Dictionary) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, d.yaw), Vector3(d.x, d.y, d.z))


static func _ladder_in(l: Dictionary, at: Transform3D, turn: float, facing: float) -> Dictionary:
	var c := at * Vector3((l.X0 + l.X1) / 2.0, 0, (l.Y0 + l.Y1) / 2.0)
	return {"x0": l.X0, "x1": l.X1, "y0": l.Y0, "y1": l.Y1, "z0": l.Z0 + at.origin.y, "z1": l.Z1 + at.origin.y, "inverse": at.affine_inverse(), "cx": c.x, "cz": c.z, "yaw": facing + turn}
