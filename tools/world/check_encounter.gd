extends SceneTree
## 真实播放器走到短曲末尾。检查提速后的原格序、黑屏时间与音乐交接。
var app
var ui
var output := ""
var errors := 0


func _initialize():
	call_deferred("run")


func check(ok: bool, what: String):
	if not ok:
		printerr("FAIL ", what)
		errors += 1


func snap(name: String):
	if output.is_empty():
		return
	for i in 2:
		await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	check(image.save_png(output.path_join(name + ".png")) == OK, "save " + name)
	var frame: int = ui.wipe.frame
	if ui.wipe.visible and frame >= 30:
		for i in 960:
			var p := Vector2i(
				(Vector2(i % 32, i / 32) + Vector2(.5, .5)) * Vector2(image.get_size()) / Vector2(32, 30)
			)
			var c := image.get_pixelv(p)
			if frame >= ui.wipe.film.cells[i]:
				check(c.r8 + c.g8 + c.b8 == 0, "mask " + str(i))


func run():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			output = arg.trim_prefix("--output=")
	if output:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
	AudioServer.set_bus_mute(0, true)
	app = load("res://game/main.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	root.add_child(app)
	app.set_process(false)
	ui = app.front
	ui.field.records.folder = "user://qa_encounter"
	var bgm = app.bgm
	var f = ui.field
	ui.campaign.new_game()
	f.fast_text = false
	ui.campaign.say("上页\f入队", true)
	ui.reveal()
	check(bgm.current_track == 11, "not on first page")
	ui.advance_page()
	check(bgm.current_track == 11, "not before final text")
	ui.reveal()
	var first = bgm.get_stream_playback()
	check(bgm.stream == bgm.original[24] and bgm.playing, "original celebration")
	ui.reveal()
	check(first == bgm.get_stream_playback(), "no duplicate")
	ui.advance_page()
	app.open_map(app.by_code["02"])
	check(bgm.playing and bgm.current_track == 24, "continues across gate")
	bgm.set_versions(true, true)
	check(bgm.stream == bgm.enhanced[24] and bgm.playing, "enhanced celebration")
	bgm.seek(bgm.stream.get_length() - .22)
	await create_timer(.72).timeout
	check(bgm.playing and bgm.current_track == 7 and not bgm.celebrating, "auto resume new map")
	# 第 0 组保留选曲后的报到节拍。消隐和黑幕改用新的入场时间。
	var ref: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://build/fc2-run/jp/muster/0.json")
	)
	var song := 9
	var menu := int(ref.orders - ref.song) + song
	var soldiers := int(ref.text[-1][0] - ref.song) + song + 24
	f.army.reset(true)
	for id in ref.party:
		if int(id) != 1:
			ui.campaign.roster.join(int(id))
	# 两名兵士各取三次随机数，再按卡带样本的判定值进入普通开场。
	var rng := RandomNumberGenerator.new()
	for value in range(1, 1000):
		rng.seed = value
		for i in 6:
			rng.randi()
		if rng.randi() % 64 == int(ref.roll):
			f.army.rng.seed = value
			break
	app.open_map(app.by_code["00"])
	app.place_test(321, 119)
	app.refresh()
	var slot: int = app.sfx._turn
	ui.encounter(0)
	check(app.sfx.players[slot].stream == app.sfx.clip(0x1e) and not bgm.playing, "encounter sound")
	var previous := -1
	for t in 12:
		check(
			ui.mode == ui.Mode.ENCOUNTER and ui.wipe.visible and ui.wipe.frame > previous,
			"mask order " + str(t)
		)
		previous = ui.wipe.frame
		check(ui.wipe.hide_actors == (t >= 2), "actors follow cells")
		check(not ui.battlefield.visible and not f.combat and not bgm.playing, "waiting " + str(t))
		if t in [1, 3, 5, 7, 9, 11]:
			await snap("wipe-%02d" % t)
		ui.advance(1. / 60.)
	check(
		ui.battlefield.visible and f.combat and f.current.id == "siege" and not bgm.playing,
		"battle opens silently"
	)
	check(ui.siege.music_frame == song and ui.siege.order_frame == menu, "new intro, same group 0 notices")
	for t in range(1, menu + 1):
		ui.advance(1. / 60.)
		if t < song:
			check(not bgm.playing, "quiet before muster")
			check(
				not ui.siege.empty_field and ui.siege.color.a > 0. and ui.siege.color.a < 1.,
				"no held blackout " + str(t)
			)
		if t == song:
			check(not ui.siege.visible, "full brightness")
		if t >= song:
			check(bgm.current_track == int(ref.track) and bgm.playing, "muster track")
		if t in [song, song + 103, soldiers]:
			await snap("roll-%03d" % t)
		if t == soldiers:
			check(ui.siege.lines() == PackedStringArray(["兵士出现"]), "one notice for two soldiers")
	check(f.current.id == "battle" and f.fight.round_no == 1, "turn 1")
	await snap("battle")
	print("ENCOUNTER 12+9 ticks, no hold, celebration and field return, ", errors, " errors")
	app.queue_free()
	await process_frame
	quit(int(errors > 0))
