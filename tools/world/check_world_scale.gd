extends SceneTree
## 在不同尺寸的渲染视口中测量脚点处的一格，避免窗口标题栏或系统缩放改变测试尺寸。
var errors := 0
var checks := 0


func _initialize():
	call_deferred("run")


func expect(ok: bool, reason: String):
	checks += 1
	if not ok:
		printerr("FAIL ", reason)
		errors += 1


func run():
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 720)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var app = load("res://game/main.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	viewport.add_child(app)
	app.set_process(false)
	app.front.xuzhou()
	app.front.change(app.front.Mode.FIELD)
	app.front.field.encounters = false
	app.hidden_hud = true
	var stage = app.paper
	var shortcut := InputEventKey.new()
	shortcut.keycode = KEY_F1
	shortcut.pressed = true
	shortcut.shift_pressed = true
	expect(app.tilted, "low view")
	app._input(shortcut)
	var compare := OS.get_cmdline_user_args().has("--measure")
	for resolution: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2160, 1080)]:
		viewport.size = resolution
		# 1080p 下每格 64 像素。16∶9 横向可见 30 格，2∶1 横向可见 33.75 格。
		var expected_tile := 64. * resolution.y / 1080.
		var expected_scale := expected_tile / 16.
		for row in [
			["65", 22, 28],
			["66", 64, 24],
			["68", 40, 16],
			["00", 321, 118],
			["01", 290, 275],
			["0D", 7, 6],
			["0D", 7, 23],
			["02", 10, 15],
			["03", 23, 11],
			["8C", 24, 17],
			["S41-6", 7, 9],
			["S45-12", 7, 6],
			["05", 54, 10],
			["0C", 8, 9]
		]:
			app.open_map(app.by_code[row[0]])
			app.place_test(row[1], row[2])
			app.fly = false
			app.gate_delay = 0.
			app.form_up()
			stage.reset_camera()
			app.manual_zoom = false
			var mountain: bool = row[0] in ["65", "66", "68"]
			var saved: Array = app.spots.duplicate()
			for view in 2:
				shortcut.shift_pressed = bool(view)
				app._input(shortcut)
				app.refresh()
				await RenderingServer.frame_post_draw
				expect(app.tilted and saved == app.spots, "view switch " + str(view))
				expect(
					app.use_perspective() == (not mountain) and stage.visible == (not mountain),
					"active view " + row[0]
				)
				if not mountain:
					expect(is_equal_approx(stage.k, .0124), "camera projection")
					check_dust(stage, app.air, stage.eye + Vector2(3, -2), row[0])
				var foot: Vector2 = app.actor_foot(app.pos) / 16.
				var width: float = (
					stage.project(foot + Vector2.RIGHT).x - stage.project(foot).x
					if not mountain
					else 16. * app.zoom
				)
				var actor: Sprite2D = stage.actors[0] if not mountain else app.party[0]
				if app.fleet.visible:
					actor = app.fleet.player
				var pixel: float = actor.scale.x
				var center := actor.position + actor.offset * actor.scale
				# 船体有独立浮动，水线固定，允许原有 0.022 格的上下起伏。
				var tolerance := expected_tile * .022 + .01 if app.fleet.visible else .01
				expect(
					center.distance_to(Vector2(resolution) * .5) < tolerance,
					"center " + row[0] + " view " + str(view)
				)
				print(
					row[0],
					" ",
					resolution,
					" mode ",
					view,
					" tile ",
					width,
					" actor pixel ",
					pixel,
					" across ",
					resolution.x / width
				)
				if compare:
					continue
				expect(
					(
						is_equal_approx(width, expected_tile)
						and actor.scale.is_equal_approx(Vector2.ONE * expected_scale)
					),
					"grid and leader"
				)
				if mountain:
					check_ridge(app, Vector2(resolution), expected_tile, row[0])
					continue
				expect(is_equal_approx(stage.squash, .66), "pitch")
				for dy in [-4., 4.]:
					var row_foot: Vector2 = foot + Vector2.DOWN * dy
					var w: float = stage.project(row_foot + Vector2.RIGHT).x - stage.project(row_foot).x
					expect(is_equal_approx(w, expected_tile / (1. - dy * .0124)), "projected row width")
				stage.distance *= 1.078
				app.refresh()
				expect(stage.zoom < expected_tile, "custom zoom")
				stage.reset_camera()
				app.refresh()
				expect(is_equal_approx(stage.zoom, expected_tile), "reset")
			if compare:
				continue
			if row[0] in ["00", "02", "0D", "03", "8C"]:
				app.pos = saved[0]
				app.form_up()
				var start: Vector2 = app.pos
				var dir := Vector2.UP if row[0] == "03" else Vector2.DOWN
				var frames := {}
				for t in 48:
					app.walk(dir, 1. / 60., 1)
					app.refresh()
					expect(
						stage.actors[0].position.distance_to(Vector2(resolution) * .5) < .01,
						"walking center " + str(row) + " frame " + " " + str(t)
					)
					expect(
						stage.actors[0].scale.is_equal_approx(Vector2.ONE * expected_scale), "leader walking"
					)
					check_dust(stage, app.air, start / 16. + Vector2(3, -2), row[0])
					var foot: Vector2 = app.actor_foot(app.pos) / 16.
					frames[stage.actors[0].frame] = true
					expect(
						stage.eye.is_equal_approx(foot) and is_equal_approx(stage.ratio(foot), expected_tile),
						"foot under camera " + row[0]
					)
					for i in 3:
						var actor: Sprite2D = stage.actors[i]
						expect(
							is_equal_approx(actor.scale.x * 16., stage.ratio(stage.spots[i])),
							"party grid " + row[0]
						)
				expect(app.pos != start and frames.size() >= 2, "walk cycle " + row[0])
				expect(app.maps[app.index].code == row[0], "route " + row[0])
	print("FIELD scale checks ", checks, " failures ", errors)
	viewport.queue_free()
	await process_frame
	await process_frame
	quit(int(errors > 0))


func check_dust(stage, app_air, anchor: Vector2, label: String):
	# 使用最终合成材质实际接收到的参数，反投影同一地图点。
	if app_air.visible:
		var air: ShaderMaterial = app_air.shader_mat
		expect(air.get_shader_parameter("eye").is_equal_approx(stage.eye * 16.), "drift eye " + label)
		expect(
			air.get_shader_parameter("pivot").is_equal_approx(stage.pivot * 16. / stage.zoom),
			"drift pivot " + label
		)
		expect(is_equal_approx(air.get_shader_parameter("falloff") * 16., stage.k), "drift falloff " + label)
	var mat: ShaderMaterial = stage.finish.material
	var rel: Vector2 = anchor - stage.eye
	var projected: Vector2 = (
		stage.pivot + Vector2(rel.x + stage.angle * rel.y, rel.y * stage.squash) * stage.ratio(anchor)
	)
	var r: Vector2 = projected - mat.get_shader_parameter("pivot")
	var z: float = mat.get_shader_parameter("zoom")
	var k: float = mat.get_shader_parameter("falloff")
	var y: float = r.y / (z * mat.get_shader_parameter("foreshorten") + r.y * k)
	var world: Vector2 = (
		mat.get_shader_parameter("eye")
		+ Vector2(r.x * (1. - k * y) / z - mat.get_shader_parameter("angle") * y, y)
	)
	expect(world.distance_to(anchor) < .001, "dust world coordinate " + label)


# 山道强制俯视，全局仍选透视。检查当前画面实际用到的队长和漂浮层。
func check_ridge(app, resolution: Vector2, expected_tile: float, code: String) -> void:
	var terrain: ShaderMaterial = app.mat
	var air: ShaderMaterial = app.air.shader_mat
	var origin: Vector2 = terrain.get_shader_parameter("pixel_origin")
	var focus: Vector2 = app.pos.round()
	expect(app.party[0].visible and app.lens == app.FLAT, "ridge leader " + code)
	expect(app.landscape.visible and not app.paper.visible, "ridge surface " + code)
	expect(terrain.get_shader_parameter("focus") == focus, "ridge focus " + code)
	expect(
		terrain.get_shader_parameter("view_size").is_equal_approx(resolution / app.zoom),
		"ridge viewport " + code
	)
	expect(
		is_equal_approx(terrain.get_shader_parameter("pixel_scale") * 16., expected_tile),
		"ridge pixels " + code
	)
	expect(app.air.visible and app.air.effect == app.air.Effect.RIDGE, "ridge air " + code)
	expect(air.get_shader_parameter("eye").is_equal_approx(focus), "ridge air eye " + code)
	expect(air.get_shader_parameter("pivot").is_equal_approx(origin / app.zoom), "ridge air pivot " + code)
	expect(is_zero_approx(air.get_shader_parameter("falloff")), "ridge flat air " + code)
	app.paper.flat_zoom -= 1.
	app.refresh()
	expect(
		app.zoom * 16. < expected_tile and is_equal_approx(app.party[0].scale.x, app.zoom),
		"ridge custom zoom " + code
	)
	app.paper.reset_camera()
	app.refresh()
	expect(is_equal_approx(app.zoom * 16., expected_tile), "ridge reset " + code)
