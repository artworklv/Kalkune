class_name KitTexts
## The English texts of the wheel and the inventory while the module `menu` (it has all languages) is not in the project.

static var _data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://weapons/kit_texts.json"))


static func text(key: String, params := {}) -> String:
	return str(_data.texts.get(key, key)).format(params)


static func named(title: String) -> String:
	return _data.names.get(title.to_lower(), title)
