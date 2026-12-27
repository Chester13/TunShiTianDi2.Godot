extends SceneTree
## 用同一份原图、分层和全部动画相位验证山道补底。可直接针对导出的 PCK 运行。
const Library = preload("res://game/world/map_library.gd")
const Mountains = preload("res://game/rendering/mountains.gd")
var errors := 0
var checked := 0


func check(ok: bool, detail: String):
	checked += 1
	if not ok:
		if errors < 10:
			printerr("FAIL ", detail)
		errors += 1


func inspect_path(library: Library, code: String):
	var entry: Dictionary = library.maps[library.by_code[code]]
	var art := library.tile_set(entry, entry)
	var original: Image = library.images.image(entry.layers).duplicate()
	# 开箱时原本就把闭盖高度复制到 01，单独校验新遮罩的影响。
	original.fill_rect(Rect2i(16, 0, 16, 16), original.get_pixel(8, 8))
	if code == "63":
		check(art.mask.get_data() == original.get_data(), "lake shares atlas only")
		return
	var rocks: Image = original
	Mountains.rock_layers(rocks, art.atlas)
	var used := {}
	var grid := library.images.image(entry.grid)
	var corners := Vector2i.ZERO
	for row in grid.get_height():
		for col in grid.get_width():
			var tile := grid.get_pixel(col, row).r8
			used[tile] = true
			if tile == 0x12:
				corners.x += 1
			if tile == 0x13:
				corners.y += 1
	if code == "68":
		check(grid.get_pixel(48, 7).r8 == 0x12 and grid.get_pixel(57, 4).r8 == 0x13, "both reported corners")
	var changed := {}
	var edges := 0
	var frames := maxi(1, art.count)
	var invalid := 0
	for id in 256:
		var origin := Mountains.rock_origin(id)
		for y in 16:
			for x in 16:
				var p := origin + Vector2i(x, y)
				var before := rocks.get_pixelv(p)
				var after := art.mask.get_pixelv(p)
				var corner := id in [0x12, 0x13]
				if before.g8 >= 128 or after.r8 != before.r8 or after.b8 != before.b8:
					invalid += 1
				if corner and y < 8:
					if after.g8 not in [0x80 | (id + 2), 0xa0]:
						invalid += 1
				if (
					corner
					and y >= 8
					and (art.atlas.get_pixelv(p).r8 & 2) != (art.atlas.get_pixelv(p + Vector2i(32, 0)).r8 & 2)
				):
					invalid += 1
				if before == after:
					continue
				if after.g8 < 128 or before.g8 != 0 or after.r8 or after.b8:
					invalid += 1
				if id in used:
					changed[id] = true
					edges += 1
				if corner and y < 8:
					continue
				# 不能用真彩的亮度阈值删像素。检查每一帧的原图确实是外缘底黑。
				if art.atlas.get_pixelv(p).r8 & 2:
					invalid += 1
				if id in [0x3e, 0x3f, 0x54, 0x55] and y not in [0, 1, 14, 15]:
					invalid += 1
				if (
					after.g8 == 0x82
					and (y < 14 or (art.atlas.get_pixelv(origin + Vector2i(x, 15)).r8 & 2) != 0)
				):
					invalid += 1
				if after.g8 == 0xa0 and x > 1 and x < 14 and y > 1 and y < 14:
					invalid += 1
				if id in [0, 1, 0x10, 0x11, 0x28, 0x56, 0x57, 0x5e, 0x5f]:
					invalid += 1
	check(invalid == 0, "%s invalid mask pixels %d" % [code, invalid])
	check(changed.has(0x12) and changed.has(0x13), code + " exposed soil")
	check(
		art.shadow.get_data() == Library.Art.Relief.new().bake(entry, rocks).get_data(),
		code + " unchanged relief"
	)
	print(
		"PATH ",
		code,
		" tiles=",
		used.size(),
		" masked=",
		changed.size(),
		" pixels=",
		edges,
		" corners=",
		corners,
		" frames=",
		frames
	)


# 用 --phone-view 和真实渲染窗口检查崖底，包括左右同时超出原地图的角落。
# 相机上移两格，比较同一屏幕坐标，避免用非整数倍率下有舍入误差的屏幕偏移。
func inspect_rim():
	AudioServer.set_bus_mute(0, true)
	var host = load("res://game/maps.tscn").instantiate()
	root.add_child(host)
	host.set_process(false)
	host.set_process_input(false)
	host.get_node("Overlay").hide()
	for frame in 4:
		await RenderingServer.frame_post_draw
	for code in ["65", "66", "68"]:
		host.open_map(host.by_code[code])
		host.unlit = true
		host.capture_time = 0.
		host.hidden_hud = true
		host.tilted = true
		var size: Vector2i = host.grid.get_size()
		check(host.pass_rim, code + " mountain border")
		for col in [3, size.x / 2, size.x - 4]:
			var edge: Image
			for distance in [7, 9]:
				host.pos = Vector2(col, size.y - 1 - distance) * 16. + Vector2(8, 8)
				host.form_up(Vector2.LEFT, true)
				host.refresh()
				for frame in 3:
					await RenderingServer.frame_post_draw
				var image: Image = host.mobile_world.buffer.get_texture().get_image()
				var height := maxi(1, roundi(image.get_height() * .025))
				var bottom := image.get_region(
					Rect2i(0, image.get_height() - height, image.get_width(), height)
				)
				if not edge:
					edge = bottom
				else:
					check(edge.get_data() == bottom.get_data(), "%s cliff below column %d" % [code, col])
	print("PATH CHECKS ", checked, " errors ", errors)
	quit(int(errors > 0))


func _initialize():
	var library := Library.new()
	for code: String in Mountains.PATHS:
		inspect_path(library, code)
	inspect_path(library, "63")
	if "--phone-view" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless":
		call_deferred("inspect_rim")
		return
	print("PATH CHECKS ", checked, " errors ", errors)
	quit(int(errors > 0))
