extends RefCounted
## The models of the sandbag walls: what #124 builds on, and the sizes that the server counts with (data/prices.json of the server).

const HEIGHTS: Array[float] = [1.10, 1.10, 0.55, 1.45]
const PARTS: Array[float] = [1.0, 1.0, 0.67, 0.35]

var t: Object


func _triangles(mesh: Mesh) -> int:
	return mesh.surface_get_array_index_len(0) / 3


func test_the_sacks_have_their_size_and_level() -> bool:
	var sacks: Sacks = await Sacks.open(t)
	for shape in Sacks.SHAPES.size():
		for level in 2:
			var mesh := sacks.sack(shape, level)
			var box := mesh.get_aabb()
			t.check(_triangles(mesh) <= [420, 120][level], "%s %d: %d triangles" % [Sacks.SHAPES[shape], level, _triangles(mesh)])
			t.check(absf(box.position.y) < 0.02 or shape == 2, "%s %d stands on its origin: %s" % [Sacks.SHAPES[shape], level, box])
	var flat := sacks.sack(0, 0).get_aabb().size
	t.check(flat.distance_to(Vector3(0.54, 0.20, 0.32)) < 0.015, "a sack is 0.54 x 0.20 x 0.32 m: %s" % flat)
	t.check(sacks.sack(1, 0).get_aabb().end.x > sacks.sack(0, 0).get_aabb().end.x + 0.05, "the ear is at +x")
	t.check(sacks.sack(2, 0).get_aabb().position.y < -0.01, "the end of sack_c hangs down")
	return true


func test_a_far_piece_is_as_high_as_the_server_says() -> bool:
	var sacks: Sacks = await Sacks.open(t)
	for kind in Sacks.KINDS.size():
		for stage in Sacks.STAGES:
			var mesh := sacks.piece(kind, stage)
			var high := HEIGHTS[kind] * PARTS[stage] if stage < 4 else 0.20
			t.check(absf(mesh.get_aabb().end.y - high) < 0.04, "%s %d: %.2f m high, not %.2f" % [Sacks.KINDS[kind], stage, mesh.get_aabb().end.y, high])
			t.check(_triangles(mesh) <= 90, "%s %d: %d triangles" % [Sacks.KINDS[kind], stage, _triangles(mesh)])
			t.check(mesh.surface_get_material(0) == sacks.far_material, "%s %d has the far material" % [Sacks.KINDS[kind], stage])
	return true


func test_the_textures_are_small() -> bool:
	var sacks: Sacks = await Sacks.open(t)
	var bytes := 0
	for material: ShaderMaterial in [sacks.near_material, sacks.far_material]:
		for map: String in ["albedo_map", "normal_map", "packed_map"]:
			var image: Image = (material.get_shader_parameter(map) as Texture2D).get_image()
			t.check(image.get_width() == (512 if material == sacks.near_material else 256), "%s of %s: %d px" % [map, material.resource_name, image.get_width()])
			bytes += image.get_data_size()
	t.check(bytes < 3_000_000, "the textures take %d bytes" % bytes)
	return true
