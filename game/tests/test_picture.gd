extends RefCounted
## The size of the 3D picture (game/environment/picture_size.gd): it follows the graphics card and not the processor.

var t: Object


## Plays `seconds` with the display at 60 Hz: the card needs `card` ms for the whole canvas, the page `page` ms. `tells`: 1 = the browser gives
## the time of the card, 0 = it has no answer, -1 = it cannot. Gives the size at the end.
func _play(size: PictureSize, seconds: float, card: float, page: float, tells := 1) -> float:
	var end := seconds
	while end > 0.0:
		var need := card * size.scale * size.scale
		var frame := maxf(1000.0 / 60.0, maxf(need, page)) / 1000.0
		size.step(frame, 1.0, true, func() -> Array: return [need if tells > 0 else float(tells), page])
		end -= frame
	return size.scale


func test_a_slow_card_makes_the_picture_smaller_and_it_comes_back() -> bool:
	for tells: int in [1, 0, -1]:
		var size := PictureSize.new()
		t.equal(_play(size, 10.0, 8.0, 8.0, tells), 1.0, "a fast card, %d" % tells)
		var slow := _play(size, 60.0, 25.0, 8.0, tells)
		t.check(slow < 0.9 and 25.0 * slow * slow < PictureSize.LATE, "a slow card, %d: %.2f" % [tells, slow])
		t.equal(_play(size, 120.0, 8.0, 8.0, tells), 1.0, "the card has time again, %d" % tells)
		t.equal(_play(size, 60.0, 200.0, 8.0, tells), PictureSize.LEAST, "a very slow card, %d" % tells)
	return true


func test_a_slow_processor_does_not() -> bool:
	for tells: int in [1, 0, -1]:
		var size := PictureSize.new()
		t.equal(_play(size, 60.0, 12.0, 50.0, tells), 1.0, "only the processor is slow, %d" % tells)
	return true


func test_when_both_are_slow_the_slower_one_counts() -> bool:
	for tells: int in [1, -1]:
		var size := PictureSize.new()
		t.equal(_play(size, 60.0, 25.0, 50.0, tells), 1.0, "the page holds the frames, a smaller picture helps nobody, %d" % tells)
		size = PictureSize.new()
		var both := _play(size, 60.0, 80.0, 35.0, tells)
		t.check(both < 0.85, "the card holds them, %d: %.2f" % [tells, both])
	return true


## The browser knows the time of the card and the page is quick: the frames are late because of the graphics process or another program.
func test_late_frames_with_a_quick_card_change_nothing() -> bool:
	var size := PictureSize.new()
	for i in 1000:
		size.step(0.04, 1.0, true, func() -> Array: return [6.0, 6.0])
	t.equal(size.scale, 1.0, "40 ms between two frames")
	return true


func test_a_gap_in_the_answers_changes_nothing() -> bool:
	var size := PictureSize.new()
	_play(size, 5.0, 8.0, 50.0)
	for i in 50:
		size.step(0.05, 1.0, true, func() -> Array: return [0.0, 6.0])
	t.equal(size.scale, 1.0, "the clock of the card jumped for 2.5 s")
	return true


func test_the_size_stays_in_a_menu_and_keeps_the_option() -> bool:
	var size := PictureSize.new()
	for i in 600:
		size.step(0.05, 1.0, false, func() -> Array: return [40.0, 5.0])
	t.equal(size.scale, 1.0, "a menu is open")
	size.step(0.02, 0.5, true, func() -> Array: return [5.0, 5.0])
	t.equal(size.scale, 0.5, "the option is 50 %")
	return true
