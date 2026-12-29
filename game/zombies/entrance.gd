class_name BossEntrance
extends RefCounted
## A boss of a counter attack comes out of the ground (issue #192): what is heard, seen and felt of it. The clock is that of the
## server, so a page that comes late has no sound of the past.

const CLIMB := 3.4                 ## s, as `CLIMB_S` in src/game/capture/bosses.rs of the server
const CHEST := 2.15                ## s: from here on it can be hurt (`CHEST_S`)
const LATE := 0.5                  ## s: what was longer ago does not come any more
const FELT := 25.0                 ## m: from here on nobody feels it
const MM := 1.0 / 90.0             ## of `quake` for a mm
const EARTH := 0x3b2c1d
const DUST := 0x75634a

## s of the climb -> what comes: sound = [name, volume, rate], shake (mm of the camera beside it), chips, dust. 36 particles at most for each one; the hole
## (burrows.gd) has 5 of them.
const SHOWS := {
	ZombieKinds.BRUTE: [
		{"at": 0.0, "sound": ["z_dig", 1.0, 0.85], "shake": 9, "chips": 10, "dust": 4},
		{"at": 0.9, "sound": ["wall_debris", 0.35, 0.8], "shake": 6, "chips": 6},
		{"at": 2.0, "sound": ["boss_brute_hurt", 0.8, 0.85], "chips": 3, "dust": 2},
		{"at": 2.78, "sound": ["boss_brute_step", 1.0, 1.0], "shake": 12, "dust": 4},
	],
	ZombieKinds.GLUTTON: [
		{"at": 0.0, "sound": ["boss_glutton_idle", 1.0, 0.85], "shake": 4, "chips": 8, "dust": 3},
		{"at": 0.9, "sound": ["z_dig", 0.6, 0.75], "chips": 5},
		{"at": 1.43, "sound": ["z_fat_burst", 0.4, 0.7], "shake": 6, "chips": 6, "dust": 3},
		{"at": 1.75, "shake": 5},
		{"at": 2.9, "sound": ["boss_glutton_idle", 0.8, 0.95], "dust": 4},
	],
	ZombieKinds.SIREN: [      # she weeps (voices.gd); the ground only trickles
		{"at": 0.0, "chips": 4, "dust": 5},
		{"at": 1.2, "chips": 3, "dust": 5},
		{"at": 2.4, "chips": 2, "dust": 6},
	],
}


## Nothing hurts it yet.
static func shut(z: Zombie, now: float) -> bool:
	return z.ready > 0.0 and is_finite(now) and now < z.ready - CLIMB + CHEST


## It stands and hunts.
static func over(z: Zombie, now: float) -> bool:
	return z.ready <= 0.0 or not is_finite(now) or now >= z.ready


## The part of its climb since the last frame; `now` = the time of the server.
static func step(z: Zombie, now: float, effects: ZombieEffects) -> void:
	if z.ready <= 0.0 or not is_finite(now) or not SHOWS.has(z.k):
		return
	var since := now - (z.ready - CLIMB)
	var list: Array = SHOWS[z.k]
	while z.scene < list.size() and since >= list[z.scene].at:
		var show: Dictionary = list[z.scene]
		z.scene += 1
		if since - show.at < LATE:
			_show(z, show, effects)


static func _show(z: Zombie, show: Dictionary, effects: ZombieEffects) -> void:
	var at := z.draw
	if show.has("sound"):
		effects.sound(show.sound[0], at, show.sound[1], 0.0, show.sound[2])
	if show.has("shake") and not Options.opts.still and not effects.rides():
		var near := 1.0 - at.distance_to(effects.ears()) / FELT
		if near > 0.0:
			effects.quake(effects.ears(), show.shake * MM * near)
	# over the ground: half of a ball round its feet would be under it
	if show.has("chips"):
		effects.particles({"n": show.chips, "p": at + Vector3(0, 0.45, 0), "jitter": 0.45, "dir": Vector3.UP, "cone": 0.8, "speed": [2.0, 5.0], "tile": ZombieEffects.Tile.CHIP, "color": EARTH, "size": 0.1, "life": 1.5, "gravity": 1.0, "drag": 0.4,
			"hold": true, "floor": at.y})
	if show.has("dust"):
		effects.particles({"n": show.dust, "p": at + Vector3(0, 0.5, 0), "jitter": 0.5, "spread": 1.6, "tile": ZombieEffects.Tile.SMOKE, "color": DUST, "alpha": 0.5, "size": [0.5, 1.9], "life": 1.4, "drag": 2.0})
