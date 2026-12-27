extends "res://tools/check_system.gd"
## 在真实渲染窗口运行，桌面附加 --phone-view。固定环境动画并逐步移动镜头，
## 跟踪同一面墙上的原图点，避免把正常的镜头位移或人物走动算成砖纹闪烁。


func luminance(image: Image, position: Vector2) -> float:
	var p := position - Vector2(.5, .5)
	var cell := Vector2i(p.floor())
	var f := p - Vector2(cell)
	var a := image.get_pixelv(cell).lerp(image.get_pixelv(cell + Vector2i.RIGHT), f.x)
	var b := image.get_pixelv(cell + Vector2i.DOWN).lerp(image.get_pixelv(cell + Vector2i.ONE), f.x)
	var c := a.lerp(b, f.y)
	return 255. * (.299 * c.r + .587 * c.g + .114 * c.b)


func follow(code: String, start: Vector2i, direction: Vector2, edge: Vector2, end: Vector2):
	app.open_map(app.by_code[code], false)
	app.fly = false
	app.tilted = true
	app.paper.reset_camera()
	app.capture_time = 3.
	app.elapsed = 0.
	var view = app.paper
	var previous := PackedFloat32Array()
	var delta := 0.
	var samples := 0
	var contrast := 0.
	for tick in 17:
		app.pos = Vector2(start * 16 + Vector2i(8, 8)) + direction * (2 * tick)
		app.form_up(direction, true)
		app.refresh()
		app.air.hide()
		app.focus_input.hide()
		for frame in 5 if tick == 0 else 2:
			await RenderingServer.frame_post_draw
		var image: Image = root.get_texture().get_image()
		check(view.visible and not view.walls.walls.is_empty(), "missing wall " + code)
		var levels := PackedFloat32Array()
		var low := 255.
		var high := 0.
		for x in 64:
			var point := edge.lerp(end, (x + .5) / 64.)
			var at := point - Vector2(view.eye)
			for y in 32:
				var z: float = view.wall_height() * (.17 + .66 * (y + .5) / 32.)
				var screen: Vector2 = view.pivot + Vector2(at.x, at.y * view.squash - z) * view.ratio(point)
				if not Rect2(Vector2.ONE, Vector2(image.get_size()) - Vector2(2, 2)).has_point(screen):
					levels.append(-1.)
					continue
				var value := luminance(image, screen)
				var i := levels.size()
				if not previous.is_empty() and previous[i] >= 0.:
					delta += absf(value - previous[i])
					samples += 1
				levels.append(value)
				high = maxf(high, value)
				low = minf(low, value)
		contrast += high - low
		previous = levels
	var motion := delta / maxi(1, samples)
	print("WALL ", code, " ", edge, " samples=", samples, " delta=", motion, " range=", contrast / 17.)
	check(samples > 12000, "visible samples " + code)
	check(contrast / 17. > 10., "lost wall detail " + code)
	check(motion < 7., "unstable wall texture " + code)


func run():
	AudioServer.set_bus_mute(0, true)
	load_game()
	await process_frame
	key(KEY_ENTER)
	key(KEY_ENTER)
	preload("res://tools/support/dialogue_steps.gd").opening(ui, true)
	field.virtual_buttons = false
	ui.refresh_touch()
	check(app.mobile_world != null, "use Android or --phone-view")
	if app.mobile_world:
		await follow("02", Vector2i(24, 25), Vector2.RIGHT, Vector2(30., 17.2), Vector2(30., 24.86))
		await follow("02", Vector2i(20, 23), Vector2.DOWN, Vector2(13.08, 29.), Vector2(18.52, 29.))
		await follow("0D", Vector2i(7, 15), Vector2.UP, Vector2(1., 14.), Vector2(1., 21.6))
		await follow("0D", Vector2i(5, 14), Vector2.RIGHT, Vector2(14., 13.04), Vector2(14., 22.8))
	app.queue_free()
	await process_frame
	await process_frame
	print("MOBILE WALLS ", checks, " checks, ", failed, " failures")
	quit(int(failed > 0))
