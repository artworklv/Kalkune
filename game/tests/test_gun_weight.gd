extends "res://tests/vehicle_stage.gd"
## The weight of the 14.5 mm gun (#256): the hull, the view, the dust, the echo. The shots stay where they are.

func _btr() -> Vehicle:
	await _join()
	_v.guns.weight = GunWeight.new(_world)
	return _v.list[2]


func test_the_hull_gives_way_and_the_shots_do_not() -> bool:
	var v := await _btr()
	var w: GunWeight = _v.guns.weight
	var muzzle := v.turret_point(v.kind.muzzles[0], true)
	var line := v.gun_way()
	w.shot(v, muzzle, -v.basis.z, true)
	var most := 0.0
	for i in 60:
		w.step(1.0 / 60.0, null)
		if w._hulls.has(v.c):
			most = maxf(most, rad_to_deg(w._hulls[v.c].tilt.x))
	t.check(most > 0.33 and most < 0.45, "the nose goes up by 0.4°: %.2f" % most)
	t.equal([w._hulls.size(), v.turret_point(v.kind.muzzles[0], true), v.gun_way()], [0, muzzle, line], "after 1 s it stands still, and the gun never moved")
	for i in 90:
		if i % 6 == 0:
			w.shot(v, muzzle, -v.basis.z, true)
		w.step(1.0 / 60.0, null)
		most = maxf(most, rad_to_deg(w._hulls[v.c].tilt.length()))
	t.check(most <= 1.21, "a long burst tilts it by 1.2° at most: %.2f" % most)
	return true


func test_the_view_and_its_option() -> bool:
	var v := await _btr()
	var w: GunWeight = _v.guns.weight
	for shake: int in [100, 50, 0]:
		Options.opts.shake = shake
		w.kick = 0.0
		var most := 0.0
		for i in 40:
			w.shot(v, Vector3.ZERO, -v.basis.z, true)
			most = maxf(most, w.kick)
			w.step(0.02, null)
		t.check(most <= GunWeight.MOST_KICK * shake / 100.0 + 1e-6 and (most > 0.0) == (shake > 0), "%d %%: the view jumps by %.2f°" % [shake, rad_to_deg(most)])
	Options.opts.shake = 100
	w.kick = 0.0
	w.shot(v, Vector3.ZERO, -v.basis.z, false)
	t.equal(w.kick, 0.0, "the gun of others does not move the view")
	return true


func test_the_echo_comes_from_the_nearest_house() -> bool:
	t.check(is_equal_approx(GunWeight.echo_of(10.0), 0.18) and is_equal_approx(GunWeight.echo_of(62.0), 0.35), "180 to 350 ms")
	t.check(absf(GunWeight.echo_of(45.0) - 0.262) < 0.001, "by its distance")
	return true
