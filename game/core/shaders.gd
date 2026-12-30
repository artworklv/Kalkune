class_name Shaders
## The programs of the graphics card that compile beside the game (web/src/shaders.js). A draw call of a program that is not
## ready is left out.

const SHADOWS := &"kept_shadows"      ## lamps whose shadow stays as it was drawn until something moves in it

const REVEAL := 2                     ## new shaders in a frame
const REVEAL_ALONE := 1               ## … without a page: the driver makes all programs of a shader in that frame (13 s for one of the buildings, NVIDIA)
const FPS := 60                       ## of the loading page: more frames take the graphics process away from the driver, which makes the programs
const SLOW_FPS := 30                  ## while a picture waits for the driver

static var picture: Node              ## the module `environment`: it alone switches the picture of the world on and off (`update_view`)
static var loading := false           ## the picture rests while the driver works; in the game it goes on
static var resting := false           ## … and it does so now
static var asks := 0                  ## who waits for programs: only a picture asks the driver for them, so the world is drawn also under the map
static var _page: JavaScriptObject
static var _hidden := 0               ## the shaders that `reveal` did not show yet
static var _held := false             ## the view rests until `reveal`


## The programs that the driver still makes. Without a page nobody tells them: the driver makes a program in the frame that draws it first,
## so only the shaders that `reveal` did not show yet count.
static func waiting() -> int:
	if not OS.has_feature("web"):
		return _hidden
	if _page == null:
		_page = JavaScriptBridge.get_interface("kalkune")
	return int(_page.shaders()) + _hidden


## Waits for the moment to read a picture back: the graphics process has nothing long to do, and the driver gets no new work for
## 0.2 s. Else the page stands until the driver has ended its programs.
static func quiet(tree: SceneTree) -> void:
	while OS.has_feature("web") and waiting() >= 0 and not _page.quiet():
		await tree.process_frame


## Nothing is drawn and no `settle` ends until `reveal`.
static func hold() -> void:
	_held = true
	_hidden = 1


## The picture of the world must rest until `reveal`. The page leaves out each draw call without its program; without a page the driver
## would make the programs of all things in the first frame that draws them: one frame of minutes.
static func holds() -> bool:
	return _held and not OS.has_feature("web")


## Shows the things of the world, some new shaders in each frame: the engine writes the texts of a shader when it draws it for the
## first time, 1.4 s for all of them. The nodes do not know of it: a module can show and hide them meanwhile.
static func reveal(tree: SceneTree, world: Node) -> void:
	var groups := {}
	for node: GeometryInstance3D in world.find_children("*", "GeometryInstance3D", true, false):
		if node.is_visible_in_tree():
			var key: Variant = _shader_of(node)
			if not groups.has(key):
				groups[key] = []
			groups[key].append(node)
			RenderingServer.instance_set_visible(node.get_instance(), false)
	_hidden = groups.size()
	_held = false
	await tree.process_frame              # the sky and the last passes alone
	var step := REVEAL if OS.has_feature("web") else REVEAL_ALONE
	for list: Array in groups.values():
		if _hidden % step == 0:
			await tree.process_frame
		_hidden -= 1
		for node: Variant in list:
			if is_instance_valid(node):
				RenderingServer.instance_set_visible(node.get_instance(), node.is_visible_in_tree())


static func _shader_of(node: GeometryInstance3D) -> Variant:
	var material := node.material_override
	var mesh: Mesh = node.mesh if node is MeshInstance3D else node.multimesh.mesh if node is MultiMeshInstance3D and node.multimesh else null
	if material == null and mesh and mesh.get_surface_count() > 0:
		material = mesh.surface_get_material(0)
	return material.shader if material is ShaderMaterial else material


## Draws the shadows of the lamps again: a thing whose program was not ready is missing in them.
static func renew_shadows(tree: SceneTree) -> void:
	for light: OmniLight3D in tree.get_nodes_in_group(SHADOWS):
		light.shadow_enabled = true      # the engine takes this for a change


## Waits until everything in the view was drawn with its program. `progress` gets the part 0..1 that is ready. `calm` = also
## until 10 frames in a row are short: the driver works on after the first picture (5 s at most, a slow machine has none).
static func settle(tree: SceneTree, progress := Callable(), calm := false) -> void:
	_ask(1)
	var quiet := 0
	var last := Time.get_ticks_msec()
	var end := 0
	var most := 1
	var seen := 0
	while quiet < (10 if calm else 3) and (not calm or end == 0 or last < end):      # a new pass (a shadow, a light) asks for its programs one frame later
		await tree.process_frame
		var left := waiting()
		most = maxi(most, left)
		var now := Time.get_ticks_msec()
		quiet = 0 if left or (calm and now - last > 150) else quiet + 1
		last = now
		end = 0 if left else end if end else now + 5000
		# the first use of a program costs time again: a picture has only some new ones (`BUDGET` in shaders.js)
		var draw: bool = left == 0 or (not _held and (_hidden > 0 or left > seen or left <= seen - 12 or _page.due()))
		if draw:
			seen = left
		if loading:
			resting = not draw
			_tell()
			# nothing new shows until the next programs are ready
			Engine.max_fps = SLOW_FPS if left else FPS
		if progress.is_valid():
			progress.call(1.0 - float(left) / most)
	_ask(-1)


## Waits in the game until the programs that something new in the view asked for are ready: the picture goes on. 30 s at most.
static func ready_beside(tree: SceneTree) -> void:
	_ask(1)
	var quiet := 0
	var end := Time.get_ticks_msec() + 30000
	while quiet < 4 and Time.get_ticks_msec() < end:
		await tree.process_frame
		quiet = 0 if waiting() else quiet + 1
	_ask(-1)


static func _ask(by: int) -> void:
	asks += by
	_tell()


static func _tell() -> void:
	if is_instance_valid(picture):
		picture.update_view()


## The places of the 2 grains of a material: before the eye, where lamps shine, and 300 m away, where none does: that is another
## program. The far grain has no margin: with one, each lamp would reach it.
static func places(camera: Camera3D) -> Array[Vector3]:
	return [camera.global_position - camera.global_basis.z, camera.global_position - camera.global_basis.z * 300.0]


## A grain with each material before the eye, and one that no lamp reaches, until their programs are ready: `materials` as meshes, `instanced` as a MultiMesh
## (another program).
static func grains(owner: Node, camera: Camera3D, materials: Array[Material], instanced: Array[Material]) -> void:
	var grain := QuadMesh.new()
	grain.size = Vector2.ONE * 0.001
	var nodes: Array[GeometryInstance3D] = []
	for k in 2 * (materials.size() + instanced.size()):
		var i := k / 2
		var node: GeometryInstance3D
		if i < materials.size():
			node = MeshInstance3D.new()
			(node as MeshInstance3D).mesh = grain
			node.material_override = materials[i]
		else:
			var multi := MultiMeshInstance3D.new()
			multi.multimesh = MultiMesh.new()
			multi.multimesh.transform_format = MultiMesh.TRANSFORM_3D
			multi.multimesh.use_custom_data = true
			multi.multimesh.mesh = grain
			multi.multimesh.instance_count = 1
			node = multi
			node.material_override = instanced[i - materials.size()]
		node.extra_cull_margin = 0.0 if k % 2 else 100.0
		owner.add_child(node)
		node.global_position = places(camera)[k % 2]
		nodes.append(node)
	await settle(owner.get_tree())
	for node in nodes:
		node.queue_free()
