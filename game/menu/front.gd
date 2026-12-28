class_name FrontPicture
extends Control
## The picture of the first page: the front of the war as layers of 480 × 270 px. The mouse moves the eye, and without a hand on the
## mouse it sways by itself: what is near moves more than what is far. The smoke at the horizon and the flare burn.
## A player whose system asks for less motion sees it still.

const SIZE := Vector2(480, 270)
const ZOOM := 1.07                    ## the picture is larger than the window, so that no shift shows its edge
const REACH := Vector2(12.0, 3.0)     ## px: the shift of the lowest row; at the edges of the window
const HORIZON := 98.0                 ## the row of the far forest
const AT_HORIZON := 0.14              ## the part of REACH that is left there
const SKY := 0.05
const STEP := 1.0 / 12.0              ## s: the pictures of the smoke and the fire
const SWAY := 0.4                     ## of the way that the mouse has
const CALM := 3.5                     ## 1/s: how fast the eye follows
## From far to near: the place in things.webp, the place in the picture, the row where it stands on the ground.
const THINGS: Array[Array] = [
	[Rect2(90, 2, 51, 89), Vector2(242, 30), 117],       # the water tower
	[Rect2(2, 2, 86, 77), Vector2(0, 57), 132],          # trees
	[Rect2(67, 93, 21, 31), Vector2(219, 112), 141],     # a birch
	[Rect2(90, 93, 24, 34), Vector2(356, 112), 144],     # a birch
	[Rect2(2, 93, 63, 62), Vector2(155, 85), 145],       # birches and a house
	[Rect2(116, 93, 51, 24), Vector2(242, 133), PEOPLE],
	[Rect2(2, 157, 48, 17), Vector2(261, 165), 180],     # the dead
	[Rect2(91, 157, 27, 75), Vector2(453, 107), 180],    # a birch at the edge
	[Rect2(52, 157, 37, 27), Vector2(225, 157), 182],    # the car
	[Rect2(2, 234, 85, 44), Vector2(166, 181), 223],     # the turret
]
const PEOPLE := 157
const HAND := Vector2(265, 132)       ## the end of the flare
const FAR_SMOKE := Rect2(200, -4, 310, 116)
const FLARE := Rect2(225, 44, 150, 124)

var still := false
var eye := Vector2.ZERO               ## −1..1: where the eye is

var _picture := Control.new()
var _sky: Sprite2D
var _land: ShaderMaterial
var _smoke: ColorRect
var _flare: ColorRect
var _things: Array[Sprite2D] = []
var _time := 0.0
var _mouse := false                   ## the mouse moved once


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	clip_contents = true
	_picture.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_picture)
	var sharp := load("res://menu/front.gdshader") as Shader
	var plain := ShaderMaterial.new()
	plain.shader = sharp
	_sky = _sprite("sky", plain)
	_smoke = _effect("far_smoke", FAR_SMOKE)
	_land = ShaderMaterial.new()
	_land.shader = sharp
	_land.set_shader_parameter("horizon", HORIZON)
	_sprite("land", _land)
	for row: Array in THINGS:
		var n := _sprite("things", plain)
		n.region_enabled = true
		n.region_rect = row[0]
		_things.append(n)
	_flare = _effect("flare", FLARE)
	(_flare.material as ShaderMaterial).set_shader_parameter("hand", HAND - FLARE.position)
	if OS.has_feature("web"):
		still = bool(JavaScriptBridge.eval("matchMedia('(prefers-reduced-motion: reduce)').matches", true))
	_place()


func _sprite(title: String, paint: Material) -> Sprite2D:
	var n := Sprite2D.new()
	n.centered = false
	n.texture = load("res://menu/art/%s.webp" % title)
	n.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	n.material = paint
	_picture.add_child(n)
	return n


func _effect(title: String, at: Rect2) -> ColorRect:
	var n := ColorRect.new()
	n.mouse_filter = MOUSE_FILTER_IGNORE
	n.size = at.size
	n.position = at.position
	var paint := ShaderMaterial.new()
	paint.shader = load("res://menu/%s.gdshader" % title)
	paint.set_shader_parameter("size", at.size)
	n.material = paint
	_picture.add_child(n)
	return n


## The shift (px of the picture) of a thing that stands on the row `row` of the ground: the same as that of the ground below it.
func shift(row: float) -> Vector2:
	return -eye * REACH * lerpf(AT_HORIZON, 1.0, clampf((row - HORIZON) / (SIZE.y - HORIZON), 0.0, 1.0))


func _input(event: InputEvent) -> void:
	_mouse = _mouse or event is InputEventMouseMotion


func _process(delta: float) -> void:
	if still or not is_visible_in_tree():
		return
	_time = fmod(_time + minf(delta, 0.1), 3600.0)
	var to := Vector2(sin(_time * 0.31), sin(_time * 0.23 + 1.0)) * SWAY
	if _mouse:
		to = to * 0.35 + ((get_global_mouse_position() - get_global_rect().get_center()) / (get_global_rect().size * 0.5)).clamp(-Vector2.ONE, Vector2.ONE) * 0.86
	eye = eye.lerp(to, 1.0 - exp(-CALM * delta))
	_place()


func _place() -> void:
	var k := maxf(size.x / SIZE.x, size.y / SIZE.y) * ZOOM
	_picture.scale = Vector2(k, k)
	_picture.position = (size - SIZE * k) / 2.0
	_sky.position = -eye * REACH * SKY
	_land.set_shader_parameter("far", shift(HORIZON))
	_land.set_shader_parameter("near", shift(SIZE.y))
	for i in _things.size():
		_things[i].position = THINGS[i][1] + shift(THINGS[i][2])
	_smoke.position = FAR_SMOKE.position + shift(HORIZON)
	_flare.position = FLARE.position + shift(PEOPLE)
	var stepped := snappedf(_time, STEP)
	for n: ColorRect in [_smoke, _flare]:
		(n.material as ShaderMaterial).set_shader_parameter("time", stepped)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _sky:
		_place()
