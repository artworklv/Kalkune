extends RefCounted
## glb.gd against the real models of build/flat.

var t: Object


func test_house_16_has_all_its_parts() -> bool:
	var glb := Glb.open(FileAccess.get_file_as_bytes("res://../build/flat/k16.glb"))
	t.check(glb != null, "k16.glb opens")
	var kinds := {"solid": 0, "pane": 0, "door": 0}
	for n: Dictionary in glb.nodes:
		var kind: String = String(n.get("name", "")).get_slice("_", 0)
		if kinds.has(kind):
			kinds[kind] += 1
	t.check(kinds.solid > 200 and kinds.pane > 1500 and kinds.door > 1000, "cells, panes and doors: %s" % kinds)
	var bounds := AABB()
	for i: int in glb.roots():
		var n: Dictionary = glb.nodes[i]
		if String(n.get("name", "")).begins_with("solid__") and n.has("mesh"):
			bounds = bounds.merge(glb.transform(n) * glb.mesh(int(n.mesh)).get_aabb())
	t.check(bounds.has_point(Vector3(60, 14, 9)), "house 16 stands at the origin: %s" % bounds)
	return true


func test_materials_have_their_textures() -> bool:
	var glb := Glb.open(FileAccess.get_file_as_bytes("res://../build/flat/kvartal.glb"))
	var with_texture := 0
	for i in glb.doc.materials.size():
		var m := glb.material(i)
		if m.albedo_texture:
			with_texture += 1
			t.check(m.albedo_texture.get_width() > 0, "%s has pixels" % m.resource_name)
	t.check(with_texture > 0, "kvartal.glb has textures")
	return true


func test_no_glb() -> bool:
	t.check(Glb.open("<html>not found, a page of the host</html>".to_utf8_buffer()) == null, "a page is no model")
	t.check(Glb.open(PackedByteArray()) == null, "an empty answer is no model")
	return true
