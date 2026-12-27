extends SceneTree
## 记录随机遇敌首帧、全黑帧、第一张战场图与可下令时点。
var app
var ui
var field
var errors := 0
var output := ""


func _initialize():
	run.call_deferred()


func check(ok: bool, reason: String):
	if not ok:
		errors += 1
		printerr("FAIL ", reason)


func patrol(rate: int, capture: bool):
	ui.siege.start(ui.siege.Part.IDLE)
	field.combat = false
	field.close()
	ui.change(ui.Mode.FIELD)
	field.army.reset(true)
	field.army.state.chapter = 1
	field.army.rng.seed = 690
	app.open_map(app.by_code["00"])
	app.place_test(321, 119)
	app.form_up(Vector2.DOWN)
	app.refresh()
	for i in 3:
		await RenderingServer.frame_post_draw
	var frames := 0
	var dark := 0
	var bright := -1
	var ready := -1
	var seen := 0
	var change := 0
	ui.encounter(-1)
	while frames < rate * 2:
		await RenderingServer.frame_post_draw
		if capture:
			var image := root.get_texture().get_image()
			if not output.is_empty():
				check(image.save_png(output.path_join("frame-%03d.png" % frames)) == OK, "capture")
			image.resize(80, 45, Image.INTERPOLATE_NEAREST)
			image.convert(Image.FORMAT_RGB8)
			var pixels := image.get_data()
			if pixels.count(0) == pixels.size():
				dark += 1
		if ui.battlefield.visible and ui.siege.part == ui.siege.Part.MUSTER:
			if bright < 0 and not ui.siege.visible:
				bright = frames
			if not ui.siege.lines().is_empty():
				seen = maxi(seen, ui.siege.lines().size())
		if field.combat and field.current.id in ["battle", "play", "battle_text"] and ready < 0:
			ready = frames
			if not capture:
				break
		if ready >= 0 and frames >= ready + 12:
			break
		var before := Time.get_ticks_usec()
		ui.advance(1. / rate)
		change = maxi(change, Time.get_ticks_usec() - before)
		frames += 1
	check(bright >= 0 and float(bright) / rate <= .35 + 1. / rate, "short reveal at " + str(rate))
	check(ready > bright and float(ready) / rate < 1.2, "patrol gets orders")
	check(seen == ui.siege.messages.size(), "all notices")
	if capture:
		check(dark <= 1, "single black switch frame")
	print(
		"PATROL fps=",
		rate,
		" full=",
		bright,
		" ready=",
		ready,
		" black=",
		dark,
		" messages=",
		seen,
		" max_advance_us=",
		change,
		" end=",
		frames
	)


func run():
	for opt in OS.get_cmdline_user_args():
		if opt.begins_with("--output="):
			output = opt.trim_prefix("--output=")
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
	AudioServer.set_bus_mute(0, true)
	app = load("res://game/main.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	root.add_child(app)
	app.set_process(false)
	ui = app.front
	field = ui.field
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://battle_motion/records"))
	field.records.folder = "user://battle_motion/records"
	ui.xuzhou()
	field.encounters = false
	for rate in [60, 30, 120]:
		await patrol(rate, rate == 60)
	print("ENCOUNTER SPEED ", errors, " errors")
	app.queue_free()
	await process_frame
	await process_frame
	quit(int(errors > 0))
