class_name Away
extends Object
## What the war report has no line for (#113, #157): the server sends `report` after `news` to a player who was away for 2 h or more.

const NAMES := 3                    ## names in one line; the rest is a number
const DAY := 24                     ## h: the war report looks back no longer


## At most three lines; `sectors` = the module, null = this page knows no sectors.
static func lines(ev: Dictionary, sectors: Sectors) -> Array:
	var out := []
	if sectors == null or sectors.rows.is_empty():
		return out
	if int(ev.hours) > DAY and (ev.lost or ev.freed):
		out.append(I18n.text("away.long", {"d": roundi(float(ev.hours) / DAY), "lost": ev.lost.size(), "freed": ev.freed.size()}))
	var cut := _names(ev.get("cut", []), sectors)
	if cut:
		out.append(I18n.text("away.cut", {"names": cut}))
	var weak := _names([ev.weak] if ev.get("weak") else [], sectors)
	if weak:
		out.append(I18n.text("away.weak", {"names": weak}))
	return out


static func _names(ids: Array, sectors: Sectors) -> String:
	var known := ids.filter(func(id: String) -> bool: return sectors.rows.has(id)).map(func(id: String) -> String: return sectors.rows[id].name.get_slice(", ", 0))
	var rest := known.size() - NAMES
	return ", ".join(known.slice(0, NAMES)) + (" +%d" % rest if rest > 0 else "")
