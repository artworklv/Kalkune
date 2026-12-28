class_name UseKey
extends RefCounted
## Which thing the use key is for when several are in reach: the one place with this order. `usable` of a module gives `rank`; without
## one it is a thing like all others: a door, a crate, a dealer, a vehicle, and the nearest one of them wins.

const WOUNDED := 0                 ## he dies in less than a minute
const CHARGE := 1                  ## C4 to defuse
const HOLE := 2                    ## of the dead
const THING := 3
const REST := 4                    ## the flare and "ready": they reach over the whole strongpoint, so all else goes first

const SAME := 0.1                  ## m


## The best of `list` (what `usable` gave, in the order of the modules). `far` = m to the first solid thing on the view, `door` = it is a
## door. {} = the door, or nothing.
static func choose(list: Array[Dictionary], far: float, door: bool) -> Dictionary:
	var best := {}
	var rank := THING if door else REST + 1
	var nearest := far
	for found in list:
		var r: int = found.get("rank", THING)
		var d: float = found.get("dist", 0.0)
		if d <= far + SAME and (r < rank or r == rank and d <= nearest + SAME):
			best = found
			rank = r
			nearest = d
	return best


## `found` has the key before a vehicle beside the player.
static func before_vehicle(found: Dictionary) -> bool:
	return not found.is_empty() and found.get("rank", THING) < REST
