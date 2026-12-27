extends RefCounted
## 编辑器巡图与截图，由 --audit、--layers、--weather 和地图回归工具调用。
const Maps = preload("res://game/main/maps.gd")
var host: Maps


func _init(app: Maps):
	host = app


func audit_shops():
	var types := {}
	var positions := {}
	var count := 0
	for k in host.maps.size():
		var entry: Dictionary = host.maps[k]
		if int(entry.kind) not in [1, 6]:
			continue
		host.open_map(k)
		var origin := Vector2i(entry.origin[0], entry.origin[1])
		var totals := 0
		for loc in host.doors:
			var cell: Vector2i = loc - origin
			if !Rect2i(Vector2i.ZERO, host.grid.get_size()).has_point(cell):
				continue
			var target: String = host.doors[loc][2]
			if int(host.maps[host.by_code[target]].bank) != 2:
				continue
			var slot := host.board_feet.find(Vector2(cell) * 16. + Vector2(8., 16.))
			assert(
				(
					slot >= 0
					and (
						host.boards[slot].visible or (host.paper.visible and host.paper.city.signs.has(cell))
					)
				)
			)
			var frame := host.boards[slot].frame
			types[frame] = true
			positions[loc] = true
			totals += 1
			if entry.code == "02":
				assert(
					(
						frame
						== {
							Vector2i(13, 5): 3,
							Vector2i(25, 5): 5,
							Vector2i(25, 20): 2,
							Vector2i(13, 24): 4,
							Vector2i(25, 24): 0
						}[cell]
					)
				)
		assert(totals == host.board_feet.size())
		count += totals
	assert(types.size() == 6)
	print("PASS signs ", count, " placements at ", positions.size(), " distinct entrances")


func audit():
	host.set_process(false)
	host.tilted = false
	audit_shops()
	host.open_map(0)
	host.place_test(274, 124)
	host.route_step(Vector2.UP, "P37-5")
	assert(host.maps[host.index].source == 11 and host.frame_count == 16)
	assert(host.pos == Vector2(376, 456))
	print("PASS P37-5 village bank and cycle")
	host.place_test(23, 22)
	for f in 12:
		await RenderingServer.frame_post_draw
	host.tilted = true
	host.refresh()
	for raw in [false, true]:
		host.unlit = raw
		host.refresh()
		await RenderingServer.frame_post_draw
		host.get_viewport().get_texture().get_image().save_png(
			"res://build/village_raw.png" if raw else "res://build/village.png"
		)
	host.unlit = false
	await test_travel()
	host.unlit = true
	for k in host.maps.size():
		if host.maps[k].code not in ["00", "02", "03", "36", "32"]:
			continue
		host.open_map(k)
		if host.maps[k].code == "36":
			host.pos = Vector2(132, 39) * 16
			host.fly = true
		for j in 2:
			host.elapsed = j * 16.0 / 60.0 + .001
			host.refresh()
			await RenderingServer.frame_post_draw
			host.get_viewport().get_texture().get_image().save_png(
				"res://build/motion%s_%s.png" % [host.maps[k].code, j]
			)
	host.unlit = false
	host.open_map(0)
	host.pos = Vector2(285, 122) * 16 + Vector2(8, 8)
	host.form_up()
	host.dest = host.pos
	var saved_time := host.capture_time
	host.capture_time = 3.
	for rgb in [true]:
		for raw in [false, true]:
			host.unlit = raw
			host.refresh()
			await RenderingServer.frame_post_draw
			var path := "res://build/%s%s.png" % ["rgb", "_raw" if raw else ""]
			host.get_viewport().get_texture().get_image().save_png(path)
	host.capture_time = saved_time
	host.unlit = false
	for k in host.maps.size():
		host.open_map(k)
		assert(host.fly or host.valid(host.pos))
		await RenderingServer.frame_post_draw
		if host.maps[k].code in ["00", "01", "02", "0D", "04", "06", "80", "54"]:
			for mode in [false, true]:
				host.tilted = mode
				host.refresh()
				await RenderingServer.frame_post_draw
				host.get_viewport().get_texture().get_image().save_png(
					"res://build/camera_%s_%d.png" % [host.maps[k].code, int(mode)]
				)
			host.tilted = false
			host.unlit = true
			host.refresh()
			await RenderingServer.frame_post_draw
			host.get_viewport().get_texture().get_image().save_png(
				"res://build/plain" + host.maps[k].code + ".png"
			)
			host.unlit = false
			host.refresh()
			await RenderingServer.frame_post_draw
			host.get_viewport().get_texture().get_image().save_png(
				"res://build/top" + host.maps[k].code + ".png"
			)
	host.open_map(2)
	var origin := host.pos
	Input.action_press("ui_up")
	for frame in 10:
		host._process(.02)
	Input.action_release("ui_up")
	assert(host.pos.y < origin.y)
	assert(!host.valid(Vector2(8, 8)))
	host.populate_directory()
	assert(host.list.item_count == host.maps.size() and host.list.get_item_text(2).contains("徐州城"))
	host.choose(2)
	assert(host.index == 2)
	host.unlit = true
	host.refresh()
	await RenderingServer.frame_post_draw
	host.get_viewport().get_texture().get_image().save_png("res://build/unlit.png")
	host.unlit = false
	host.manual_zoom = true
	host.zoom = 1.85
	host.pos = Vector2(300, 255)
	host.form_up()
	host.refresh()
	await RenderingServer.frame_post_draw
	host.get_viewport().get_texture().get_image().save_png("res://build/walls.png")
	host.manual_zoom = false
	host.open_map(0)
	host.pos = Vector2(181 * 16, 180 * 16)
	host.fly = true
	host.refresh()
	await RenderingServer.frame_post_draw
	host.get_viewport().get_texture().get_image().save_png("res://build/seam.png")
	host.overview = true
	host.refresh()
	await RenderingServer.frame_post_draw
	host.get_viewport().get_texture().get_image().save_png("res://build/world.png")
	print("AUDIT ", host.maps.size())
	host.get_tree().quit()


func test_travel():
	# 桂阳小村的东、南出口在地图内部，树丛应一直延伸到出口外。
	host.open_map(1)
	host.place_test(290, 275)
	host.route_step(Vector2.UP, "R99-13")
	assert(host.grid.get_size() == Vector2i(64, 45) and host.pos == Vector2(376, 472))
	assert(host.grid.get_pixel(48, 25).g8 == 9 and host.grid.get_pixel(23, 30).g8 == 9)
	assert(host.grid.get_pixel(48, 29).r8 == 0x3d and host.grid.get_pixel(45, 30).r8 == 0x27)
	host.place_test(47, 25)
	host.route_step(Vector2.RIGHT, "01")
	assert(host.pos == Vector2(4648, 4408))
	host.route_step(Vector2.UP, "R99-13")
	var previous_distance := host.paper.distance
	host.manual_zoom = true
	host.zoom = 4.
	host.paper.distance = 12.
	host.place_test(19, 20)
	host.refresh()
	var expected_zoom := host.paper.zoom
	host.route_step(Vector2.UP, "S45-12")
	assert(
		(
			is_equal_approx(host.paper.zoom, expected_zoom)
			if host.paper.visible
			else (host.zoom == 4. and host.party[0].scale == Vector2(4, 4))
		)
	)
	host.backtrack()
	assert(
		(
			is_equal_approx(host.paper.zoom, expected_zoom)
			if host.paper.visible
			else (host.zoom == 4. and host.party[0].scale == Vector2(4, 4))
		)
	)
	host.paper.distance = previous_distance
	host.manual_zoom = false
	print("PASS fixed scale through room and return, tilted=", host.tilted)
	assert(host.maps[host.index].code == "R99-13" and host.pos == Vector2(312, 328))
	host.place_test(23, 29)
	host.route_step(Vector2.DOWN, "01")
	print("PASS Guiyang village boundary, house and both exits")
	host.open_map(0)
	host.place_test(287, 122)
	host.route_step(Vector2.UP, "8C")
	host.backtrack()
	assert(host.index == 0)
	host.place_test(321, 119)
	host.route_step(Vector2.UP, "02")
	assert(host.pos == Vector2(344, 456))
	host.place_test(10, 15)
	host.route_step(Vector2.UP, "0D")
	host.route_step(Vector2.DOWN, "02")
	assert(host.pos == Vector2(168, 248))
	host.place_test(13, 6)
	host.route_step(Vector2.UP, "P41-20")
	host.route_step(Vector2.DOWN, "02")
	host.place_test(21, 28)
	host.route_step(Vector2.DOWN, "00")
	assert(host.pos == Vector2(5144, 1912))
	host.place_test(356, 94)
	host.route_step(Vector2.UP, "04")
	host.route_step(Vector2.DOWN, "00")
	host.place_test(348, 90)
	host.route_step(Vector2.UP, "03")
	host.route_step(Vector2.LEFT, "00")
	host.place_test(285, 122)
	host.form_up(Vector2.DOWN)
	host.walk(Vector2.RIGHT, .1, 1)
	assert(
		(
			host.spots[1] != host.spots[0]
			and host.spots[1].distance_to(host.step_from) < 16
			and host.spots[0].x > host.step_from.x
		)
	)
	host.refresh()
	await RenderingServer.frame_post_draw
	host.get_viewport().get_texture().get_image().save_png("res://build/trio.png")
	host.open_map(2)
	host.place_test(10, 17)
	host.noclip = false
	host.route_step(Vector2.LEFT, "02")
	assert(host.pos.x == 168)
	host.noclip = true
	host.route_step(Vector2.LEFT, "02")
	assert(host.pos.x == 152)
	print("PASS travel and collision")


func layer_shots():
	host.set_process(false)
	var prefix := "before" if "--before" in OS.get_cmdline_user_args() else "after"
	host.capture_time = 3.
	for f in 25:
		await RenderingServer.frame_post_draw
	for spec in [
		["06", 24, 22],
		["80", 23, 35],
		["09", 5, 20],
		["18", 26, 9],
		["13", 8, 8],
		["00", 347, 89],
		["S41-6", 4, 4],
		["0D", 5, 14],
		["02", 21, 26],
		["02", 15, 23],
		["02", 10, 17],
		["P37-5", 23, 22],
		["02", 23, 4],
		["00", 285, 122],
		["80", 24, 24]
	]:
		host.open_map(host.by_code[spec[0]])
		host.place_test(spec[1], spec[2])
		host.manual_zoom = spec[0] in ["0D", "S41-6"]
		if host.manual_zoom:
			host.zoom = 6.
		host.refresh()
		await RenderingServer.frame_post_draw
		var path := "res://build/%s_%s_%s.png" % [prefix, spec[0], spec[1]]
		var result := host.get_viewport().get_texture().get_image().save_png(path)
		assert(result == OK)
		if (spec[0] == "02" and spec[1] == 23) or spec[0] == "00":
			for mode in [1, 2]:
				host.layer_view = mode
				host.refresh()
				await RenderingServer.frame_post_draw
				host.get_viewport().get_texture().get_image().save_png(
					"res://build/isolated%s_%d.png" % [spec[0], mode]
				)
			host.layer_view = 0
	host.get_tree().quit()


func weather_shots():
	host.set_process(false)
	host.get_node("Overlay").hide()
	var args := OS.get_cmdline_user_args()
	var before := "--before" in args
	var movie := "--movie" in args
	for f in 28:
		await RenderingServer.frame_post_draw
	for sample in [
		["80", 23, 19, 2.6],
		["02", 12, 16, 3.0],
		["04", 13, 48, 3.0],
		["00", 347, 89, 3.0],
		["06", 24, 22, 3.0],
		["32", 8, 33, 3.0],
		["00", 285, 122, 3.],
		["27", 11, 3, 3.]
	]:
		host.open_map(host.by_code[sample[0]])
		host.place_test(sample[1], sample[2])
		host.manual_zoom = true
		host.zoom = sample[3]
		for f in 72 if movie else 1:
			host.elapsed = 3.0 + f / 18.0
			host.capture_time = host.elapsed
			host.refresh()
			await RenderingServer.frame_post_draw
			var tag := "old" if before else "new"
			var path := "res://build/%s_%s_%d_%03d.png" % [tag, sample[0], sample[1], f]
			var capture := host.get_viewport().get_texture().get_image()
			if movie:
				capture.resize(800, 450, Image.INTERPOLATE_LANCZOS)
			var err := capture.save_png(path)
			assert(err == OK)
	host.get_tree().quit()
