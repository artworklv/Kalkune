extends RefCounted
## The colours of the KTX2 textures on their 2 ways into the game: as a Pack or flat GLB, and through GLTFDocument. The numbers
## come from the transcoder of Basis Universal (three.js, basis_transcoder.js): the mean colour of the largest mip level.

const NEAR := 0.012
const STAIR := Color(0.5535, 0.6427, 0.6136)
const STAIR_N := Color(0.5000, 0.5000, 0.9994)
const BODY := Color(0.3770, 0.2852, 0.2213)
const BODY_N := Color(0.4975, 0.5013, 0.9893)

var t: Object


func _mean(image: Image) -> Color:
	var copy: Image = image.duplicate()
	if copy.is_compressed():
		copy.decompress()
	copy.convert(Image.FORMAT_RGBA8)
	var sum := Vector3.ZERO
	var step := 3                         # texels: enough for a mean
	var n := 0
	for y in range(0, copy.get_height(), step):
		for x in range(0, copy.get_width(), step):
			var c := copy.get_pixel(x, y)
			sum += Vector3(c.r, c.g, c.b)
			n += 1
	return Color(sum.x / n, sum.y / n, sum.z / n)


func _same(image: Image, expected: Color, label: String) -> void:
	var c := _mean(image)
	t.check(absf(c.r - expected.r) < NEAR and absf(c.g - expected.g) < NEAR and absf(c.b - expected.b) < NEAR, "%s: expected %s, got %s" % [label, expected, c])
	t.check(image.is_compressed(), "%s: a compressed format, got %d" % [label, image.get_format()])


func test_the_site_has_the_colours_of_its_files() -> bool:
	var pack := Pack.open(FileAccess.get_file_as_bytes("res://../build/site/models"))
	for m: Dictionary in pack.doc.materials:
		if m.name == "k16_stairpaint":
			_same(pack.image(pack.doc.images[int(m.map.image)]), STAIR, "the paint of the stairs")
			_same(pack.image(pack.doc.images[int(m.normal.image)]), STAIR_N, "its normal map")
			return true
	return false


func test_a_model_of_gltf_document_has_them_too() -> bool:
	var state := GLTFState.new()
	t.equal(GLTFDocument.new().append_from_buffer(FileAccess.get_file_as_bytes("res://../build/scene/zombies_glutton.glb"), "", state), OK, "the model loads")
	var m: BaseMaterial3D = state.materials[0]
	_same(m.albedo_texture.get_image(), BODY, "the skin of a zombie")
	_same(m.normal_texture.get_image(), BODY_N, "its normal map")
	return true
