class_name Ledge
extends RefCounted
## What a gun lies on and what a player climbs over: the sill of a window (module `glass`) or the top of a sandbag wall (module `works`). Both answer
## with the same keys (`glass.window_at`); a wall has `work` = its number, and its own `near`, `lean`, `turn`, `up_s` and `through_s`.
## A low fence or any other thin low thing has `fence`: rays find it by its form (`Fence`), a name or a list is not needed.


## The nearer one in front of a player on foot, {} = none.
static func at(world: World, feet: Vector3, forward: Vector3) -> Dictionary:
	var glass := world.module(&"glass")
	var works := world.module(&"works")
	var window: Dictionary = glass.window_at(feet, forward) if glass and glass.has_method("window_at") else {}
	var wall: Dictionary = works.rest_at(feet, forward) if works and works.has_method("rest_at") else {}
	if window.is_empty() and wall.is_empty():
		return Fence.at(world, feet, forward)
	return wall if window.is_empty() or wall and wall.dist < window.dist else window


## `out` m behind the glass or the middle of the wall, `lat` m along it, `up` m over it.
static func point(world: World, win: Dictionary, out: float, lat: float, up: float) -> Vector3:
	if not (win.has("work") or win.has("fence")):
		return world.module(&"glass").window_point(win, out, lat, up)
	var p: Vector3 = win.centre + win.along * lat + win.out * out
	return Vector3(p.x, win.sill + up, p.z)


## A hole took the window, or the wall lost a row. No gun lies on a fence.
static func gone(world: World, win: Dictionary) -> bool:
	return world.module(&"works").rest_gone(win) if win.has("work") else world.module(&"glass").window_gone(win)


## The body or the barrel goes through the glass; a wall has none.
static func smash(world: World, win: Dictionary, up: float) -> void:
	if not (win.has("work") or win.has("fence")):
		var glass := world.module(&"glass")
		glass.smash(win, glass.window_point(win, 0.0, win.lat, up), win.out)
