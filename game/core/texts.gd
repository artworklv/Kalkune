class_name Texts
extends RefCounted
## The texts of the game for a module: from the module `menu`; without it the key itself with its parameters.


static func text(world: World, key: String, params := {}) -> String:
	var menu := world.module(&"menu")
	if menu:
		return menu.text(key, params)
	return key if params.is_empty() else "%s %s" % [key, " ".join(params.values().map(func(v: Variant) -> String: return str(v)))]


## A Russian name of a data file in the language of the player.
static func named(world: World, russian: String) -> String:
	var menu := world.module(&"menu")
	return menu.named(russian) if menu and menu.has_method("named") else russian


## A whole number as the language of the player writes it.
static func number(n: int) -> String:
	const NUMBERS := "res://menu/i18n.gd"
	return load(NUMBERS).number(n) if ResourceLoader.exists(NUMBERS) else str(n)
