class_name Wars
extends RefCounted
## The records of the wars that are over (#162), the oldest first, as the server writes them: {n, won, start, end, since, play, gate, tries, freed,
## lost, held, saved, dead, commanders, long {sec, s}, who [names], people [{en, lv, ru}]}. The browser keeps them, so the first page can show them.
## And the pictures of that page.

const STORE := "k16.wars"
const MOST := 10
const FILE := "wars.webp"         ## 2 pictures of 240 x 136, below them 7 of 120 x 68, in the style of the first page
const PARTS: Dictionary[String, Rect2i] = {
	"won": Rect2i(0, 0, 240, 136), "lost": Rect2i(240, 0, 240, 136),
	"gate": Rect2i(0, 136, 120, 68), "stand": Rect2i(120, 136, 120, 68), "people": Rect2i(240, 136, 120, 68), "losses": Rect2i(360, 136, 120, 68),
	"fallen": Rect2i(0, 204, 120, 68), "peace": Rect2i(120, 204, 120, 68), "journal": Rect2i(240, 204, 120, 68),
}
const SHARP := 4
const AGAIN := 30000              ## ms after a fault of the network

static var _list: Array = []
static var _loaded := false
static var _sheet: Image
static var _pictures: Dictionary[String, Texture2D] = {}
static var _asked := false
static var _not_before := 0


static func list() -> Array:
	if not _loaded:
		_loaded = true
		var saved: Variant = Prefs.table(STORE).get("wars", [])
		_list = saved.filter(func(r: Variant) -> bool: return r is Dictionary and r.has("n") and r.has("end")) if saved is Array else []
	return _list


## The list of the server is the whole truth.
static func keep(wars: Array) -> void:
	_loaded = true
	_list = wars.slice(-MOST)
	Prefs.put(STORE, JSON.stringify({"wars": _list}) if _list else "")


static func add(record: Dictionary) -> void:
	keep(list().filter(func(r: Dictionary) -> bool: return r.n != record.n) + [record])


static func load_pictures() -> void:
	if _asked or Time.get_ticks_msec() < _not_before:
		return
	_asked = true
	var bytes: PackedByteArray = await Files.fetch("models/ui/" + FILE) if OS.has_feature("web") else FileAccess.get_file_as_bytes(ProjectSettings.globalize_path("res://").path_join("../data/ui/" + FILE))
	var image := Image.new()
	if bytes.is_empty() or image.load_webp_from_buffer(bytes) != OK:
		_asked = false
		_not_before = Time.get_ticks_msec() + AGAIN
		return
	image.convert(Image.FORMAT_RGB8)
	_sheet = image


static func ready() -> bool:
	return _sheet != null


## null = not loaded yet.
static func picture(id: String) -> Texture2D:
	if not _pictures.has(id) and _sheet:
		var part := _sheet.get_region(PARTS[id])
		part.resize(PARTS[id].size.x * SHARP, PARTS[id].size.y * SHARP, Image.INTERPOLATE_NEAREST)
		part.generate_mipmaps()
		_pictures[id] = ImageTexture.create_from_image(part)
	return _pictures.get(id)


# ---------------------------------------------------------------- the words of a record

static func date(unix: float) -> String:
	var d := Time.get_datetime_dict_from_unix_time(int(unix) + int(Time.get_time_zone_from_system().bias) * 60)
	return "%02d.%02d.%d" % [d.day, d.month, d.year]


static func days(r: Dictionary) -> int:
	return maxi(1, ceili((float(r.end) - float(r.start)) / 86400.0))


static func title(r: Dictionary) -> String:
	return I18n.text("wars.won" if r.get("won", false) else "wars.lost", {"n": int(r.n)})
