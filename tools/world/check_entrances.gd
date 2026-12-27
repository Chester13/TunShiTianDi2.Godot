extends SceneTree
## 在真实地图上核对门槛、切图落点与队尾展开。窗口模式可加 -- --shots --output=目录。
var app
var errors := 0
var shots := false
var output := "res://build/door_alignment/entrances"


func _initialize():
	call_deferred("run")


func check(ok: bool, reason: String):
	if ok:
		return
	errors += 1
	printerr("FAIL ", app.maps[app.index].code, " ", app.pos / 16., " tilt=", app.tilted, " ", reason)


func snap(tag: String):
	if not shots:
		return
	for n in 3:
		await RenderingServer.frame_post_draw
	var name := tag + ("" if app.tilted else "_flat") + ".png"
	check(root.get_texture().get_image().save_png(output.path_join(name)) == OK, "capture " + tag)


func formation(count: int):
	app.refresh()
	for i in 3:
		var visible := i < count
		if app.tilted:
			check(app.paper.actors[i].visible == visible, "actor " + str(i))
			check(app.paper.feet[i].visible == visible, "shadow " + str(i))
		else:
			check(app.party[i].visible == visible, "flat actor " + str(i))
			check((app.foot_rects[i] != Vector4.ZERO) == visible, "flat shadow " + str(i))
		if not visible or int(app.maps[app.index].kind) not in [0, 1, 6, 9]:
			continue
		# 逻辑位置仍在格心，最后一行像素中心是入口的地面高度。
		var cell: Vector2 = (app.spots[i] / 16.).floor()
		var foot := cell * 16. + Vector2(8, 15.5)
		check(app.spots[i] == cell * 16. + Vector2(8, 8), "cell center")
		if app.tilted:
			var stage = app.paper
			var actor: Sprite2D = stage.actors[i]
			var scale_y: float = stage.ratio(foot / 16.) / 16.
			check(is_equal_approx(actor.scale.y, scale_y), "actor pixel scale " + str(i))
			var contact: Vector2 = actor.position + Vector2.DOWN * actor.scale.y * 16. * .493
			check(contact.distance_to(stage.project(foot / 16.)) < .01, "projected foot " + str(i))
		else:
			check(app.cast_feet[i] == foot, "flat foot " + str(i))
			var center: Vector2 = (
				app.map_anchor(root.get_visible_rect().size) + (app.spots[i] - app.pos) * app.zoom
			)
			check(app.party[i].position == center, "flat center " + str(i))


func landing(code: String, x: int, y: int):
	check(app.maps[app.index].code == code, "expected " + code)
	check(app.pos == Vector2(x, y) * 16. + Vector2(8, 8), "landing")
	check(app.pos == app.dest and app.pos == app.step_from, "stale destination")
	for i in 3:
		check(app.spots[i] == app.pos and app.goals[i] == app.pos, "trail " + str(i))
	formation(1)


func step(d: Vector2):
	app.gate_delay = 0.
	app.walk(d, app.step_seconds(), 1)


func route(tilt: bool):
	app.tilted = tilt
	app.front.xuzhou()
	app.front.change(app.front.Mode.FIELD)
	app.front.field.encounters = false
	app.backtrack()
	landing("02", 10, 14)
	await snap("palace_exit")
	app.place_test(21, 28)
	step(Vector2.DOWN)
	landing("00", 321, 118)
	await snap("city_exit")
	# 刚出门时即使按住方向，也不能在过场等待内把队伍拉开。
	app.walk(Vector2.DOWN, .1, 1)
	landing("00", 321, 118)
	step(Vector2.DOWN)
	formation(2)
	check(app.spots[1] == Vector2(321.5, 118.5) * 16. and app.spots[2] == app.spots[1], "first step")
	await snap("city_step_1")
	step(Vector2.DOWN)
	formation(3)
	check(
		app.spots[1] == app.pos + Vector2.UP * 16. and app.spots[2] == app.pos + Vector2.UP * 32.,
		"second step"
	)
	await snap("city_step_2")
	step(Vector2.UP)
	formation(2)
	check(app.spots[2] == app.pos, "turn around")
	step(Vector2.UP)
	landing("02", 21, 28)
	await snap("enter_city")
	app.place_test(13, 6)
	step(Vector2.UP)
	landing("P41-20", 27, 14)
	step(Vector2.DOWN)
	landing("02", 13, 6)
	await snap("shop_exit")
	app.place_test(21, 28)
	step(Vector2.DOWN)
	landing("00", 321, 119)
	await snap("return_city")
	app.place_test(344, 89)
	for n in 3:
		step(Vector2.RIGHT)
	formation(3)
	check(app.pos == Vector2(347.5, 89.5) * 16., "cave approach")
	await snap("west")
	step(Vector2.RIGHT)
	landing("03", 0, 7)
	await snap("in_cave")
	step(Vector2.LEFT)
	landing("00", 347, 89)
	await snap("cave_exit")
	step(Vector2.LEFT)
	formation(2)
	step(Vector2.LEFT)
	formation(3)
	app.place_test(356, 94)
	step(Vector2.UP)
	landing("04", 13, 89)
	step(Vector2.DOWN)
	landing("00", 356, 93)
	check(app.history.is_empty(), "warp history")
	print("ENTRANCES tilt=", tilt, " errors=", errors)


func run():
	for arg in OS.get_cmdline_user_args():
		if arg == "--shots":
			shots = true
		if arg.begins_with("--output="):
			output = arg.trim_prefix("--output=")
	if shots:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
	app = load("res://game/main.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	root.add_child(app)
	app.set_process(false)
	app.capture_time = 0.
	for tilt in [true, false]:
		await route(tilt)
	app.queue_free()
	await process_frame
	await process_frame
	quit(1 if errors else 0)
