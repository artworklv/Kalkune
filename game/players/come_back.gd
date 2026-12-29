class_name ComeBack
extends RefCounted
## Where the own player comes back to life: in the yard, or at the nearest free strongpoint (#112). The server says it with `next` and offers
## the choice with `choice`; `respawn` tells it the wish. The page keeps the last wish. Without one, a new player comes back in the yard,
## because he knows only that place, and all others at the front.

const KEY := "k16.back"
const LATEST := 3.8                ## s after the death: the camera goes down, and the place is final

var offers := false                ## there are two places
var home := true                   ## the wish, and the place to which the camera flies
var front := ""                    ## the sector of the other place

var _asked := false                ## the wish of this device is known to the server
var _waits := false                ## the answer to the last wish is on its way


func clear() -> void:
	offers = false
	home = true
	front = ""
	_asked = false
	_waits = false


## `next` of the server. Returns what to send, {} = nothing. `fits` tells then if it is the place of the wish.
func take(ev: Dictionary, fresh_player: bool) -> Dictionary:
	offers = ev.get("choice", false)
	var here: bool = not ev.has("sec")
	if not offers:
		home = here
		_waits = false
		return {}
	if not here:
		front = ev.sec
	if not _asked:
		_asked = true
		var kept := Prefs.text(KEY)
		var yard: bool = kept == "home" if kept else fresh_player
		if yard != here:
			return _wish(yard)
	if not _waits or here == home:
		home = here
		_waits = false
	return {}


## The camera can fly to the place of the last `next`.
func fits() -> bool:
	return not _waits


## The player wants the yard or the front, now and after the next death. Returns what to send, {} = it is so already.
func choose(yard: bool) -> Dictionary:
	if not offers or yard == home:
		return {}
	Prefs.put(KEY, "home" if yard else "front")
	return _wish(yard)


func _wish(yard: bool) -> Dictionary:
	home = yard
	_waits = true
	return {"t": "respawn", "home": yard}
