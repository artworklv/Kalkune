class_name ShellSound
extends RefCounted
## The sounds of an artillery strike: which take, when and from where. Pure rules; the caller gives them to the module `audio`.
##
## The flight, each frame until it played or the shell is down:
##     var p := ShellSound.plan(audio.ears(), impact, at, now)
##     if p.title and now >= p.start: audio.far(p.title, p.place, p.heard)
## Take `far` for it, not `play`: `play` changes the speed of each take by up to 5 %, so a whistle of 3 s would end 0.15 s beside its
## blast. The blast itself: audio.blast("arty", impact) at the time `at`.
##
## The sound that a shell makes just before it hits starts at the same place and time as the sound of its blast, so both reach the
## ears together, distance / 343 m/s after the flash. So a take ends when the impact is HEARD: at 400 m the whistle goes on for 1.2 s
## after the flash, and the thump cuts it. `far` and `play` add the way to the ears by themselves. `place` is as far away as the
## impact, so this way is the same for the flight and for the blast, and the start is only `at` minus the length of the take.
##
## A shell of 122 mm comes down at about the speed of sound. Near the impact all its noise arrives at once: short, late, violent. The
## farther the ears are from the line of its flight, the longer they hear it pass.

const SPEED := 343.0                    ## m/s, as in audio.gd
const TAKES: Array[String] = ["arty_in_far", "arty_in_mid", "arty_in_near"]
const LENGTH: Array[float] = [3.0, 1.8, 0.7]      ## s: of these files (tools/shell_sounds.py)
const FROM: Array[float] = [250.0, 80.0, 0.0]     ## m from the ears to the impact: the nearest place of each take
const FADE: Array[float] = [1200.0, 1600.0]       ## m: the whistle gets lost
const LATE := 0.1                       ## s: a take may start so late; the blast covers its end. Longer than a frame
const RISE := deg_to_rad(40.0)          ## a shell comes from above the place that it hits
const REPORT := "arty_far"
const REPORT_NEAR := 40.0               ## m: the least way to the place of a report

static var _mix: Dictionary = (load("res://audio/mix.json") as JSON).data.mix


## The arrival of a shell that hits `impact` at the time `at` (s, the clock of `now`), for ears at `listener`:
## `title` = the take, "" = nothing is heard (too far, or too late); `start` = the time to give it to the module `audio`; `place` = where
## it comes from; `volume` = a part of the volume of the table (the `level` of `audio.play`); `heard` = the volume at the ears, for `audio.far`.
## Ears that move get the take of their place until it starts. If its time is over (they came nearer, or the page came late), the next
## shorter take is still in time.
static func plan(listener: Vector3, impact: Vector3, at: float, now: float) -> Dictionary:
	var d := listener.distance_to(impact)
	var place := listener + _from(impact - listener) * d
	var volume := 1.0 - smoothstep(FADE[0], FADE[1], d)
	var kind := 0
	while d < FROM[kind]:
		kind += 1
	if volume > 0.0:
		for i in range(kind, mini(kind + 2, TAKES.size())):      # not two shorter: nobody hears the air tear at 400 m
			var start := at - LENGTH[i]
			if now <= start + LATE:
				var row: Array = _mix[TAKES[i]]
				return {"title": TAKES[i], "start": start, "place": place, "volume": volume, "heard": row[0] * row[1] / maxf(row[1], d) * volume}
	return {"title": "", "start": at, "place": place, "volume": 0.0, "heard": 0.0}


## One report of the battery, heard `seconds` after the call: audio.far(r.title, r.place, r.heard). `direction` = the way from the ears to
## the guns. `far` delays a sound by its way, so the place is that way off: 14.6 s = the true 5 km. The volume does not follow
## the place, because the guns stand where they stand.
static func battery(listener: Vector3, direction: Vector3, seconds: float) -> Dictionary:
	return {"title": REPORT, "place": listener + direction.normalized() * maxf(REPORT_NEAR, seconds * SPEED), "heard": float(_mix[REPORT][0])}


## The direction to the sky above a place that lies `way` from the ears.
static func _from(way: Vector3) -> Vector3:
	var flat := Vector3(way.x, 0, way.z)
	return flat.normalized() * cos(RISE) + Vector3.UP * sin(RISE) if flat.length() > 1.0 else Vector3.UP
