extends "res://tests/thing_course.gd"
## The light things of a yard hop at a step of a Brute (#256), and lie at their places after it.

func test_light_things_hop_and_heavy_ones_stay() -> bool:
	await course(0, {"crate": [[3.0, 0.0, -40.0, 0.3]], "tractor_wreck": [[-6.0, 0.0, -40.0, 0.0]]}, 10.0, 7.0, -6.0, 0.1)
	var things := land.things
	var l: TownThings.Layer = things.layers.values()[0]
	var steps := GiantSteps.new(_world)
	_world.add_child(steps)
	steps.step(Vector3(0, 0, -38), 60.0)
	t.equal(steps._hops.size(), 0, "far from the player nothing is worth it")
	steps.step(Vector3(0, 0, -38), 10.0)
	var crate := 0 if things.class_of(l, 0).kg < GiantSteps.LIGHT else 1
	t.equal(steps._hops.keys(), [int(l.ids[crate])], "the crate hops, the tractor does not")
	var h: GiantSteps.Hop = steps._hops.values()[0]
	t.check(h.high > 0.03 and h.high < 0.05 and not h.pieces.is_empty(), "3 to 5 cm: %.3f m" % h.high)
	steps._process(0.05)
	t.equal(steps._hops.size(), 1, "it is in the air")
	for i in 20:
		steps._process(0.016)
	t.equal(steps._hops.size(), 0, "it lies again")
	steps.step(Vector3(0, 0, -38), 10.0)
	things.loose.wake(l, crate)
	steps._process(0.016)
	t.equal(steps._hops.size(), 0, "a vehicle took it: the hop is over")
	steps.step(Vector3(0, 0, -38), 10.0)
	t.equal(steps._hops.size(), 0, "and what moved once hops no more")
	steps.free()
	return true
