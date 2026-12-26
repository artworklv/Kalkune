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

var site: Site
var ladders: Array[Dictionary] = []
var yaw := 0.0
var pitch := 0.0
var crouched := false
var prone := false
var on_ladder := false
var active := false
## Who takes the mouse now (the world map, the wheel of the guns): the view stands while this is not empty.
var blind: Dictionary[StringName, bool] = {}
## The keys, so that a test can press them without a keyboard.
var keys: Dictionary[StringName, bool] = {}

var _eye := STAND_H - EYE_DROP
var _on_floor := false
var _stay_down := false      ## the option crouchToggle: he stays down until the next press
var _air := 0.0
var _capsule := CapsuleShape3D.new()
var _shape := CollisionShape3D.new()

@onready var camera: Camera3D = $Camera


func _ready() -> void:
	_capsule.radius = RADIUS
	_shape.shape = _capsule
	add_child(_shape)
	collision_layer = 0
	collision_mask = Site.LAYER_WORLD | Site.LAYER_DOORS
	floor_max_angle = acos(0.35)
	floor_snap_length = STEP_UP
	safe_margin = 0.01
	_set_height(STAND_H)


func place(feet: Vector3, turn: float) -> void:
	position = feet
	velocity = Vector3.ZERO
	yaw = turn


func forward() -> Vector3:
	return Vector3(-sin(yaw), 0, -cos(yaw))


func look(d_yaw: float, d_pitch: float) -> void:
	yaw = wrapf(yaw + d_yaw, -PI, PI)
	pitch = clampf(pitch + d_pitch, -0.35 if prone else -1.5, 0.6 if prone else 1.5)


func toggle_prone() -> void:
	if prone:
		get_up()
	elif _on_floor:
		prone = true
		crouched = false
		_set_height(PRONE_H)
		look(0, 0)


func get_up() -> bool:
	for h: float in [STAND_H, CROUCH_H]:
		if _free(h):
			prone = false
			crouched = h == CROUCH_H
			_set_height(h)
			return true
	return false


## The door in front of the eye, or −1.
func aimed_door() -> int:
	var eye := camera.global_position
	var q := PhysicsRayQueryParameters3D.create(eye, eye - camera.global_basis.z * REACH, Site.LAYER_WORLD | Site.LAYER_DOORS)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.collider.get_meta("door", -1) if hit else -1


func _unhandled_input(event: InputEvent) -> void:
	if not active:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and blind.is_empty():
		var by: Vector2 = event.screen_relative / DisplayServer.screen_get_scale()
		var f: float = 0.0022 * Options.opts.sens / 100.0
		look(-by.x * f, by.y * (f if Options.opts.invertY else -f))
	elif Options.opts.crouchToggle and not prone and event.is_action_pressed("crouch"):
		_stay_down = not _stay_down
	elif event.is_action_pressed("jump") or event.is_action_pressed("sprint"):
		_stay_down = false      # a jump or a run stands him up
	elif event.is_action_pressed("prone"):
		toggle_prone()


func _held(action: StringName) -> bool:
	return keys.get(action, false) or (active and Input.is_action_pressed(action))


func _physics_process(delta: float) -> void:
	if site == null:
		return
	var ladder := _ladder()
	var facing := not ladder.is_empty() and cos(yaw - float(ladder.yaw)) > 0.3
	on_ladder = not ladder.is_empty() and (position.y > ladder.z0 + 0.15 or (_held("forward") and facing))
	_controls(delta, ladder)
	var damping := exp(-6.0 * delta)
	if on_ladder:
		velocity *= damping
	elif _on_floor:
		velocity.x *= damping
		velocity.z *= damping
	else:
		velocity.y -= GRAVITY * delta
		var air := 1.0 + (damping - 1.0) * 0.1
		velocity.x *= air
		velocity.z *= air
	floor_snap_length = STEP_UP if _on_floor and not on_ladder else 0.0
	motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
	move_and_slide()
	if on_ladder and not crouched:
		_duck()
	_on_floor = is_on_floor() and not on_ladder
	var want := PRONE_EYE if prone else _capsule.height - EYE_DROP
	_eye = move_toward(_eye, want, EYE_SPEED * delta)
	camera.position.y = _eye
	camera.rotation = Vector3(pitch, yaw, 0)


## A climber whose head meets a ceiling crouches; a closed lid only stops him.
func _duck() -> void:
	for i in get_slide_collision_count():
		var hit := get_slide_collision(i)
		if hit.get_normal().y < -0.5 and not hit.get_collider().has_meta("door"):
			crouched = true
			_set_height(CROUCH_H)
			return


func _controls(delta: float, ladder: Dictionary) -> void:
	var fwd := forward()
	var side := Vector3(-fwd.z, 0, fwd.x)
	var sprint := _held("sprint") and not prone
	var accel := (1.0 if _on_floor or on_ladder else 0.25) * (4.5 if prone else 9.0 if crouched else 30.0 if sprint else 17.0)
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
	elif _on_floor and _held("jump") and not prone:
		velocity.y = JUMP
		_on_floor = false
	_air = 0.0 if _on_floor else _air + delta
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
	out.append(_ladder_in(meta.wt.ladder, frame(meta.wt), meta.wt.yaw, PI / 2.0))
	for l: Dictionary in kv.ladders:
		var part: Dictionary = kv.parts[int(l.part)]
		out.append(_ladder_in(l, frame(part), part.yaw, l.look))
	return out


static func frame(d: Dictionary) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, d.yaw), Vector3(d.x, d.y, d.z))


static func _ladder_in(l: Dictionary, at: Transform3D, turn: float, facing: float) -> Dictionary:
	var c := at * Vector3((l.X0 + l.X1) / 2.0, 0, (l.Y0 + l.Y1) / 2.0)
	return {"x0": l.X0, "x1": l.X1, "y0": l.Y0, "y1": l.Y1, "z0": l.Z0 + at.origin.y, "z1": l.Z1 + at.origin.y, "inverse": at.affine_inverse(), "cx": c.x, "cz": c.z, "yaw": facing + turn}
