extends SceneTree
## A look at core/occluders.gd with the graphics card, in a window: `godot --path game --script res://tests/app_walls.gd [-- <directory for the pictures>]`.
## A red box stands in a room of house 16, behind its end wall. The camera looks at that wall from outside. The engine counts the things that
## it draws: the box is not one of them, then a rocket makes a hole there and it is. With the hole the picture is the same with and without the occluders.
## Ends with 1 when one of these is not so. A run without a window draws nothing, so the suite `destruction` tests only the faces of the occluders.

const AT := Vector3(0.0, 1.2, 2.4)        ## the end wall of the house, beside its windows
const IN := Vector3(1.0, 0.0, 0.0)        ## the way into the house
const SAME := 0.001                      ## the part of the pixels that may differ more than two pictures of the same things do

var _world: World
var _walls: Occluders
var _box: MeshInstance3D
var _failed := 0


func _initialize() -> void:
	await process_frame
	_world = await load("res://tests/stage.gd").open(self)
	var destruction: Node = load("res://destruction/destruction.gd").new()
	_world.modules[&"destruction"] = destruction
	_world.add_child(destruction)
	await destruction.setup(_world)
	var environment := _world.module(&"environment")
	environment.set_env({"hour": 12.0, "rate": 0.0, "weather": "clear"}, true, false)
	Shaders.loading = false
	environment.view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	environment.update_view()
	_world.player.place(AT - IN * 9.0 + Vector3(0, -2.1, 0), -PI / 2.0)
	_box = MeshInstance3D.new()
	_box.mesh = BoxMesh.new()
	(_box.mesh as BoxMesh).size = Vector3.ONE * 0.6
	var red := StandardMaterial3D.new()
	red.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	red.albedo_color = Color.RED
	_box.material_override = red
	_box.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_world.add_child(_box)
	_box.global_position = AT + IN * 1.8
	_walls = Occluders.open(_world)
	await create_timer(2.0).timeout      # the programs of the first picture, and the tree of the walls
	var dir := OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args() else ""
	_check(await _draws_box(false) == 1, "the box is in the view: without the occluders the engine draws it")
	_check(await _draws_box(true) == 0, "behind the whole wall the box is not drawn")
	_check(_red(await _picture(dir, "wall")) == 0, "and the wall covers it")
	destruction.blast(AT, 1.5, 0.0, &"heat", IN)
	for i in 600:
		await process_frame
		if destruction.in_hole(AT) and _walls.hides():
			break
	await create_timer(6.0).timeout      # the dust of the blast is gone
	_check(await _draws_box(true) == 1, "through the hole the box is drawn")
	var with := await _picture(dir, "hole")
	_check(_red(with) > 200, "and the picture shows it: %d red pixels" % _red(with))
	_walls.enabled = false
	await create_timer(0.3).timeout
	var without := await _picture(dir, "hole-all-drawn")
	await create_timer(0.3).timeout
	var wind := _apart(without, await _picture("", ""))      # two pictures of the same things: grass and leaves move
	var apart := _apart(with, without)
	_check(apart <= 1.5 * wind + SAME, "nothing in the view is missing: %.2f %% of the pixels differ from the picture without the occluders, %.2f %% is the wind" % [100.0 * apart, 100.0 * wind])
	print("walls: %s" % ("FAILED %d" % _failed if _failed else "all right"))
	quit(1 if _failed else 0)


func _check(ok: bool, text: String) -> void:
	if text:
		print("walls: %s %s" % ["ok  " if ok else "FAIL", text])
	_failed += int(not ok)


## How many more things the engine draws with the box than without it.
func _draws_box(occluders: bool) -> int:
	_walls.enabled = occluders
	var counts: Array[int] = []
	for on: bool in [false, true]:
		_box.visible = on
		for i in 20:      # the engine turns the rays of the occluders a little in each frame
			await process_frame
		await RenderingServer.frame_post_draw
		counts.append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME))
	return counts[1] - counts[0]


func _picture(dir: String, title: String) -> Image:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if dir:
		image.save_png("%s/%s.png" % [dir, title])
	return image


func _red(image: Image) -> int:
	var n := 0
	for y in range(0, image.get_height()):
		for x in range(0, image.get_width()):
			var c := image.get_pixel(x, y)
			n += int(c.r > 0.6 and c.g < 0.3 and c.b < 0.3)
	return n


## The part of the pixels with another colour.
func _apart(a: Image, b: Image) -> float:
	var n := 0
	for y in range(0, a.get_height()):
		for x in range(0, a.get_width()):
			var p := a.get_pixel(x, y)
			var q := b.get_pixel(x, y)
			n += int(absf(p.r - q.r) + absf(p.g - q.g) + absf(p.b - q.b) > 0.24)
	return float(n) / (a.get_width() * a.get_height())
