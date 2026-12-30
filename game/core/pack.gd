class_name Pack
extends RefCounted
## The answer of a worker (web/src/pack.js): a document and binary runs [first byte, bytes].

var doc: Dictionary
var _data: PackedByteArray
var _base: int


static func open(data: PackedByteArray) -> Pack:
	if data.size() < 4:
		return null
	var pack := Pack.new()
	var size := data.decode_u32(0)
	pack._data = data
	pack._base = (4 + size + 3) & ~3
	pack.doc = JSON.parse_string(data.slice(4, 4 + size).get_string_from_utf8())
	return pack


func bytes(run: Array) -> PackedByteArray:
	var at := _base + int(run[0])
	return _data.slice(at, at + int(run[1]))


func vec3(run: Array) -> PackedVector3Array:
	return bytes(run).to_vector3_array()


func vec2(run: Array) -> PackedVector2Array:
	return bytes(run).to_vector2_array()


func colors(run: Array) -> PackedColorArray:
	return bytes(run).to_color_array()


func floats(run: Array) -> PackedFloat32Array:
	return bytes(run).to_float32_array()


func ints(run: Array) -> PackedInt32Array:
	return bytes(run).to_int32_array()


func image(entry: Dictionary) -> Image:
	var out := Image.new()
	var data := bytes(entry.run)
	var err := load_ktx(out, data) if entry.type == "image/ktx2" else out.load_png_from_buffer(data)
	if err != OK:
		push_error("pack: an image: %s" % error_string(err))
	return out


## The loader of Godot 4.7 makes an sRGB KTX2 texture 32 bits a texel and converts it to linear light in 8 bits: 4 to 8 times
## the memory, seconds of work, and twice too dark, as Compatibility wants sRGB. With the transfer function `linear` in the
## header the texels stay as they are, in a compressed format of the GPU.
static func load_ktx(out: Image, data: PackedByteArray) -> Error:
	if data.size() > 80:
		var transfer := data.decode_u32(48) + 14
		if transfer < data.size() and data[transfer] == 2:
			data[transfer] = 1
	var err := out.load_ktx_from_buffer(data)
	if err == OK and not OS.has_feature("web"):
		name_astc(out)
	return err


## On a card with ASTC (a Mac, a phone) the loader takes ASTC for a `linear` texture with alpha and calls the format "HDR". The blocks are
## plain LDR blocks. A card without the HDR extension then unpacks them to half floats, 8 bytes a texel in place of 1, and the log says
## "ASTC_4x4_HDR not supported by hardware, converting to RGBAHalf". The page tells the engine that the card has HDR (web/src/glState.js).
## Without a page the picture gets the name of what it is: the same bytes.
static func name_astc(image: Image) -> void:
	var plain: Variant = {Image.FORMAT_ASTC_4x4_HDR: Image.FORMAT_ASTC_4x4, Image.FORMAT_ASTC_8x8_HDR: Image.FORMAT_ASTC_8x8}.get(image.get_format())
	if plain != null:
		image.set_data(image.get_width(), image.get_height(), image.has_mipmaps(), plain, image.get_data())
