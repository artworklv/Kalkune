extends RefCounted
## Without a page (#277, part 7): the wish of the system for less motion stops the first picture and the card of the guide, and
## the words for a screen reader go to a line that Godot gives to it.

const HUD := preload("res://hud/hud.gd")

var t: Object


## The eye of the first picture after 2 s without a mouse, and the time of its smoke and its fire.
func _front(answer: int) -> Array:
	Access.system = answer
	var front := FrontPicture.new()
	front.size = Vector2(1920, 1080)
	t.root.add_child(front)
	for i in 20:
		front._process(0.1)
	var out := [front.eye, front._time, front.still]
	front.free()
	Access.system = Access.ASK
	return out


func test_the_first_picture_stands_still_only_when_the_system_asks_for_less_motion() -> bool:
	var calm := _front(1)
	t.equal(calm[2], true, "the system asks for less motion: still")
	t.equal(calm[0], Vector2.ZERO, "the eye does not sway")
	t.equal(calm[1], 0.0, "the smoke and the fire stand")
	for answer: int in [0, -1]:
		var free := _front(answer)
		t.equal(free[2], false, "answer %d: not still" % answer)
		t.check(free[0].length() > 0.05, "answer %d: the eye sways: %s" % [answer, free[0]])
		t.check(free[1] > 1.9, "answer %d: the smoke and the fire burn: %s" % [answer, free[1]])
	return true


## The card of the guide while it comes: the largest slide (px), and how much the light of its keys changes when it calls the player.
func _card(answer: int) -> Array:
	Access.system = answer
	var card := GuideCard.new()
	t.root.add_child(card)
	card.show_card("door")
	var slide := 0.0
	var light: Array[float] = []
	for i in 30:
		card._bright = true
		card.step(1.0 / 60.0, Vector2(1920, 1080), [] as Array[Rect2], 1.0, true)
		slide = maxf(slide, absf(card._slide))
		light.append(card._caps.modulate.r)
	var out := [slide, light.max() - light.min(), card.still, card.visible and card.modulate.a > 0.0]
	card.free()
	Access.system = Access.ASK
	return out


func test_the_card_of_the_guide_slides_and_pulses_only_with_motion() -> bool:
	var kept: bool = Options.opts.still
	Options.opts.still = false
	var calm := _card(1)
	t.equal(calm[2], true, "the system asks for less motion: still")
	t.equal(calm[0], 0.0, "the card does not slide in")
	t.equal(calm[1], 0.0, "its keys do not pulse")
	t.check(calm[3], "but it shows")
	for answer: int in [0, -1]:
		var free := _card(answer)
		t.equal(free[2], false, "answer %d: not still" % answer)
		t.check(free[0] > 5.0, "answer %d: the card slides in: %s px" % [answer, free[0]])
		t.check(free[1] > 0.1, "answer %d: its keys pulse: %s" % [answer, free[1]])
		t.check(free[3], "answer %d: it shows" % answer)
	Options.opts.still = kept
	return true


func test_the_words_go_to_a_line_that_a_screen_reader_reads_when_it_changes() -> bool:
	HUD.say("The turret of Anna fires here")
	var line := Access.said()
	t.equal(line.text, "The turret of Anna fires here", "the words")
	t.equal(line.accessibility_live, AccessibilityServer.LIVE_POLITE, "the reader ends its sentence first, as role=status of the page")
	t.check(line.is_inside_tree() and line.is_visible_in_tree(), "the line is in the tree of the window: a hidden one is not in the tree for the reader")
	t.equal(line.self_modulate.a, 0.0, "nobody sees it")
	t.equal(line.mouse_filter, Control.MOUSE_FILTER_IGNORE, "and it takes no click")
	HUD.say("")
	t.equal(line.text, "The turret of Anna fires here", "no words: the line stays")
	HUD.say("Marta: thank you")
	t.equal(Access.said(), line, "one line for all words")
	t.equal(line.text, "Marta: thank you", "the next words")
	line.free()
	return true


func test_the_project_keeps_the_driver_for_screen_readers() -> bool:
	t.equal(ProjectSettings.get_setting("accessibility/general/accessibility_driver"), "accesskit", "AccessKit, not the driver that says nothing")
	t.check(int(ProjectSettings.get_setting("accessibility/general/accessibility_support")) != 2, "and it is not switched off")
	return true
