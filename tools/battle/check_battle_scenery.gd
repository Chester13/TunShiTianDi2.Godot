extends SceneTree
## 在战场画布直接采样远景。关闭光束、地面云影的时间和战斗界面，避免把其他层的变化算进动画。
const Canvas = preload("res://game/battle/battle_canvas.gd")
const LAYERS := ["cloud", "grass", "crown", "flag", "rock", "water"]
var app
var stage
var failures := 0
var checks := 0
var out := ""


func _initialize():
	call_deferred("run")


func check(ok: bool, message: String):
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", message)


func frame() -> Image:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	# 只读取战场背景。人物和界面在手机的另一个原生分辨率图层里。
	var pic: Image = stage.get_viewport().get_texture().get_image()
	var upper := pic.get_region(Rect2i(0, 0, pic.get_width(), ceili(pic.get_height() * .15)))
	upper.convert(Image.FORMAT_RGB8)
	return upper


func masks(k: int, atlas: Image, size: Vector2i) -> Dictionary:
	var lanes := {"still": PackedInt32Array()}
	# 手机投影使用物理窗口坐标，实际取样宽高来自背景缓冲。
	var scale := Vector2(
		size.x / (stage.size.x * 240. / stage.size.y), stage.get_viewport().get_texture().get_height() / 240.
	)
	var mid := atlas.get_width() * .5
	var limit := mini(int(mid) - 1, floori(size.x / (scale.x * 2.)) - 1)
	var band := atlas.get_height() / 24
	# 只采原画各像素的中心。屏幕比原图宽时，左右延展不重复计数。
	for y in Canvas.HORIZONS[k]:
		for x in range(-limit, limit):
			var at := atlas.get_pixel(int(mid) + x, k * 3 * band + y)
			var layer := "still"
			if k == Canvas.WATER and y >= Canvas.HORIZONS[k] - 16:
				layer = "water"
			elif at.g8 > 0:
				layer = {0: "grass", 2: "crown", 7: "rock"}.get(k, "flag")
			elif at.r8 > 0:
				layer = "cloud"
			elif y >= Canvas.HORIZONS[k] - 3 or k == 2:
				# 地面交界处和树林受动态倒影照明。
				continue
			var u := floori(size.x * .5 + (x + .5) * scale.x)
			var v := floori((y + .5) * scale.y)
			if not lanes.has(layer):
				lanes[layer] = PackedInt32Array()
			lanes[layer].append((v * size.x + u) * 3)
	return lanes


func changes(a: Image, b: Image, lanes: Dictionary) -> Dictionary:
	var left := a.get_data()
	var right := b.get_data()
	var hits := {}
	for layer in lanes:
		var moved := 0
		for offset: int in lanes[layer]:
			for ch in 3:
				if absi(left[offset + ch] - right[offset + ch]) > 1:
					moved += 1
					break
		hits[layer] = moved
	return hits


func inspect(scene: int):
	var k := Canvas.WATER if scene == Canvas.CHIBI else scene
	var name: String = "Chibi" if scene == Canvas.CHIBI else Canvas.NAMES[k]
	stage.present(app, scene)
	stage.show_units(0)
	stage.light.set_shader_parameter("beam_strength", 0.)
	stage.light.set_shader_parameter("cloud_seconds", 2.)
	stage.light.set_shader_parameter("dof", 0.)
	var a := await frame()
	var atlas: Image = stage.light.get_shader_parameter("panorama_motion").get_image()
	var lanes := masks(k, atlas, a.get_size())
	await create_timer(.41).timeout
	var b := await frame()
	var live := changes(a, b, lanes)
	stage.light.set_shader_parameter("scenery_seconds", 0.)
	a = await frame()
	stage.light.set_shader_parameter("scenery_seconds", .12)
	b = await frame()
	var step := changes(a, b, lanes)
	stage.light.set_shader_parameter("scenery_seconds", .78)
	var c := await frame()
	var later := changes(a, c, lanes)
	check(lanes.has("cloud") == (k not in [2, 7]), name + " sky")
	var layer: String = ["grass", "cloud", "crown", "water", "flag", "flag", "flag", "rock"][k]
	check(lanes.has(layer), name + " no mask " + layer)
	for key in LAYERS:
		if lanes.has(key):
			check(live[key] > 0, name + " idle " + key)
			check(step[key] > 0, name + " short step " + key)
			check(later[key] > 0, name + " long step " + key)
	for delta in [live, step, later]:
		check(delta.still == 0, name + " rigid scenery moved " + str(delta.still))
	stage.light.set_shader_parameter("scenery_seconds", 0.)
	var back := await frame()
	check(a.get_data() == back.get_data(), name + " deterministic clock")
	if out:
		check(a.save_png(out.path_join(name + "-start.png")) == OK, name)
		check(c.save_png(out.path_join(name + "-later.png")) == OK, name)
	print("SCENES ", name, " live ", live, " 120ms ", step, " 780ms ", later)
	stage.light.set_shader_parameter("scenery_seconds", -1.)


func run():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			out = arg.trim_prefix("--output=")
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	AudioServer.set_bus_mute(0, true)
	app = load("res://game/main.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	root.add_child(app)
	app.set_process(false)
	app.front.field.records.folder = "user://battle_scenery_%d" % OS.get_process_id()
	for code in [KEY_ENTER, KEY_ENTER]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = true
		app._input(event)
	preload("res://tools/support/dialogue_steps.gd").opening(app.front, true)
	var battle = app.front.field
	battle.army.reset()
	battle.update_walk()
	battle.begin_combat(0)
	stage = app.front.battlefield
	app.front.screen.hide()
	app.front.touch.hide()
	for n in Canvas.NAMES.size() + 1:
		await inspect(n)
	print("BATTLE SCENERY ", checks, " checks, ", failures, " failures")
	app.free()
	quit(int(failures > 0))
