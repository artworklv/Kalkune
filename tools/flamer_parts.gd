extends SceneTree
## Writes the parts of the PKP for tools/flamer.py: godot --headless --path game --script ../tools/flamer_parts.gd -- <flat arsenal.glb> <out.json>
func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var glb := Glb.open(FileAccess.get_file_as_bytes(args[0]))
	var out := {}
	for d: Dictionary in glb.nodes:
		if str(d.get("name", "")).begins_with("w_pkp_"):
			var p: Dictionary = glb.doc.meshes[int(d.mesh)].primitives[0]
			var a := glb.arrays(p)
			var row := {"p": [], "n": [], "uv": [], "i": Array(a[Mesh.ARRAY_INDEX])}
			for i in a[Mesh.ARRAY_VERTEX].size():
				var v: Vector3 = a[Mesh.ARRAY_VERTEX][i]
				var n: Vector3 = a[Mesh.ARRAY_NORMAL][i]
				var u: Vector2 = a[Mesh.ARRAY_TEX_UV][i]
				row.p.append([v.x, v.y, v.z]); row.n.append([n.x, n.y, n.z]); row.uv.append([u.x, u.y])
			out[d.name] = row
	FileAccess.open(args[1], FileAccess.WRITE).store_string(JSON.stringify(out))
	quit()
