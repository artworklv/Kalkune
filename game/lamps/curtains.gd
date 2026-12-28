extends Node3D
## The curtains at the windows of houses 16, 18, 20 and 14 (curtains.js of the old game): tulle, drapes and kitchen
## curtains. web/src/curtains.js makes the cloth and the numbers.

const TIME := 0.5
const REACH_PAD := 0.03
const TULLE_SHOWS := 0.14

class Curtain:
	var i: int
	var h: int
	var kind: String
	var def: int                ## its state on a new day
	var a: int                  ## 0 = closed, 1 = open
	var t: float                ## the open part now
	var y0: float
	var y1: float
	var z: float
	var fabric: int
	var panels: Array           ## {x, side, width, bundle, i}
	var frame: Transform3D      ## x along the wall, y up, z into the room
	var pos: Vector3
	var win: Dictionary

var curtains: Array[Curtain] = []

var _world: World
var _lamps: Node
var _doc: Dictionary
var _data := PackedFloat32Array()
var _texture: ImageTexture
var _size := Vector2i(1024, 0)
var _shade_wait := 0.0
var _moving: Dictionary[Curtain, bool] = {}
var _near: Array[Curtain] = []
var _near_at := Vector3.INF


func setup(world: World, lamps: Node) -> void:
	_world = world
	_lamps = lamps
	var pack := Pack.open(await Files.fetch("models", Files.CURTAINS))
	if pack == null:
		push_error("curtains: no data")
		return
	_doc = pack.doc
	var images: Array[Image] = []
	for entry: Dictionary in _doc.images:
		var image := Image.new()
		var bytes := pack.bytes(entry.run)
		if entry.type == "image/png":
			image.load_png_from_buffer(bytes)
		else:
			image.set_data(int(entry.width), int(entry.height), false, Image.FORMAT_RGBA8, bytes)
		image.convert(Image.FORMAT_RGBA8)
		images.append(image)
		if images.size() % 4 == 0:
			await get_tree().process_frame
	var hardware := Image.create_empty(images[0].get_width(), images[0].get_height(), false, Image.FORMAT_RGBA8)
	hardware.fill(Color8(226, 221, 206))
	hardware.fill_rect(Rect2i(hardware.get_width() / 2, 0, hardware.get_width() / 2, hardware.get_height()), Color8(92, 61, 37))
	var thick: Array[Image] = images.slice(0, 7)
	thick.append(hardware)
	var materials: Array[ShaderMaterial] = []
	_read()
	for list: Array[Image] in [thick, images.slice(7)]:
		for image in list:
			image.generate_mipmaps()
		var array := Texture2DArray.new()
		array.create_from_images(list)
		var thin := materials.size() == 1
		var shader := Shader.new()
		var from: String = (load("res://lamps/curtain.gdshader") as Shader).code
		shader.code = from.replace("shader_type spatial;", "shader_type spatial;\n#define ROUGH %s\n%s" % ["0.9" if thin else "0.96", "#define LAMP_THIN" if thin else ""])
		if thin:      # its depth hides the glass and the smoke behind it; the sun lights it from both sides
			shader.code = shader.code.replace("render_mode cull_disabled", "render_mode depth_draw_always, cull_disabled")
		var m := ShaderMaterial.new()
		m.shader = shader
		m.set_shader_parameter("fabrics", array)
		m.set_shader_parameter("panels", _texture)
		m.set_shader_parameter("lamp_places", 0)
		m.set_shader_parameter("wx_part", EnvironmentWeather.INSIDE)      # as the finishes of the room
		materials.append(m)
	var of_house := {}                    # each house has its own holes
	for d: Dictionary in _doc.meshes:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = pack.vec3(d.pos)
		a[Mesh.ARRAY_NORMAL] = pack.vec3(d.nor)
		a[Mesh.ARRAY_TEX_UV] = pack.vec2(d.uv)
		a[Mesh.ARRAY_CUSTOM0] = pack.floats(d.part)
		a[Mesh.ARRAY_INDEX] = pack.ints(d.idx)
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		mesh.custom_aabb = _bounds(a[Mesh.ARRAY_CUSTOM0])
		var node := MeshInstance3D.new()
		node.mesh = mesh
		var key := Vector2i(int(d.h), int(d.thin))
		if not of_house.has(key):
			of_house[key] = materials[key.y].duplicate()
			if world.site:
				world.site.adopt(of_house[key], key.x)
		node.material_override = of_house[key]
		# a closed drape makes the room dark; the tulle casts no shadow
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if d.thin else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		node.visibility_range_end = 600.0      # as far as a sight shows a window
		add_child(node)


func _bounds(part: PackedFloat32Array) -> AABB:
	var box := AABB()
	var last := -1
	for k in range(0, part.size(), 3):
		if int(part[k]) == last:
			continue
		last = int(part[k])
		var o: Array = _doc.panels[last].o
		var at := Vector3(o[0], o[1], o[2])
		box = AABB(at, Vector3.ZERO) if box == AABB() else box.expand(at)
	return AABB(box.position - Vector3(4, 0.5, 4), box.size + Vector3(8, 4, 8))


func _read() -> void:
	_size.y = 3 * ceili(_doc.panels.size() / 1024.0)
	_data.resize(_size.x * _size.y * 4)
	for i in _doc.panels.size():
		var p: Dictionary = _doc.panels[i]
		_put(i, 0, [p.o[0], p.o[1], p.o[2], 0.0])
		_put(i, 1, [p.d[0], p.d[1], p.n[0], p.n[1]])
		_put(i, 2, [p.s, p.deep, 0.0, 0.0])
	for d: Dictionary in _doc.curtains:
		var c := Curtain.new()
		c.i = curtains.size()
		c.h = int(d.h)
		c.kind = d.kind
		c.def = int(d.def)
		c.a = c.def
		c.t = c.def
		c.y0 = d.y0
		c.y1 = d.y1
		c.z = d.z
		c.fabric = int(d.fabric)
		c.panels = d.panels
		c.win = d.win
		var w: Dictionary = d.win
		c.frame = Transform3D(Basis(Vector3(w.d[0], 0, w.d[1]), Vector3.UP, Vector3(w.n[0], 0, w.n[1])), Vector3(w.o[0], w.o[1], w.o[2]))
		c.pos = c.frame * Vector3((w.c[1] - w.c[0]) / 2.0, (c.y0 + c.y1) / 2.0, c.z)
		curtains.append(c)
		_show(c)
	_texture = ImageTexture.create_from_image(_picture())


func _put(i: int, row: int, v: Array) -> void:
	var o := 4 * ((i / 1024 * 3 + row) * 1024 + i % 1024)
	for k in 4:
		_data[o + k] = v[k]


func _picture() -> Image:
	return Image.create_from_data(_size.x, _size.y, false, Image.FORMAT_RGBAF, _data.to_byte_array())


func _show(c: Curtain) -> void:
	var e := smoothstep(0.0, 1.0, c.t)
	for p: Dictionary in c.panels:
		_data[4 * ((int(p.i) / 1024 * 3) * 1024 + int(p.i) % 1024) + 3] = e


## Curtain `i` to `a` (1 = open), from the server or the player; `now` = at once.
func put(i: int, a: int, now := false) -> void:
	if i < 0 or i >= curtains.size():
		return
	var c := curtains[i]
	c.a = 1 if a else 0
	if now:
		c.t = c.a
		_moving.erase(c)
		_show(c)
		_texture.update(_picture())
	elif c.t != float(c.a) and not _moving.has(c):
		_moving[c] = true
		_lamps._play("cloth", c.pos)


func use(i: int) -> void:
	put(i, 0 if curtains[i].a else 1)
	_lamps._tell("curtain", i, curtains[i].a)


func set_server(list: Array) -> void:
	for c in curtains:
		c.a = c.def
	for r: Array in list:
		if int(r[0]) < curtains.size():
			curtains[int(r[0])].a = 1 if int(r[1]) else 0
	_moving.clear()
	for c in curtains:
		c.t = c.a
		_show(c)
	_texture.update(_picture())


## The curtains of house `h` as on a new day.
func rebuild(h: int) -> void:
	for c in curtains:
		if c.h == h:
			c.a = c.def
			c.t = c.a
			_moving.erase(c)
			_show(c)
	_texture.update(_picture())


func _process(delta: float) -> void:
	if _moving.is_empty():
		return
	for c: Curtain in _moving.keys():
		c.t = move_toward(c.t, c.a, delta / TIME)
		_show(c)
		if c.t == float(c.a):
			_moving.erase(c)
	_texture.update(_picture())
	_shade_wait -= delta
	if _shade_wait <= 0.0 or _moving.is_empty():                   # the shader moves the cloth: the engine does not know that its shadow changed
		_shade_wait = 0.1
		Shaders.renew_shadows(get_tree())


## A curtain opens or closes now.
func move() -> bool:
	return not _moving.is_empty()


## The curtain in front of the eye, not farther than `reach`: only from its room side, not behind a whole pane.
func aim(from: Vector3, way: Vector3, reach: float) -> Dictionary:
	if from.distance_squared_to(_near_at) > 1.0:
		_near_at = from
		_near = curtains.filter(func(c: Curtain) -> bool: return c.pos.distance_squared_to(from) < 49.0)
	var best: Curtain = null
	var dist := reach
	var destruction := _world.module(&"destruction")
	for c in _near:
		var o := c.frame.affine_inverse() * from
		var d := c.frame.basis.transposed() * way
		if d.z > -1e-4:
			continue
		var t := (c.z - o.z) / d.z
		if t <= 0.0 or t >= dist:
			continue
		var x := o.x + d.x * t
		var y := o.y + d.y * t
		if y < c.y0 or y > c.y1:
			continue
		var on := false
		for p: Dictionary in c.panels:
			var u: float = (x - p.x) * p.side
			on = on or (u > -REACH_PAD and u < lerpf(p.width, p.bundle, smoothstep(0.0, 1.0, c.t)) + REACH_PAD)
		if on and not (destruction and destruction.in_hole(from + way * t)):
			best = c
			dist = t
	if best == null:
		return {}
	if not _world.ray(from, from + way * (dist - 0.01), Site.LAYER_PANES).is_empty():
		return {}
	return {"kind": "curtain", "i": best.i, "dist": dist, "on": best.a == 1, "parts": [{"icon": "curtain"}], "text": _lamps.text("curtain.%s.%s" % [best.kind, "close" if best.a else "open"]), "use": use.bind(best.i)}


## The point to aim at for curtain `i`: the middle of its cloth at the height of the eye, or of what shows of an open one.
func at(i: int) -> Vector3:
	var c := curtains[i]
	var p: Dictionary = c.panels[0]
	var x: float = (c.win.c[1] - c.win.c[0]) / 2.0 if c.a == 0 else p.x + p.side * (p.bundle - TULLE_SHOWS / 2.0 if c.kind == "tulle" else p.bundle / 2.0)
	return c.frame * Vector3(x, clampf(c.win.y[0] + 1.5, c.y0 + 0.1, c.y1 - 0.1), c.z)


## The windows of the rooms and kitchens: {h, kitchen, at (the middle of the opening), n (into the room)}.
func windows() -> Array:
	var out: Array = []
	for c in curtains:
		if c.kind != "tulle":
			out.append({"h": c.h, "kitchen": c.kind == "kitchen", "at": c.frame * Vector3((c.win.c[1] - c.win.c[0]) / 2.0, (c.win.y[1] + c.win.y[2]) / 2.0, 0), "n": c.frame.basis.z})
	return out
