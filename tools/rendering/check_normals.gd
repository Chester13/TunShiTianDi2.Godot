extends SceneTree


# 窗口模式确认 F6 已不改变画面、原版像素、静态树林和人物投影。
func _initialize():
	call_deferred("run")


func run():
	var app = load("res://game/maps.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	app.get_node("Overlay").hide()
	app.capture_time = 3.
	for frame in 20:
		await RenderingServer.frame_post_draw
	var toggle := InputEventKey.new()
	toggle.keycode = KEY_F6
	toggle.pressed = true
	for spec in [
		["02", 12, 16],
		["00", 347, 89],
		["0D", 7, 6],
		["13", 7, 7],
		["07", 7, 7],
		["16", 7, 6],
		["51", 23, 4],
		["0F", 30, 22],
		["9B", 23, 16],
		["28", 39, 30],
		["0B", 22, 22],
		["25", 32, 23]
	]:
		app.open_map(app.by_code[spec[0]])
		app.place_test(spec[1], spec[2])
		app.refresh()
		for unlit in [false, true]:
			app.unlit = unlit
			app.refresh()
			await RenderingServer.frame_post_draw
			var first := root.get_texture().get_image().get_data()
			app._input(toggle)
			app.refresh()
			await RenderingServer.frame_post_draw
			var second := root.get_texture().get_image().get_data()
			assert(first == second, "F6 should not relight " + spec[0])
		app.unlit = false
		print("PASS no normals with F2 on/off ", spec[0])
	# 固定云影和光束，单独推进着色器时间与 ROM 动画。森林与树冠像素应不变。
	app.tilted = false
	app.mat.set_shader_parameter("cloud_seconds", 3.)
	app.mat.set_shader_parameter("beam_strength", 0.)
	# 00 的取样范围包括山洞上方两格，须与树冠一样静止，左上角的水仍应变化。
	for spec in [
		["02", 12, 16, Rect2i(428, 195, 36, 39)],
		["00", 347, 89, Rect2i(100, 295, 616, 142)],
		["05", 55, 11, Rect2i(610, 236, 148, 53)]
	]:
		app.open_map(app.by_code[spec[0]])
		app.fly = true
		app.place_test(spec[1], spec[2])
		var first := PackedByteArray()
		var image_start := PackedByteArray()
		var motion := false
		for t in [0., .34, .83, 1.61, 2.49]:
			app.capture_time = t
			app.elapsed = t
			app.refresh()
			app.air.visible = false
			app.depth.visible = false
			await RenderingServer.frame_post_draw
			var shot := root.get_texture().get_image()
			var crop := shot.get_region(spec[3]).get_data()
			if t == 0.:
				first = crop
				image_start = shot.get_data()
			else:
				assert(first == crop, "Tree or cave entrance motion " + spec[0])
				motion = motion or image_start != shot.get_data()
		assert(motion, "Expected moving water " + spec[0])
		print("PASS static trees and animated surroundings ", spec[0])
	# 隐藏精灵，只比较同一位置的地面，排除衣甲颜色造成的差异。
	app.open_map(app.by_code["02"])
	# 先走两步展开队形，分别核对三个脚影。
	app.place_test(16, 22)
	app.route_step(Vector2.RIGHT, "02")
	app.route_step(Vector2.RIGHT, "02")
	app.walk(Vector2.RIGHT, .09, 1)
	assert(app.pos != app.dest)
	for tilt in [false, true]:
		app.tilted = tilt
		var shots: Array[Image] = []
		for step in [0, 1]:
			app.gait = step << 7
			app.refresh()
			for i in 3:
				var center: Vector2 = app.spots[i] if tilt else app.spots[i].round()
				if tilt:
					var foot: Vector2 = app.paper.spots[i]
					var base: Vector2 = app.paper.project(foot) + Vector2(.079, -.025) * app.paper.ratio(foot)
					assert(app.paper.feet[i].position.is_equal_approx(base))
					app.paper.actors[i].hide()
				else:
					assert(app.cast_feet[i] == center + Vector2(0, 7.5))
					app.party[i].hide()
			app.air.hide()
			app.depth.hide()
			await RenderingServer.frame_post_draw
			shots.append(root.get_texture().get_image())
		app.mat.set_shader_parameter("walking", false)
		if tilt:
			for foot in app.paper.feet:
				foot.hide()
		await RenderingServer.frame_post_draw
		var ground := root.get_texture().get_image()
		# 镜头居中后以实际脚点取样，避免检测到旧镜头下方的空地。
		var rect: Vector4 = app.foot_rects[0]
		var foot_at: Vector2 = (
			app.paper.feet[0].position
			if tilt
			else (
				app.map_anchor(root.get_visible_rect().size)
				+ Vector2(rect.x + rect.z * .5, rect.y + rect.w * .5) * app.zoom
			)
		)
		var region := Rect2i(Vector2i(foot_at) - Vector2i(42, 25), Vector2i(101, 50))
		# 一代的脚影锚在脚底。原地切帧不改变轮廓，移动脚底时投影必须一起移动。
		assert(
			shots[0].get_region(region).get_data() == shots[1].get_region(region).get_data(),
			"Contact changed with stride"
		)
		assert(
			shots[0].get_region(region).get_data() != ground.get_region(region).get_data(),
			"Missing cast shadow"
		)
		var previous: Vector4 = app.foot_rects[0]
		var foot_origin: Vector2 = app.paper.feet[0].position
		if !tilt:
			assert(is_equal_approx(previous.z / previous.w, 2.2))
		app.spots[0] += Vector2.RIGHT * 12.
		app.refresh()
		for actor in app.paper.actors if tilt else app.party:
			actor.hide()
		app.air.hide()
		app.depth.hide()
		await RenderingServer.frame_post_draw
		var moved := root.get_texture().get_image()
		if tilt:
			assert(app.paper.feet[0].position.x - foot_origin.x >= 11.)
		else:
			assert(app.foot_rects[0].x - previous.x >= 11.)
		assert(
			moved.get_region(region).get_data() != shots[0].get_region(region).get_data(),
			"Foot shadow did not move"
		)
		app.spots[0] -= Vector2.RIGHT * 12.
		print("PASS party shadows, tilt ", tilt)
	quit()
