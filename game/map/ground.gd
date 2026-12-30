class_name MapGround
extends Node
## The ground of the world map in a run without a page. A process of Bun (web/src/map/native.js) runs the code of the
## page with a pen in the place of a canvas (web/src/map/pen.js, where the records are described) and gives triangles.
## This draws them FINE times larger, part by part, and brings each part to its real size into the viewport of the
## picture. A tile is the texture of its viewport: no pixel comes back from the graphics card.
## The records of a tile are 0.1 to 9 MB. A pipe gives them too slowly for one frame, so Bun writes a file and a thread
## reads it: the frame takes only the records that it draws.
## A frame takes at most VERTICES and GROUPS of a picture; the drawing is not cleared between the frames.

const PART := 512            ## px: the side of a part
const FINE := 4              ## points of the drawing on the side of a px; an even number (ground_fine.gdshader)
const VERTICES := 24000      ## in one frame; a larger record goes alone
const GROUPS := 6            ## in one frame: each one is a pass over the drawing
enum {PIXELS = 1, DRAWING, MESH, GROUP}
const REPEAT := 1
const NEAREST := 2
const MIPMAPS := 1

var failed := false          ## no Bun: no tile comes any more

var _helper: Helper
var _room := ""              ## the directory of the files with the records
var _init_question := {}
var _drawing := SubViewport.new()
var _sheet := Node2D.new()
var _pictures: Dictionary[int, Texture2D] = {}       ## what the records name by a number
var _fine: Dictionary[int, bool] = {}                ## the pictures with mipmaps
var _items: Array[RID] = []
var _line: Array[int] = []                           ## who draws, in the order of the answers
var _last := 0
var _premult := CanvasItemMaterial.new()
var _shrink := ShaderMaterial.new()

signal _next


func _init() -> void:
	_room = OS.get_cache_dir().path_join("kalkune-map-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(_room)
	_helper = Helper.new("web/src/map/native.js", [Helper.root().path_join("build/raw"), _room], "map")
	# a new process knows nothing: it gets the question `init` again, and each picture comes again with the first tile that uses it
	_helper.again.connect(func() -> void: _helper.ask(_init_question))
	# The sheet jumps from part to part. The project has the interpolation of the physics: between two steps of the physics
	# the engine would draw the sheet on its way, and a tile would have a part of its things at a wrong place.
	physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	_drawing.size = Vector2i(PART, PART) * FINE
	_drawing.disable_3d = true
	_drawing.transparent_bg = true
	_drawing.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_drawing.add_child(_sheet)
	RenderingServer.canvas_item_set_interpolated(_sheet.get_canvas_item(), false)      # the mode of the node alone does not reach it
	add_child(_drawing)
	_premult.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	_shrink.shader = load("res://map/ground_fine.gdshader")
	_shrink.set_shader_parameter("drawing", _drawing.get_texture())
	_shrink.set_shader_parameter("fine", FINE)


func _exit_tree() -> void:
	_clear()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_helper = null      # Bun ends, and writes no more
		for file in DirAccess.get_files_at(_room):
			DirAccess.remove_absolute(_room.path_join(file))
		DirAccess.remove_absolute(_room)


## The bytes of the file of an answer, and the images of its records PIXELS by their numbers. A thread reads the file and
## makes the images beside the game: the relief alone has 11 MB. The file goes.
func _records(answer: PackedByteArray) -> Array:
	if answer.is_empty():
		return [answer, {}]
	var path := answer.get_string_from_utf8()
	var thread := Thread.new()
	thread.start(func() -> Array:
		var bytes := FileAccess.get_file_as_bytes(path)
		DirAccess.remove_absolute(path)
		var images := {}
		var at := 0
		while at < bytes.size() and bytes.decode_u32(at) in [PIXELS, DRAWING]:
			var end := at + 8 + bytes.decode_u32(at + 4)
			if bytes.decode_u32(at) == PIXELS:
				var image := Image.create_from_data(bytes.decode_u32(at + 12), bytes.decode_u32(at + 16), false, Image.FORMAT_RGBA8, bytes.slice(at + 24, end))
				if bytes.decode_u32(at + 20) & MIPMAPS:
					image.generate_mipmaps()
				images[bytes.decode_u32(at + 8)] = image
			at = end
		return [bytes, images])
	while thread.is_alive():
		await (Engine.get_main_loop() as SceneTree).process_frame
	return thread.wait_to_finish()


## Only a real graphics card draws; a run without a window has the names alone.
func paints() -> bool:
	return DisplayServer.get_name() != "headless" and is_inside_tree()


## The answer of the worker to `init`: the names and the fence as JSON. Empty after a fault.
func names(question: Dictionary) -> PackedByteArray:
	_init_question = question
	var bytes := await _helper.ask(question)
	failed = bytes.is_empty()
	return bytes


## The records of the tile of `question`, for a run that draws nothing (a test): the pictures in them come only once.
func records(question: Dictionary) -> PackedByteArray:
	return (await _records(await _helper.ask(question)))[0]


## The viewport with the tile of `question` ({op, L, i, k, n, ratio}); free it with the tile. Null when the process ended
## before its answer: ask again, if not `failed`.
func tile(question: Dictionary) -> SubViewport:
	var answer := await _helper.ask(question)
	# the order of the answers stays: a picture comes with the first tile that uses it
	_last += 1
	var mine := _last
	_line.append(mine)
	var read := await _records(answer)
	var bytes: PackedByteArray = read[0]
	while _line[0] != mine:
		await _next
	var page: SubViewport = null
	if bytes.is_empty() or not paints():
		failed = not _helper.alive()
	else:
		# first the pictures that this tile needs and that are new
		var at := 0
		while at < bytes.size() and bytes.decode_u32(at) in [PIXELS, DRAWING]:
			var id := bytes.decode_u32(at + 8)
			var size := Vector2i(bytes.decode_u32(at + 12), bytes.decode_u32(at + 16))
			var end := at + 8 + bytes.decode_u32(at + 4)
			if bytes.decode_u32(at) == PIXELS:
				if bytes.decode_u32(at + 20) & MIPMAPS:
					_fine[id] = true
				_pictures[id] = ImageTexture.create_from_image(read[1][id])
				await RenderingServer.frame_post_draw      # the way of a large one to the graphics card takes its time: one in a frame
			else:
				_pictures[id] = (await _paint(bytes, at + 24, end, size)).get_texture()
			at = end
		page = await _paint(bytes, at, bytes.size(), Vector2i(question.n, question.n))
	_line.pop_front()
	_next.emit()
	return page


## The records `from`..`to` of `bytes` as a picture of `size` px.
func _paint(bytes: PackedByteArray, from: int, to: int, size: Vector2i) -> SubViewport:
	var page := SubViewport.new()
	page.size = size
	page.disable_3d = true
	page.transparent_bg = true
	page.render_target_update_mode = SubViewport.UPDATE_DISABLED
	page.render_target_clear_mode = SubViewport.CLEAR_MODE_NEVER      # the parts come one after the other
	var part := ColorRect.new()
	part.material = _shrink
	part.size = Vector2(PART, PART)
	page.add_child(part)
	add_child(page)
	for py in ceili(size.y / float(PART)):
		for px in ceili(size.x / float(PART)):
			_sheet.transform = Transform2D(0.0, Vector2(FINE, FINE), 0.0, -Vector2(px, py) * PART * FINE)
			_drawing.render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE
			var at := from
			while true:
				var vertices := 0
				var groups := 0
				while at < to and (_items.is_empty() or (vertices < VERTICES and groups < GROUPS)):
					vertices += _add(bytes, at)
					groups += int(bytes.decode_u32(at) == GROUP)
					at += 8 + bytes.decode_u32(at + 4)
				_drawing.render_target_update_mode = SubViewport.UPDATE_ONCE
				await RenderingServer.frame_post_draw
				_clear()
				if at >= to:
					break
			part.position = Vector2(px, py) * PART
			page.render_target_update_mode = SubViewport.UPDATE_ONCE
			await RenderingServer.frame_post_draw
	part.queue_free()
	return page


## The record at `at` as canvas items of the drawing; the number of its vertices.
func _add(bytes: PackedByteArray, at: int) -> int:
	var a := bytes.decode_u32(at + 8)
	var b := bytes.decode_u32(at + 12)
	var nv := bytes.decode_u32(at + 16)
	var ni := bytes.decode_u32(at + 20)
	var o := at + 24
	var item := _item(_sheet.get_canvas_item())
	if bytes.decode_u32(at) == GROUP:
		# `a`, `b` = the vertices and the indices of the mask. The engine copies the tile, draws the line on the copy and
		# shows the copy in the mask, with the alpha of the mask: so the line covers itself once.
		var colour := Color(bytes.decode_float(o), bytes.decode_float(o + 4), bytes.decode_float(o + 8), bytes.decode_float(o + 12))
		o += 16
		RenderingServer.canvas_item_set_canvas_group_mode(item, RenderingServer.CANVAS_GROUP_MODE_CLIP_ONLY)
		RenderingServer.canvas_item_add_triangle_array(item, bytes.slice(o + 8 * a, o + 8 * a + 4 * b).to_int32_array(), bytes.slice(o, o + 8 * a).to_vector2_array(), PackedColorArray([Color(1, 1, 1, colour.a)]))
		o += 8 * a + 4 * b
		RenderingServer.canvas_item_add_triangle_array(_item(item), bytes.slice(o + 8 * nv, o + 8 * nv + 4 * ni).to_int32_array(), bytes.slice(o, o + 8 * nv).to_vector2_array(), PackedColorArray([Color(colour, 1.0)]))
		return a + nv
	# `a` = the picture, `b` = the flags
	var points := bytes.slice(o, o + 8 * nv).to_vector2_array()
	var colours := bytes.slice(o + 8 * nv, o + 24 * nv).to_color_array()
	o += 24 * nv
	var uvs := PackedVector2Array()
	var texture := RID()
	if a > 0:
		uvs = bytes.slice(o, o + 8 * nv).to_vector2_array()
		o += 8 * nv
		texture = _pictures[a].get_rid()
		RenderingServer.canvas_item_set_material(item, _premult.get_rid())
		RenderingServer.canvas_item_set_default_texture_filter(item, RenderingServer.CANVAS_ITEM_TEXTURE_FILTER_NEAREST if b & NEAREST else RenderingServer.CANVAS_ITEM_TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if _fine.has(a) else RenderingServer.CANVAS_ITEM_TEXTURE_FILTER_LINEAR)
		RenderingServer.canvas_item_set_default_texture_repeat(item, RenderingServer.CANVAS_ITEM_TEXTURE_REPEAT_ENABLED if b & REPEAT else RenderingServer.CANVAS_ITEM_TEXTURE_REPEAT_DISABLED)
	RenderingServer.canvas_item_add_triangle_array(item, bytes.slice(o, o + 4 * ni).to_int32_array(), points, colours, uvs, PackedInt32Array(), PackedFloat32Array(), texture)
	return nv


func _item(parent: RID) -> RID:
	var item := RenderingServer.canvas_item_create()
	RenderingServer.canvas_item_set_parent(item, parent)
	RenderingServer.canvas_item_set_draw_index(item, _items.size())
	_items.append(item)
	return item


func _clear() -> void:
	for i in range(_items.size() - 1, -1, -1):      # a line before its group
		RenderingServer.free_rid(_items[i])
	_items.clear()
