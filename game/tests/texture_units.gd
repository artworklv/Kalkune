extends SceneTree
## The textures of each material that is drawn after the opaque things (a pane, smoke, water), counted from the text of its shader.
## `godot --headless --path game --script res://tests/texture_units.gd [-- ssr …]`; ends with 1 when a material has more than `MOST`.
## The words after `--` are options of the page Graphics that are off at the start: they are switched on first.
##
## The engine gives the textures of a material the units 0, 1, 2, … and its own ones the last units that a program may have. A Mac and
## Direct3D give a program 16, and the depth of the picture has the 7th unit from the end: unit 9. The engine binds the depth once, before all
## transparent things. So a transparent material with 10 textures puts its last one over the depth, and smoke behind it has straight cuts.
## The page gets round this (web/src/glState.js), a run without a page cannot.
##
## Counted: each `uniform sampler…` and `global uniform sampler…` of the text after its `#include` and `#if` lines, without the pictures of
## the screen and the depth, which are of the engine. Looked at: each shader file of the project and each material of a node of the game
## after the effects of `EFFECTS`. A material that a module makes later than that is not in the list.

const MOST := 9
const EFFECTS: Array[String] = ["c4", "heat", "frag"]
const OF_ENGINE: Array[String] = ["hint_screen_texture", "hint_depth_texture", "hint_normal_roughness_texture"]

var _seen: Dictionary[Shader, String] = {}        ## where it was found first
var _plain: Dictionary[String, int] = {}          ## the materials of the engine: textures -> how many


func _initialize() -> void:
	await process_frame
	var world: World = await load("res://tests/app.gd").open(self)
	var options := {}
	for word in OS.get_cmdline_user_args():
		options[word] = true
	world.module(&"environment").set_graphics(options)
	var fx := world.module(&"fx")
	var eye := world.player.camera.global_position
	for i in EFFECTS.size():
		fx.blast(eye + Vector3(4.0 + 3.0 * i, 0.5, -6.0), EFFECTS[i], "", Vector3.UP, Vector3.FORWARD)
	await create_timer(1.5).timeout
	_files("res://")
	_nodes(root)
	var rows: Array[Array] = []
	for shader in _seen:
		var row := count(shader.code)
		if row.spatial:
			rows.append([row.textures, row.transparent, row.depth, _seen[shader]])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0] if a[0] != b[0] else str(a[3]) < str(b[3]))
	var bad := 0
	print("units: %d shaders; textures, drawn after the opaque things, reads the depth or the screen, where" % rows.size())
	for row in rows:
		var over: bool = row[1] and row[0] > MOST
		bad += int(over)
		if row[1] or row[0] > MOST:
			print("units: %2d  %s  %s  %s%s" % [row[0], "transparent" if row[1] else "opaque     ", "depth" if row[2] else "     ", row[3], "  OVER %d" % MOST if over else ""])
	print("units: the materials of the engine (StandardMaterial3D): %s" % [_plain])
	print("units: %d transparent materials have more than %d textures" % [bad, MOST])
	quit(1 if bad else 0)


func _files(dir: String) -> void:
	for file in ResourceLoader.list_directory(dir):
		if file.ends_with("/"):
			_files(dir + file)
		elif file.ends_with(".gdshader"):
			_keep(load(dir + file), dir + file)


func _nodes(node: Node) -> void:
	if node is GeometryInstance3D:
		var at := str(node.get_path())
		_take(node.material_override, at)
		_take(node.material_overlay, at)
		var mesh: Mesh = node.mesh if node is MeshInstance3D else node.multimesh.mesh if node is MultiMeshInstance3D and node.multimesh else null
		for s in mesh.get_surface_count() if mesh else 0:
			_take(mesh.surface_get_material(s), at)
			if node is MeshInstance3D:
				_take(node.get_surface_override_material(s), at)
		if node is GPUParticles3D:
			for pass_index in node.draw_passes:
				var drawn: Mesh = node.get_draw_pass_mesh(pass_index)
				for s in drawn.get_surface_count() if drawn else 0:
					_take(drawn.surface_get_material(s), at)
	for child in node.get_children():
		_nodes(child)


func _take(material: Material, at: String) -> void:
	while material:
		if material is ShaderMaterial and material.shader:
			_keep(material.shader, "%s (%s)" % [material.resource_name, at] if material.resource_name else at)
		elif material is BaseMaterial3D:
			var n := plain(material)
			var key := "%d%s" % [n, " transparent" if material.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED else ""]
			_plain[key] = _plain.get(key, 0) + 1
		material = material.next_pass


func _keep(shader: Shader, at: String) -> void:
	if not _seen.has(shader):
		_seen[shader] = at


## The textures of a material of the engine: 3 always, and those of each part that is on.
static func plain(m: BaseMaterial3D) -> int:
	var n := 3
	for part: StringName in [&"emission_enabled", &"normal_enabled", &"rim_enabled", &"clearcoat_enabled", &"anisotropy_enabled", &"ao_enabled", &"heightmap_enabled",
			&"subsurf_scatter_enabled", &"backlight_enabled", &"refraction_enabled"]:
		n += int(m.get(part))
	return n + (3 if m.detail_enabled else 0)


## {spatial, textures, transparent, depth} of the text of a shader.
static func count(code: String) -> Dictionary:
	var text := flat(code, {})
	var out := {"spatial": RegEx.create_from_string("shader_type\\s+spatial").search(text) != null, "textures": 0, "depth": false}
	var uniform := RegEx.create_from_string("uniform\\s+(?:(?:lowp|mediump|highp)\\s+)?\\w*sampler\\w+\\s+\\w+\\s*(?:\\[\\s*(\\d+)\\s*\\])?([^;]*);")
	for found in uniform.search_all(text):
		if OF_ENGINE.any(func(hint: String) -> bool: return found.get_string(2).contains(hint)):
			out.depth = true
		else:
			out.textures += maxi(1, found.get_string(1).to_int())
	var mode := RegEx.create_from_string("render_mode([^;]*);").search(text)
	var blends := mode != null and RegEx.create_from_string("blend_(add|sub|mul|premul_alpha)|depth_draw_never").search(mode.get_string(1)) != null
	var alpha := RegEx.create_from_string("\\bALPHA\\s*[-+*/]?=[^=]").search(text) != null
	var cut := RegEx.create_from_string("\\bALPHA_(SCISSOR_THRESHOLD|HASH_SCALE)\\s*=").search(text) != null
	out.transparent = blends or out.depth or (alpha and not cut)
	return out


## The text without comments, with its `#include` files, and without the lines that an `#if` leaves out.
static func flat(code: String, defined: Dictionary) -> String:
	code = RegEx.create_from_string("/\\*[\\s\\S]*?\\*/|(?<!:)//[^\\n]*").sub(code, "", true)
	var out := PackedStringArray()
	var open: Array[Array] = []      # of each `#if`: [the lines count, one branch was taken, the lines counted outside]
	var on := true
	var name := RegEx.create_from_string("defined\\s*\\(?\\s*(\\w+)\\s*\\)?")
	for line in code.split("\n"):
		var word := line.strip_edges()
		if not word.begins_with("#"):
			if on:
				out.append(line)
			continue
		var parts := word.substr(1).strip_edges().split(" ", false, 1)
		var rest := parts[1].strip_edges() if parts.size() > 1 else ""
		match parts[0]:
			"include":
				if on:
					out.append(flat(FileAccess.get_file_as_string(rest.trim_prefix("\"").trim_suffix("\"")), defined))
			"define":
				if on:
					defined[rest.get_slice(" ", 0).get_slice("(", 0)] = true
			"undef":
				if on:
					defined.erase(rest)
			"ifdef", "ifndef", "if":
				var yes := defined.has(rest) if parts[0] == "ifdef" else not defined.has(rest) if parts[0] == "ifndef" else _holds(rest, defined, name)
				open.append([on and yes, on and yes, on])
				on = on and yes
			"elif":
				var yes: bool = open[-1][2] and not open[-1][1] and _holds(rest, defined, name)
				open[-1][1] = open[-1][1] or yes
				on = yes
			"else":
				on = open[-1][2] and not open[-1][1]
			"endif":
				on = open.pop_back()[2]
	return "\n".join(out)


## `defined(A) || !defined(B)` of an `#if`.
static func _holds(text: String, defined: Dictionary, name: RegEx) -> bool:
	for found in name.search_all(text):
		text = text.replace(found.get_string(0), "true" if defined.has(found.get_string(1)) else "false")
	var e := Expression.new()
	if e.parse(text.replace("||", " or ").replace("&&", " and ").replace("!", " not ")) != OK:
		push_error("texture_units: cannot read #if %s" % text)
		return true
	return bool(e.execute())
