extends SceneTree


## 与 _analysis/emulation ROM 实走参照同机位的 Godot 实机截图。
## 窗口模式：Godot --path . --resolution 512x480 -s res://tools/rendering/check_step_shots.gd
## 输出 build/step_compare/godot/<id>.png，与 build/step_compare/pairs.json 一起生成对照页。
func _initialize():
	call_deferred("run")


func run():
	var app = load("res://game/maps.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	app.get_node("Overlay").hide()
	app.unlit = true
	app.tilted = false
	var dir: DirAccess = DirAccess.open("res://build/step_compare")
	if dir == null:
		DirAccess.make_dir_recursive_absolute("res://build/step_compare/godot")
		dir = DirAccess.open("res://build/step_compare")
	dir.make_dir("godot")
	# [id, 地图码, x, y]：机位取自 ROM 实走帧的队伍位置（近似）。
	for spec in [
		["hall_02", "0D", 7, 6],
		["city_02", "02", 12, 16],
		["city_02_gate", "02", 13, 24],
		["field_00_river", "00", 285, 122],
		["field_00_forest", "00", 40, 150],
		["hall_9E", "9E", 6, 10],
		["hall_34", "34", 6, 7],
		["city_46", "46", 10, 12],
		["city_45", "45", 10, 12],
		["camp_2C", "2C", 8, 8],
		["hall_92", "92", 7, 6],
		["hall_93", "93", 7, 6],
		["cave_2A", "2A", 6, 6],
	]:
		app.open_map(app.by_code[spec[1]])
		app.place_test(spec[2], spec[3])
		app.elapsed = .33
		app.refresh()
		await RenderingServer.frame_post_draw
		var img: Image = root.get_texture().get_image()
		var err := img.save_png("res://build/step_compare/godot/%s.png" % spec[0])
		print("shot ", spec[0], " ", img.get_size(), " err=", err)
	print("STEP SHOTS DONE")
	quit(0)
