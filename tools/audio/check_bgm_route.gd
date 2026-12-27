extends SceneTree
## 走真实的徐州出入口并用 F7 进入战斗试听。录制本进程的总线，不读取系统声音。
var app
var record := AudioEffectRecord.new()
var visited: Array[int] = []
var started: int


func _initialize():
	call_deferred("run")


func walk_gate(x: int, y: int, direction: Vector2, expected: String, song: int):
	app.place_test(x, y)
	app.route_step(direction, expected)
	assert(app.bgm.current_track == song)
	app.refresh()


func f7():
	var key := InputEventKey.new()
	key.keycode = KEY_F7
	key.pressed = true
	app._input(key)


func listen(seconds: float):
	var until := Time.get_ticks_msec() + roundi(seconds * 1000)
	while Time.get_ticks_msec() < until:
		await process_frame
		var playing: int = app.bgm.current_track
		if playing >= 0 and (visited.is_empty() or visited.back() != playing):
			visited.append(playing)
			assert(app.bgm.playing and app.bgm.stream == app.bgm.song(playing))
			print(
				(
					"PLAY %.3f s  %02X  %s"
					% [(Time.get_ticks_msec() - started) / 1000., playing, app.bgm.titles[playing]]
				)
			)


func run():
	# 静音在总线效果之后生效，测试录音不会干扰桌面上其他程序。
	AudioServer.add_bus_effect(0, record)
	AudioServer.set_bus_mute(0, true)
	app = load("res://game/maps.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	var args := OS.get_cmdline_user_args()
	var enhanced := "--enhanced" in args
	record.set_recording_active(true)
	started = Time.get_ticks_msec()
	root.add_child(app)
	app.set_process(false)
	if enhanced:
		app.bgm.set_versions(true, true)
		app.audio_panel.sync_modes()
		app.refresh()
	print("OUTPUT ", AudioServer.get_mix_rate(), " Hz")
	if "--panel" in args:
		var key := InputEventKey.new()
		key.keycode = KEY_TAB
		key.pressed = true
		app._input(key)
		for i in 5:
			await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://build/audio_panel.png")
		app.audio_panel.clips.select(0x30 - 0x1a)
		app.audio_panel.audition()
		await listen(1.2)
		app._input(key)
		app.refresh()
		for i in 5:
			await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://build/audio_hud.png")
	await listen(2.5)
	walk_gate(321, 119, Vector2.UP, "02", 0x07)
	await listen(2.5)
	walk_gate(10, 15, Vector2.UP, "0D", 0x0b)
	await listen(3.5)
	app.route_step(Vector2.DOWN, "02")
	assert(app.bgm.current_track == 7)
	app.refresh()
	await listen(2.5)
	walk_gate(21, 28, Vector2.DOWN, "00", 0x01)
	await listen(2.5)
	f7()
	await listen(4.5)
	if "--switch" in args:
		var at: float = app.bgm.get_playback_position()
		app.bgm.set_versions(!enhanced, !enhanced)
		assert(absf(app.bgm.get_playback_position() - at) < .10)
		await listen(2.5)
		app.bgm.set_versions(enhanced, enhanced)
		await listen(1.)
	f7()
	await listen(7.5)
	record.set_recording_active(false)
	var wav := record.get_recording()
	var path := ProjectSettings.globalize_path(
		"res://build/route_enhanced.wav" if enhanced else "res://build/route.wav"
	)
	assert(wav.save_to_wav(path) == OK)
	print("CAPTURE %.3f s" % wav.get_length())
	assert(visited == [1, 7, 11, 7, 1, 3, 0x16, 1])
	print("PASS map / city / palace / city / map / battle / victory / map")
	quit()
