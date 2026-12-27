extends "res://tools/check_system.gd"
## 同一段演出以不同刷新率推进。黑幕可在逻辑帧之间更新，剧情只在原帧号结束。
const Fade = preload("res://game/rendering/screen_fade.gd")


func opacity() -> float:
	return field.curtain.color.a if field.curtain.visible else 0.


func sample_story(hz: int):
	var story = ui.campaign
	var at: Vector2 = app.pos
	story.run([["fade", "out", 15], ["wait", 30], ["fade", "in", 15]])
	var last := 0.
	for step in range(1, hz * 5 / 2 + 1):
		ui.advance(1. / hz)
		var t := float(step) / hz
		var a := opacity()
		var expected := .5 - .5 * cos(PI * t) if t <= 1. else 1.
		if t > 1.5:
			expected = .5 + .5 * cos(PI * (t - 1.5))
		check(absf(expected - a) < 1.e-5, "opacity %s Hz %d %f vs %f" % [hz, step, a, expected])
		if t <= 1.:
			check(a > last, "fade out every rendered frame")
		elif t <= 1.5:
			check(a == 1., "hold at full black")
		else:
			check(a < last, "fade in every rendered frame")
		check(ui.busy() == (t < 2.5) and app.pos == at, "input timing %d at %f" % [hz, t])
		last = a
	check(not field.curtain.visible, "transparent on exit")


func run():
	load_game()
	for button in [KEY_ENTER, KEY_ENTER]:
		key(button)
	preload("res://tools/support/dialogue_steps.gd").opening(ui, true)
	ui.xuzhou()
	for rate in [30, 60, 90, 120, 144]:
		sample_story(rate)
		if failed:
			break
	var walk = ui.campaign.walk_scene
	walk.fade(app, "in", 3)
	check(opacity() == 1., "first frame covers new scenery")
	walk.advance(app, 6. / 60.)
	check(is_equal_approx(opacity(), .5), "short fade midpoint")
	check(walk.advance(app, .4) and not field.curtain.visible, "dropped frames finish cleanly")
	walk.fade(app, "out")
	walk.advance(app, 96. / 60.)
	check(not field.curtain.visible, "late fade waits")
	walk.advance(app, 30.5 / 60.)
	check(is_equal_approx(opacity(), .5), "long fade midpoint")
	walk.advance(app, 30.5 / 60.)
	check(opacity() == 1. and walk.active, "stay black for the title")
	check(walk.advance(app, 154. / 60.) and not field.curtain.visible, "title handoff")
	check(Fade.blackout(0., 0., 0., 20., 30.) == 1., "start under black")
	field.inn.lodge(field)
	for i in 20:
		ui.advance(1. / 120.)
	check(opacity() == 0., "lodging holds")
	ui.advance(1. / 120.)
	check(opacity() > 0. and opacity() < .01, "lodging half frame")
	ui.advance(4.)
	check(not field.inn.active and not field.curtain.visible and not ui.busy(), "one large tick clears black")
	print("FADE ", checks, " checks, ", failed, " failures")
	app.queue_free()
	await process_frame
	quit(int(failed > 0))
