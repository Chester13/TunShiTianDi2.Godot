extends SceneTree


## 窗口模式核查最终帧，覆盖奇数尺寸、移动中的队伍、房间和招牌。
func _initialize():
	call_deferred("run")


func check_grid(shot: Image, scale: int, center: Vector2i, code: String, world = null):
	# 完整像素区缩回源分辨率再按最近邻放大，必须逐字节相同。
	var size := shot.get_size()
	var origin := center % scale
	var cells := (size - origin) / scale
	var area := shot.get_region(Rect2i(origin, cells * scale))
	var check := area.duplicate() as Image
	check.resize(cells.x, cells.y, Image.INTERPOLATE_NEAREST)
	check.resize(area.get_width(), area.get_height(), Image.INTERPOLATE_NEAREST)
	if world != null and scale == 5:
		# 真彩水流在 5 倍时左右各有一列位于过渡带。中心必须是 0x50 原像素，
		# 边缘只允许混入同一行相邻水纹的 10%，其余仍逐字节比较。
		var wave: Image = world.mat.get_shader_parameter("painted").get_image().get_region(
			Rect2i(0, 80, 16, 16)
		)
		wave.convert(Image.FORMAT_RGB8)
		var top := Vector2i(world.pos) + (origin - center) / scale
		for y in cells.y:
			for x in cells.x:
				var p := top + Vector2i(x, y)
				var at := Vector2i(x, y) * scale
				var c := check.get_pixelv(at)
				if c != wave.get_pixelv(p % 16):
					continue
				for side in [-1, 1]:
					var edge := at.x + (0 if side < 0 else scale - 1)
					var expected := c.lerp(wave.get_pixelv((p + Vector2i(side, 0)) % 16), .1)
					for row in scale:
						var value := area.get_pixel(edge, at.y + row)
						var error := value - expected
						assert(
							maxf(absf(error.r), maxf(absf(error.g), absf(error.b))) <= 1. / 255.,
							"Unexpected water edge"
						)
						check.set_pixel(edge, at.y + row, value)
	assert(area.get_data() == check.get_data(), "Pixel grid mismatch " + code)


func run():
	var app = load("res://game/maps.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	app.get_node("Overlay").hide()
	app.unlit = true
	assert(app.tilted and app.paper.visible)
	# F1 的正俯视档负责 16×16 的整数像素核验。
	app.tilted = false
	var toggle := InputEventKey.new()
	toggle.keycode = KEY_F3
	toggle.pressed = true
	for spec in [["02", 12, 16], ["00", 285, 122], ["0D", 7, 6], ["51", 23, 4]]:
		app.open_map(app.by_code[spec[0]])
		app.place_test(spec[1], spec[2])
		app.elapsed = .33
		app.refresh()
		await RenderingServer.frame_post_draw
		var rgb := root.get_texture().get_image().get_data()
		app._input(toggle)
		app.refresh()
		await RenderingServer.frame_post_draw
		assert(app.unlit and rgb == root.get_texture().get_image().get_data())
		print("PASS F3 does not switch palette ", spec[0])
	# 地图在 1080 高时为 4 倍。这里只测整数倍率，保留奇数宽度的中心对齐检查。
	for size: Vector2i in [
		Vector2i(2400, 1350),
		Vector2i(1920, 1080),
		Vector2i(1440, 810),
		Vector2i(1031, 810),
		Vector2i(960, 540)
	]:
		if app.front.field.is_fullscreen():
			root.mode = Window.MODE_WINDOWED
		root.size = size
		for frame in 4:
			await RenderingServer.frame_post_draw
		var scale := roundi(size.y * 4. / 1080.)
		for code in ["13", "02", "00"]:
			app.open_map(app.by_code[code])
			if code == "13":
				app.place_test(5, 7)
			if code == "02":
				app.place_test(13, 6)
			if code == "00":
				app.place_test(285, 122)
				app.walk(Vector2.RIGHT, .073, 1)
			app.refresh()
			await RenderingServer.frame_post_draw
			var shot := root.get_texture().get_image()
			assert(shot.get_size() == size and app.zoom == scale)
			assert(app.party[0].scale == Vector2.ONE * scale)
			var center := Vector2i(app.map_anchor(Vector2(size)))
			check_grid(shot, scale, center, code + " RGB", app if code == "00" else null)
			if code == "13":
				var atlas: Image = app.map_library.images.image(app.maps[app.index].tiles)
				var tile := atlas.get_region(Rect2i(16, 16, 16, 16))
				tile.resize(16 * scale, 16 * scale, Image.INTERPOLATE_NEAREST)
				tile.convert(shot.get_format())
				# 不同窗口下取同一排的 0x11 地砖，逐像素对照原图。
				var offset := Vector2i(2, 7) * 16 - Vector2i(app.pos)
				var actual := shot.get_region(Rect2i(center + offset * scale, Vector2i(16, 16) * scale))
				assert(tile.get_data() == actual.get_data(), "painted floor tile mismatch")
			print("PASS ", code, " ", size, " x", scale)
	root.size = Vector2i(1280, 720)
	for frame in 4:
		await RenderingServer.frame_post_draw
	# 下面的固定取样框按 3 倍记录，需让远端的地形和整间房屋都在画面内。
	app.manual_zoom = true
	app.zoom = 3.
	# 周仓山寨两张分屏，关闭光影后逐格比对真彩泥地。
	app.open_map(app.by_code["06"])
	var camp: Image = preload("res://assets/maps/tiles/06.png")
	for row in [6, 20]:
		app.place_test(23, row)
		app.fly = true
		app.refresh()
		# 第 24 行的 NPC 描边盖住上一行泥地，核对底图时单独隐藏人物层。
		for npc in app.people.active:
			npc.flat.hide()
		await RenderingServer.frame_post_draw
		var shot := root.get_texture().get_image()
		var points := (
			[Vector2i(25, 4), Vector2i(27, 5), Vector2i(30, 7), Vector2i(27, 10)]
			if row == 6
			else [Vector2i(20, 23), Vector2i(21, 23), Vector2i(22, 23), Vector2i(23, 23)]
		)
		for point: Vector2i in points:
			var origin := Vector2i(640, 360) + (point - Vector2i(23, row)) * 48 - Vector2i(24, 24)
			var crop := shot.get_region(Rect2i(origin, Vector2i(48, 48)))
			var tile := camp.get_region(Rect2i(16 * (8 + ((point.x + point.y % 15) & 1)), 16, 16, 16))
			tile.resize(48, 48, Image.INTERPOLATE_NEAREST)
			tile.convert(shot.get_format())
			assert(tile.get_data() == crop.get_data(), "Unexpected shadow on camp ground " + str(point))
	print("PASS camp ground and cliff shadows")
	# 超出格网的补景只续地形。用同图集的原格核对树冠、树干、岸角、坡边和水面。
	var exterior_count := 0
	for spec in [
		["05", 78, 8, [[80, 6, 4], [80, 7, 12], [81, 7, 13], [80, 8, 32], [80, 11, 58]]],
		["05", 78, 52, [[80, 52, 6], [81, 52, 7], [80, 53, 3]]],
		["05", 4, 73, [[3, 75, 16], [4, 75, 32], [5, 75, 32], [6, 75, 11]]],
		["5F", 42, 13, [[40, 15, 5], [41, 16, 12], [40, 17, 9]]],
		["5E", 1, 7, [[-1, 5, 9], [-1, 6, 9], [-1, 8, 9]]],
		["09", 7, 1, [[2, -1, 10], [3, -1, 24], [10, -1, 214]]],
		["06", 16, 28, [[15, 30, 10], [16, 30, 25], [17, 30, 24]]],
		["57", 42, 1, [[42, -1, 99], [43, -1, 99]]]
	]:
		app.open_map(app.by_code[spec[0]])
		app.place_test(spec[1], spec[2])
		app.fly = true
		app.elapsed = 0.
		app.refresh()
		await RenderingServer.frame_post_draw
		var shot := root.get_texture().get_image()
		var atlas: Image = app.map_library.images.image(app.maps[app.index].tiles)
		var origin := Vector2i(app.map_anchor(Vector2(shot.get_size())) - app.pos * app.zoom)
		for point in spec[3]:
			var pos := Vector2i(point[0], point[1])
			var expected := Vector2i(int(point[2]) % 16, int(point[2]) >> 4)
			var tile := atlas.get_region(Rect2i(expected * 16, Vector2i(16, 16)))
			if app.maps[app.index].kind == 5:
				# 与图内同样使用原始分层，透过树干和叶缘看到草地。
				for y in 16:
					for x in 16:
						var part: Color = app.layer_masks.get_pixelv(expected * 16 + Vector2i(x, y))
						if part.r8 == 0 and part.g8 > 0:
							tile.set_pixel(
								x, y, atlas.get_pixel((part.g8 % 16) * 16 + x, (part.g8 >> 4) * 16 + y)
							)
			tile.convert(Image.FORMAT_RGB8)
			tile.resize(48, 48, Image.INTERPOLATE_NEAREST)
			tile.convert(shot.get_format())
			var actual := shot.get_region(Rect2i(origin + pos * 48, Vector2i(48, 48)))
			assert(actual.get_data() == tile.get_data(), "Exterior mismatch " + spec[0] + str(pos))
			exterior_count += 1
	print("PASS exterior tiles ", exterior_count)
	# 阴影关闭时，从香炉、桌腿、王座、屏风和兵器架间隙看到的必须是原始地面。
	for spec in [
		["1A", [[4, 5, 5, 14, 0x31], [2, 7, 8, 14, 0x31], [7, 5, 7, 4, 0x31], [8, 3, 9, 15, 0x55]]],
		[
			"0D",
			[
				[7, 5, 7, 15, 0x31],
				[7, 5, 7, 14, 0x47],
				[7, 4, 0, 11, 0x46],
				[7, 3, 8, 15, 0x31],
				[5, 6, 6, 14, 0x48],
				[2, 4, 3, 6, 0x34]
			]
		],
		["0E", [[7, 5, 0, 0, 0x58], [7, 5, 7, 15, 0x94], [2, 5, 7, 6, 0x78], [6, 2, 7, 15, 0x78]]],
		["13", [[4, 5, 9, 14, 0x11], [4, 6, 8, 14, 0x11]]]
	]:
		app.open_map(app.by_code[spec[0]])
		app.place_test(7, 6)
		app.fly = true
		app.unlit = true
		app.refresh()
		await RenderingServer.frame_post_draw
		var frame := root.get_texture().get_image()
		var atlas: Image = app.map_library.images.image(app.maps[app.index].tiles)
		for pt in spec[1]:
			var xy := Vector2i(pt[2], pt[3])
			var at := (
				Vector2i(640, 360)
				+ ((Vector2i(pt[0], pt[1]) - Vector2i(7, 6)) * 16 + xy - Vector2i(8, 8)) * 3
			)
			var source := Vector2i(int(pt[4]) % 16, int(pt[4]) >> 4) * 16 + xy
			assert(
				frame.get_pixelv(at).to_html(false) == atlas.get_pixelv(source).to_html(false),
				"Floor mismatch " + spec[0] + str(pt)
			)
		print("PASS unlit furniture ", spec[0])
	# 用房间的实际地图格范围，避免把旧窗口中的屏幕坐标当成房间边界。
	for spec in [["1A", 6, 10, Rect2i(0, 0, 16, 15)], ["S45-12", 7, 6, Rect2i(4, 0, 10, 10)]]:
		app.open_map(app.by_code[spec[0]])
		app.place_test(spec[1], spec[2])
		for raw in [true, false]:
			app.unlit = raw
			app.refresh()
			await RenderingServer.frame_post_draw
			var frame := root.get_texture().get_image()
			frame.convert(Image.FORMAT_RGB8)
			var cells: Rect2i = spec[3]
			var base := Vector2i(app.map_anchor(Vector2(frame.get_size())) - app.pos * app.zoom)
			var room := Rect2i(base + cells.position * 48, cells.size * 48)
			frame.fill_rect(room.intersection(Rect2i(Vector2i.ZERO, frame.get_size())), Color.BLACK)
			var black := PackedByteArray()
			black.resize(1280 * 720 * 3)
			assert(frame.get_data() == black, "Non-black room exterior " + spec[0])
		print("PASS black exterior ", spec[0])
	# 倾斜视角先抽出河坝墙体，补景读到的是脚下的泥地。北端两格外仍须为水。
	app.tilted = true
	app.open_map(app.by_code["57"])
	app.place_test(42, 3)
	app.refresh()
	for i in 4:
		await RenderingServer.frame_post_draw
	var plan: Image = app.paper.terrain.get_texture().get_image()
	for x in [42, 43]:
		var water := plan.get_pixel(x + 32, 31)
		assert(water.r8 == 0x63 and water.g8 == 10 and water.b8 == 255, "Tilted dam edge " + str(x))
	print("PASS tilted dam exterior")
	quit()
