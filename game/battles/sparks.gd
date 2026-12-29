class_name BattleSparks
extends MultiMeshInstance3D
## Tracers, flashes and glows of battles far away, all in one draw call (sparks.gdshader). A tracer flies on its own from its start.

enum { LINE, POINT, GLOW }

const MOST := 256
const SPEED := 780.0               ## m/s
const DRAG := 0.0012               ## 1/m
const RISE_DRAG := 0.0035          ## … after it glanced from the ground
const BURNS := 2.5                 ## s
const BURNS_FAR := 900.0           ## m
const FLASH := 0.034               ## s, and at least 2 frames
const BLAST := 0.25
const RED := Color(1.0, 0.25, 0.07)
const YELLOW := Color(1.0, 0.72, 0.38)
const ORANGE := Color(1.0, 0.55, 0.24)
const EMBER := Color(1.0, 0.42, 0.14)

class Spark:
	extends RefCounted
	var kind: int
	var a: Vector3                 ## its place; of a tracer the muzzle
	var way := Vector3.ZERO        ## of a tracer
	var length := 0.0              ## … to the ground, m
	var bounce := Vector3.ZERO     ## … and its way after it, ZERO = it stays there
	var ground := -INF             ## the height under which it is over
	var born: float
	var life: float
	var size: float
	var least: float               ## px
	var light: Color
	var battle: Object             ## whose horizon counts, null = none
	var frames := 0

var sparks: Array[Spark] = []
var material := ShaderMaterial.new()
var _drawn := 0


func _init() -> void:
	material.shader = preload("res://battles/sparks.gdshader")
	material.render_priority = 2
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true          # the program of `Shaders.grains`
	multimesh.mesh = QuadMesh.new()
	multimesh.instance_count = MOST
	multimesh.visible_instance_count = 0
	multimesh.custom_aabb = AABB(Vector3.ONE * -16384.0, Vector3.ONE * 32768.0)
	material_override = material
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false


func _add(kind: int, a: Vector3, born: float, life: float, size: float, least: float, light: Color, battle: Object) -> Spark:
	var s := Spark.new()
	s.kind = kind
	s.a = a
	s.born = born
	s.life = life
	s.size = size
	s.least = least
	s.light = light
	s.battle = battle
	if sparks.size() < MOST - 8:
		sparks.append(s)
	return s


func flash(at: Vector3, born: float, battle: Object = null, size := 0.9) -> void:
	_add(POINT, at, born, FLASH, size, 3.0, YELLOW * 1.6, battle)


func blast(at: Vector3, born: float, battle: Object = null, size := 9.0) -> void:
	_add(POINT, at, born, BLAST, size, 8.0, ORANGE * 3.0, battle)


## A round with a light: it flies `length` m along `way`; there it stays, or it flies on along `bounce`.
func tracer(from: Vector3, way: Vector3, length: float, bounce: Vector3, born: float, battle: Object = null) -> void:
	var s := _add(LINE, from, born, BURNS, 0.12, 1.5, RED * 3.0, battle)
	s.way = way
	s.length = length
	s.bounce = bounce
	s.ground = from.y + way.y * length - 0.5
	if bounce == Vector3.ZERO:
		s.life = _time_to(length)


static func _time_to(length: float) -> float:
	return (exp(DRAG * length) - 1.0) / (SPEED * DRAG)


## Where a tracer is `t` s after its shot.
static func fly(s: Spark, t: float) -> Vector3:
	var way := log(1.0 + SPEED * DRAG * t) / DRAG
	if way <= s.length:
		return s.a + s.way * way
	var rest := t - _time_to(s.length)
	var speed := 0.5 * SPEED / (1.0 + SPEED * DRAG * (t - rest))
	return s.a + s.way * s.length + s.bounce * (log(1.0 + speed * RISE_DRAG * rest) / RISE_DRAG) + Vector3.DOWN * 4.9 * rest * rest


# ---------------------------------------------------------------- the frame

func begin() -> void:
	_drawn = 0


func draw(a: Vector3, b: Vector3, kind: int, size: float, least: float, light: Color) -> void:
	if _drawn >= MOST:
		return
	multimesh.set_instance_transform(_drawn, Transform3D(b, Vector3(size, least, kind), Vector3(light.r, light.g, light.b), a))
	_drawn += 1


## `seen(at: Vector3, battle: Object) -> float`: the part of the light that comes to the eye.
func step(now: float, delta: float, seen: Callable) -> void:
	for i in range(sparks.size() - 1, -1, -1):
		var s := sparks[i]
		var t := now - s.born
		if t < 0.0:
			continue
		if t > s.life and (s.kind == LINE or s.frames >= 2):
			sparks.remove_at(i)
			continue
		s.frames += 1
		if s.kind == POINT:
			var k: float = seen.call(s.a, s.battle)
			if k > 0.0:
				draw(s.a, s.a, POINT, s.size, s.least, s.light * (k * (1.0 if s.life < 0.1 else 1.0 - 0.8 * t / s.life)))
			continue
		var head := fly(s, t)
		if head.y < s.ground or head.distance_squared_to(s.a) > BURNS_FAR * BURNS_FAR:
			sparks.remove_at(i)
			continue
		var k: float = seen.call(head, s.battle)
		if k > 0.0:
			draw(fly(s, maxf(0.0, t - delta)), head, LINE, s.size, s.least, s.light * (k * minf(1.0, 3.0 * (1.0 - t / BURNS))))


func finish() -> void:
	multimesh.visible_instance_count = _drawn
	visible = _drawn > 0
