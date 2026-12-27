extends SceneTree
## 固定机位和动画相位，核对 F10 只影响带光影的合成画面。
var app


func _initialize():
	call_deferred("run")


func capture() -> PackedByteArray:
	app.refresh()
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image().get_data()


func run():
	app = load("res://game/maps.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	app.get_node("Overlay").hide()
	app.capture_time = 3.
	var key := InputEventKey.new()
	key.keycode = KEY_F10
	key.pressed = true
	for frame in 18:
		await RenderingServer.frame_post_draw
	assert(app.hdr_enabled)
	for spec in [
		["00", 347, 89],
		["02", 12, 16],
		["0D", 7, 6],
		["13", 7, 7],
		["07", 7, 7],
		["16", 7, 6],
		["51", 23, 4],
		["R103-14", 29, 14],
		["S41-8", 8, 7]
	]:
		app.open_map(app.by_code[spec[0]])
		app.place_test(spec[1], spec[2])
		app.elapsed = 3.
		app.fly = true
		if spec[0] == "R103-14":
			assert(app.mat.get_shader_parameter("bank_id") == 6)
		if spec[0] == "S41-8":
			assert(app.mat.get_shader_parameter("bank_id") == 14)
		for mode in ["lit", "unlit", "ground", "foreground", "overview"]:
			app.unlit = mode == "unlit"
			app.layer_view = 1 if mode == "ground" else (2 if mode == "foreground" else 0)
			app.overview = mode == "overview"
			var before := await capture()
			app._input(key)
			assert(!app.hdr_enabled)
			var after := await capture()
			assert((before != after) == (mode == "lit"), spec[0] + " " + mode)
			app._input(key)
			var restored := await capture()
			assert(app.hdr_enabled and before == restored, spec[0] + " restore " + mode)
		print("PASS F10 toggle and unlit bypass ", spec[0])
	quit()
