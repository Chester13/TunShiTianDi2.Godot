extends SceneTree
## 渲染后直接核对投影的三通道缓冲。地面亮度会受云影和水面反光影响，不适合测量边缘。
var app


func _initialize():
	call_deferred("run")


func capture(rect: Rect2i) -> Image:
	app.refresh()
	# 手机的俯视城镇也使用烘焙投影。这里显式请求本测试读取的动态图，避免读到上一张地图。
	if app.paper.visible or app.mobile_world:
		app.map_shadows.sync_view(app.mat, app.pos, root.get_visible_rect().size / app.zoom, app.lens)
	await RenderingServer.frame_post_draw
	var viewport: SubViewport = app.map_shadows
	var mask := viewport.get_texture().get_image()
	rect.position -= Vector2i(app.map_shadows.origin)
	assert(Rect2i(Vector2i.ZERO, mask.get_size()).grow(-7).encloses(rect))
	return mask.get_region(rect)


func run():
	app = load("res://game/maps.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	app.get_node("Overlay").hide()
	app.capture_time = 3.
	app.tilted = false
	app.manual_zoom = true
	app.zoom = 4.
	app.open_map(app.by_code["02"])
	app.fly = true
	app.place_test(15, 24)
	for i in 8:
		await RenderingServer.frame_post_draw
	# 右侧武器店外墙。近处的暗部要保留，外沿要连续过渡到无遮挡的地面。
	var area := Rect2i(226, 360, 64, 58)
	var ref := await capture(area)
	var row := 24 * 16 + 4 - area.position.y
	var col := 16 * 16 - area.position.x
	var levels := 0
	var step := 0.
	for x in range(col + 1, col + 20):
		var shade := ref.get_pixel(x, row).r
		if shade > .05 and shade < .95:
			levels += 1
		step = maxf(step, absf(shade - ref.get_pixel(x - 1, row).r))
	print("Roof edge: ", levels, " transition samples, max step ", step)
	assert(ref.get_pixel(col + 4, row).r > .82)
	assert(ref.get_pixel(col + 19, row).r < .03)
	assert(levels >= 5 and step < .25)
	var start: Vector2 = app.pos
	for tilt in [false, true]:
		app.tilted = tilt
		for z in [3., 5.]:
			app.zoom = z
			for delta in [Vector2(7, 7), Vector2(8, 8), Vector2(9, 9), Vector2(25, 18), Vector2.ZERO]:
				app.pos = start + delta
				var shifted := await capture(area)
				assert(
					shifted.get_data() == ref.get_data(),
					"Projection moved with camera " + str([z, delta, tilt])
				)
	print("PASS stable projection through camera movement, buffer redraw, zoom and tilt")
	# 相同坐标切换图集，在第一帧就要重新投影。
	app.open_map(app.by_code["18"])
	app.fly = true
	app.pos = start
	var other := await capture(area)
	assert(other.get_data() != ref.get_data())
	app.unlit = true
	app.open_map(app.by_code["02"])
	app.pos = start
	app.fly = true
	app.refresh()
	# 新城墙用局部投影图。此处直接驱动旧版离屏缓冲，继续核对不同取景范围。
	if app.paper.visible or app.mobile_world:
		app.map_shadows.sync_view(app.mat, app.pos, root.get_visible_rect().size / app.zoom, app.lens)
	await RenderingServer.frame_post_draw
	app.unlit = false
	var restored := await capture(area)
	assert(restored.get_data() == ref.get_data())
	print("PASS live map change and re-enable lighting")
	quit()
