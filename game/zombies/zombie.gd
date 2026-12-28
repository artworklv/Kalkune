class_name Zombie
extends RefCounted
## What this page knows of one zombie of the server.

var id: int
var k: int                           ## its kind
var kind: Dictionary                 ## ZombieKinds.KINDS[k]
var look: int                        ## the random number of the server
var position: Vector3                ## of the simulation (own) …
var draw: Vector3                    ## … and on the screen
var yaw := 0.0
var velocity := Vector3.ZERO
var hp: float
var most: float
var lost := 0
var own: int                         ## the player whose page moves it
var target := 0                      ## the survivor that it hunts (module `folk`), 0 = the players
var name := ""                       ## who it was
var tag: Label3D
var deep := false                    ## it sleeps, and only the server wakes it
var how: int
var burrow := 0                       ## the hole that it climbs out of, 0 = none
var up := 0.0                        ## the time of the server when its climb starts, 0 = when this page shows it
var leads := false                   ## the first hand of a wave
var stops: Array = []                ## s after `up`: hits that stopped its climb, from the server
var turned := INF                    ## … and the moment when it lost an arm in the ground
var climb: ZombieClimb               ## how it comes out of the ground, null = it is out
var since := 0.0                     ## s of the climb, of one without `up`
var soil_in := 0.0                   ## s to the next crumbs that fall off
var hole: Transform3D                ## the middle of its hole on the ground of this page
var mode := ZombieKinds.Mode.WALK
var shown := -1                      ## the mode whose clips run
var body: ZombieBody
var track := Track.new()
var way := PackedFloat32Array()      ## the next places to the player, 5 numbers each: x, y, z, door or −1, m that are left
var way_at := 0
var rage := false

# the simulation (brain.gd)
var time := 0.0                      ## s of the present mode
var wait := 0.0                      ## s that no step used yet
var fall := 0.0
var landed := false                  ## it stood on the ground of this page once
var land_at := 0.0                   ## the next look for that ground
var cooldown := 0.0
var special := 0.0
var attack := {}                     ## {clip, a, hit, dur, t, done, then}
var sees := false
var look_in := 0.0
var stuck := {"x": 0.0, "z": 0.0, "t": 0.0}
var side := 0.0
var side_time := 0.0
# at a door (doors.gd): s until it asks again for a place there, its place, the door of it
var ask_in := 0.0
var place := Vector3.ZERO
var place_in := 0.0
var place_door := -1
var hop := {}                        ## {a, b, t, dur, up, hit}
var course := Vector3.ZERO           ## of a charge
var hit_one := false
var rammed := false
var walk: String
var pace := 1.0
var woke := false
var fresh := true

# the sounds
var voice_in := 0.0
var walked := 0.0


func _init(e: Dictionary) -> void:
	id = int(e.id)
	k = int(e.k)
	kind = ZombieKinds.KINDS[k]
	look = int(e.v)
	position = Vector3(e.p[0], e.p[1], e.p[2])
	draw = position
	yaw = e.yaw
	hp = e.hp
	most = e.max
	lost = int(e.get("lost", 0))
	own = int(e.own)
	target = int(e.get("tgt", 0))
	name = str(e.get("name", ""))
	deep = e.get("deep", false)
	how = int(e.how)
	burrow = int(e.get("b", 0))
	up = e.get("up", 0.0)
	leads = e.get("h1", false)
	stops = e.get("hold", [])
	turned = e.get("back", INF)
	mode = [ZombieKinds.Mode.WALK, ZombieKinds.Mode.RISE, ZombieKinds.Mode.DEAD, ZombieKinds.Mode.HIDDEN, ZombieKinds.Mode.HIDDEN][how]
	if mode == ZombieKinds.Mode.WALK and crawls():
		mode = ZombieKinds.Mode.CRAWL
	walk = kind.walk.pick_random()
	pace = randf_range(0.88, 1.12)
	wait = randf() / 30.0
	cooldown = randf_range(0.0, 0.5)
	look_in = randf() * 0.2
	special = randf_range(3.0, 7.0)
	voice_in = randf_range(0.5, 6.0)
	stuck.x = position.x
	stuck.z = position.z
	track.reset(position, yaw)


func crawls() -> bool:
	return kind.has("low") or lost & ZombieKinds.LEGS != 0


func boss() -> bool:
	return kind.has("boss")


func height() -> float:
	return kind.h
