extends Node
## A HUD that has only the part of the turrets.

var turrets: TurretHud
var aims: TurretAims
var said: Array = []


func note(parts: Array, _words := "") -> void:
	said.append(parts)


func feed(parts: Array) -> void:
	said.append(parts)


func hint(_action: StringName, _parts: Array = [], _text := "") -> void:
	pass


func say(words: String) -> void:
	said.append(words)
