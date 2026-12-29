class_name AssaultResult
extends RefCounted
## What an assault leaves for the player: the card of the event `assault_end`, and the line for a witness who left in time.

const MOST := 6                    ## players on the card


## The lines of the card. `ev` = {sec, won, why, waves, time, left, boss, players: [{id, kills, closed}], pay}; `name_of(id)` = the name of a player.
static func lines(ev: Dictionary, name_of: Callable) -> Array[String]:
	var out: Array[String] = []
	if not ev.has("players") or ev.get("why") == "feint":
		return out                    # a server of before, or they went back
	var time := int(ev.get("time", 0))
	var clock := I18n.text("war.card.time", {"t": "%d:%02d" % [time / 60, time % 60]})
	if ev.won:
		out.append("%s   %s" % [I18n.text("war.card.waves", {"n": int(ev.get("waves", 0))}), clock])
		var list: Array = ev.players.duplicate()
		list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.kills > b.kills)
		for p: Dictionary in list.slice(0, MOST):
			out.append(I18n.text("war.card.player", {"who": name_of.call(int(p.id)), "k": int(p.kills), "c": int(p.get("closed", 0))}))
		if ev.get("boss") != null:
			out.append(I18n.text("war.card.boss", {"name": I18n.text("z." + ZombieKinds.KINDS[int(ev.boss)].id)}))
	else:
		out.append("%s   %s" % [clock, I18n.text("war.card.left", {"n": int(ev.get("left", 0))})])
	if int(ev.get("pay", 0)) > 0:
		out.append(I18n.text("war.card.pay", {"n": int(ev.pay)}))
	return out


## He saw the assault from near, left alive, and the sector fell without him.
static func is_witness(ev: Dictionary, own: int, saw: bool, here: bool, alive: bool) -> bool:
	return ev.has("players") and not ev.won and saw and not here and alive and not ev.players.any(func(p: Dictionary) -> bool: return int(p.id) == own)
