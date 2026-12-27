class_name Shaders
## The programs of the graphics card that compile beside the game (web/src/shaders.js). A draw call of a program that is not
## ready is left out.

const SHADOWS := &"kept_shadows"      ## lamps whose shadow stays as it was drawn until something moves in it

static var view: SubViewport                ## the picture of the world (module `environment`): it rests while the driver works
static var _page: JavaScriptObject


## The programs that the driver still makes; 0 without a page.
static func waiting() -> int:
	if not OS.has_feature("web"):
		return 0
	if _page == null:
		_page = JavaScriptBridge.get_interface("kalkune")
	return int(_page.shaders())


## Draws the shadows of the lamps again: a thing whose program was not ready is missing in them.
static func renew_shadows(tree: SceneTree) -> void:
	for light: OmniLight3D in tree.get_nodes_in_group(SHADOWS):
		light.shadow_enabled = true      # the engine takes this for a change


## Waits until everything in the view was drawn with its program. `progress` gets the part 0..1 that is ready. `calm` = also
## until 10 frames in a row are short: the driver works on after the first picture (5 s at most, a slow machine has none).
static func settle(tree: SceneTree, progress := Callable(), calm := false) -> void:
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
		# the first use of a program costs time again: a picture now and then has only some new ones
		var draw := left == 0 or left > seen or left <= seen - 12
		if draw:
			seen = left
		if view:
			view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if draw else SubViewport.UPDATE_DISABLED
		if progress.is_valid():
			progress.call(1.0 - float(left) / most)


## Waits in the game until the programs that something new in the view asked for are ready: the picture goes on. 30 s at most.
static func ready_beside(tree: SceneTree) -> void:
	var quiet := 0
	var end := Time.get_ticks_msec() + 30000
	while quiet < 4 and Time.get_ticks_msec() < end:
		await tree.process_frame
		quiet = 0 if waiting() else quiet + 1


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
