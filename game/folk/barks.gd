class_name Barks
extends RefCounted
## The lines of the squads (#136) in the language of the player. The server sends `say {k, a}`: k = the rule and the number of its text in
## menu/lang/barks.json (a copy of data/barks.json of the server, tools/squad_data.mjs), a = the values {n, s, w, p}.

const HELP: Array[String] = ["falls", "dies", "shaken", "r_weak", "r_lost"]
const GLAD: Array[String] = ["lift", "thanks", "comes", "helps", "ammo_given", "front", "o_back", "o_front", "o_repair", "o_watch", "load_ok"]

static var data: Dictionary = (load("res://menu/lang/barks.json") as JSON).data
static var _rules: Dictionary[String, Dictionary] = {}


static func _static_init() -> void:
	for rule: Dictionary in data.rules:
		_rules[rule.k] = rule


static func has(ev: Dictionary) -> bool:
	return ev.get("k") is String


static func rule_of(key: String) -> Dictionary:
	return _rules.get(key.get_slice(".", 0) + "." + key.get_slice(".", 1), {})


## The text of `say`; a line of a newer server that this page does not know is "". `place` = the name of a sector by its id.
static func text(ev: Dictionary, place: Callable) -> String:
	if not has(ev):
		return str(ev.get("text", ""))
	var rule := rule_of(ev.k)
	var i := int(String(ev.k).get_slice(".", 2))
	if rule.is_empty() or i < 0 or i >= rule.t.size():
		return ""
	var line: Dictionary = rule.t[i]
	var a: Dictionary = ev.a if ev.get("a") is Dictionary else {}
	var side: Dictionary = data.sides.get(str(a.get("s", "")), {})
	var values := {"n": a.get("n", ""), "w": a.get("w", ""), "s": side.get(I18n.language, ""), "p": place.call(str(a.p)) if a.get("p") else ""}
	var out := I18n._fill(line.get(I18n.language, line.en), values)
	return out.substr(0, 1).to_upper() + out.substr(1)


## The shout that fits: call_shout, call_relief, call_pain, or "" = calm words.
static func voice(ev: Dictionary) -> String:
	var event: String = rule_of(ev.k).get("e", "") if has(ev) else ""
	if event in HELP:
		return "call_pain"
	if event in GLAD:
		return "call_relief"
	return "call_shout" if data.events.get(event, {}).get("danger", false) else ""
