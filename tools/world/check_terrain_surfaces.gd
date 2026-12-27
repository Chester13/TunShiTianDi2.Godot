extends SceneTree
## 以实机地图镜头复查山道云层、洞窟台沿及城墙外沿。截图写到参数指定的独立目录。
const VIEWS := [
	["66", 127, 31, Vector2.UP],
	["61", 11, 49, Vector2.LEFT],
	["91", 19, 26, Vector2.LEFT],
	["38", 8, 24, Vector2.LEFT]
]
const FENCES := [
	["57", 23, 26, Vector2.LEFT],
	["57", 17, 24, Vector2.UP, .245],
	["57", 17, 24, Vector2.UP, -.245],
	["82", 6, 12, Vector2.LEFT],
	["82", 27, 6, Vector2.LEFT],
	["2C", 7, 12, Vector2.LEFT],
	["83", 8, 24, Vector2.UP],
	["9B", 25, 23, Vector2.UP],
	["24", 22, 20, Vector2.UP]
]
const LEDGES := [
	["5D", 34, 26, Vector2.LEFT],
	["5D", 23, 29, Vector2.RIGHT],
	["5D", 21, 40, Vector2.DOWN],
	["5D", 21, 13, Vector2.UP],
	["5D", 21, 11, Vector2.UP],
	["5D", 21, 19, Vector2.UP],
	["5D", 18, 21, Vector2.UP, -.245],
	["5D", 18, 21, Vector2.UP, .245],
	["61", 33, 5, Vector2.UP],
	["61", 42, 30, Vector2.DOWN],
	["61", 6, 8, Vector2.DOWN],
	["61", 73, 8, Vector2.DOWN],
	["61", 47, 47, Vector2.UP]
]
const MORE := [
	["66", 127, 32, Vector2.UP],
	["61", 11, 47, Vector2.LEFT],
	["91", 21, 25.5, Vector2.LEFT],
	["65", 17, 2, Vector2.RIGHT],
	["36", 132, 13, Vector2.LEFT],
	["68", 57, 5, Vector2.RIGHT],
	["62", 29, 10, Vector2.UP],
	["5D", 18, 21, Vector2.UP],
	["61", 67, 23, Vector2.UP],
	["61", 29, 35, Vector2.UP],
	["42", 24, 26, Vector2.RIGHT],
	["4C", 25, 26, Vector2.DOWN],
	["38", 14, 26, Vector2.UP],
	["38", 25, 25, Vector2.LEFT],
	["91", 3, 25, Vector2.LEFT],
	["38", 8, 24, Vector2.LEFT, -.245],
	["38", 8, 24, Vector2.LEFT, .245],
	["61", 11, 47, Vector2.LEFT, .245],
	["61", 11, 47, Vector2.LEFT, -.245],
	["66", 127, 32, Vector2.UP, .245]
]
const PEAKS := [
	["68", 49, 1, Vector2.LEFT],
	["68", 49, 1, Vector2.LEFT, -.245],
	["68", 49, 1, Vector2.LEFT, .245],
	["68", 57, 5, Vector2.RIGHT, -.245],
	["68", 57, 5, Vector2.RIGHT, .245],
	["68", 50, 3, Vector2.UP],
	["68", 49, 8, Vector2.LEFT],
	["68", 54, 1, Vector2.LEFT],
	["68", 68, 6, Vector2.DOWN],
	["68", 74, 14, Vector2.DOWN, .245],
	["65", 38, 27, Vector2.UP],
	["65", 42, 37, Vector2.DOWN, -.245],
	["65", 14, 3, Vector2.LEFT, -.245],
	["65", 34, 3, Vector2.RIGHT, .245],
	["66", 122, 28, Vector2.UP],
	["66", 122, 34, Vector2.DOWN, .245],
	["66", 12, 2, Vector2.RIGHT],
	["36", 134, 22, Vector2.DOWN, .245],
	["36", 134, 34, Vector2.DOWN],
	["36", 92, 12, Vector2.RIGHT]
]
var host
var errors := 0
var outside_count := 0
var base_count := 0
var post_count := 0
var corner_count := 0
var march_frames := 0


func check(ok: bool, label: String):
	if ok:
		return
	if errors < 12:
		push_error(label)
	errors += 1


func _initialize():
	call_deferred("run")


func run():
	var args := OS.get_cmdline_user_args()
	var output := args[0]
	DirAccess.make_dir_recursive_absolute(output)
	host = load("res://game/maps.tscn").instantiate()
	root.add_child(host)
	host.set_process(false)
	host.set_process_input(false)
	host.bgm.volume_db = -80.
	host.hidden_hud = true
	host.fly = false
	host.capture_time = 3.
	for i in 4:
		await RenderingServer.frame_post_draw
	if "--terrain-audit" in args:
		await audit(output)
	if "--terrain-saves" in args:
		await mountain_saves(output)
	if "--peaks" in args:
		for view in PEAKS:
			await snapshot(output, view, true)
	if "--focus" not in args:
		for view in VIEWS:
			await snapshot(output, view, true)
			if "--flat" in args:
				await snapshot(output, view, false)
	if "--ledges" in args:
		for view in LEDGES:
			await snapshot(output, view, true)
	if "--fences" in args:
		for view in FENCES:
			await snapshot(output, view, true)
	if "--more" in args:
		for view in MORE:
			await snapshot(output, view, true)
	host.queue_free()
	await process_frame
	await process_frame
	print("TERRAIN DONE errors=", errors)
	quit(1 if errors else 0)


func snapshot(output: String, view: Array, tilt: bool):
	host.tilted = tilt
	host.open_map(host.by_code[view[0]])
	host.paper.tilt = view[4] if view.size() > 4 else 0.
	host.pos = Vector2(view[1], view[2]) * 16 + Vector2(8, 8)
	host.form_up(view[3], true)
	for i in 3:
		host.spots[i] = host.pos - view[3] * 16. * float(i)
		if view[0] == "61" and view[1] == 11 and view[2] == 47 and i == 2:
			host.spots[i] = host.pos + Vector2(16, 16)
		host.goals[i] = host.spots[i]
	host.refresh()
	for i in 5:
		await RenderingServer.frame_post_draw
	var shot := root.get_texture().get_image()
	var title := "%s_%s_%s%s" % [view[0], view[1], view[2], "" if tilt else "_flat"]
	if view.size() > 4:
		title += "_right" if view[4] > 0. else "_left"
	print(title, " ", shot.get_size(), " tilted=", host.paper.visible, " anchor=", host.pos)
	if shot.save_png(output.path_join(title + ".png")) != OK:
		errors += 1
	return shot


func city_edges(code: String):
	var city = host.paper.city
	var grid: Image = city.floor_grid
	var plan: Image = host.paper.terrain.get_texture().get_image()
	var size := grid.get_size()
	var fill := 0x26 if code in ["42", "4C", "91"] else 0x2f
	check(
		city.exterior_floor == fill and host.mat.get_shader_parameter("backdrop_tile") == fill,
		"city base " + code
	)
	for y in range(-2, size.y + 2):
		for x in range(-2, size.x + 2):
			var at := Vector2i(x, y)
			var near_cell := at.clamp(Vector2i.ZERO, size - Vector2i.ONE)
			if at != near_cell:
				var tile := 0x54 if grid.get_pixelv(near_cell).g8 == 10 else fill
				var actual := plan.get_pixel(x + 32, y + 32).r8
				check(actual == tile, "edge " + str([code, at, actual, tile]))
				outside_count += 1
			elif city.wall_plan and city.wall_plan.get_pixelv(at).r8 and y + 2 < size.y:
				for dx in 16:
					check(
						city.shade_map.get_pixel(x * 16 + dx, (y + 2) * 16 + 1).r8 == 255,
						"wall base " + str([code, at, dx])
					)
				base_count += 1


func check_posts(bank: int, code: String) -> bool:
	var city = host.paper.city
	var grid: Image = city.grid
	var expected := {}
	for y in grid.get_height():
		for x in grid.get_width():
			var slot := grid.get_pixel(x, y).r8
			var column: int = city.Fences.post(bank, slot)
			if column < 0:
				continue
			expected[Vector2(x + .5, y + 1.)] = column
			post_count += 1
			if y + 1 < grid.get_height() and city.Fences.corner(bank, grid.get_pixel(x, y + 1).r8):
				expected[Vector2(x + .5, y + 2.)] = column
				corner_count += 1
	var present := not expected.is_empty()
	for item in city.pieces:
		if item.kind != "fence":
			continue
		check(expected.get(item.at, -1) == item.post, "fence " + str([code, item.at]))
		expected.erase(item.at)
	check(expected.is_empty(), "missing fence " + str([code, expected]))
	return present


func check_rock(code: String):
	var source: Image = host.map_library.images.tags(host.maps[host.by_code[code]].key)
	var mask: Image = host.layer_masks
	var count := 0
	for y in 16:
		for x in 16:
			var a := Vector2i(128 + x, 32 + y)
			var b := Vector2i(96 + x, 80 + y)
			var original := source.get_pixelv(a)
			var keep := (original.r8 & 32) != 0
			var v := mask.get_pixelv(a)
			check(
				v == mask.get_pixelv(b) and (v.r8 == 1) == keep and (v.b8 != 0) == keep,
				code + " rock alpha " + str(a)
			)
			if keep:
				count += 1
	check(count == 210, code + " rock silhouette")


func mountain_walk(code: String, x: int, y: int, dir: Vector2, steps: int):
	host.fly = false
	host.noclip = false
	host.gate_delay = 0.
	host.place_test(x, y)
	var origin: Vector2 = host.pos
	for d: Vector2 in [dir, -dir]:
		var start: Vector2 = host.pos
		for tick in steps * 8:
			if tick == steps * 4:
				host.tilted = !host.tilted
			host.walk(d, 1. / 60., 1)
			host.refresh()
			march_frames += 1
			check(
				host.pos == start + d * 2. * float(tick + 1) and host.maps[host.index].code == code,
				"walking " + str([code, x, y, d, tick, host.pos])
			)
			check(!host.paper.visible and host.lens == host.FLAT, "flat while moving " + code)
			for i in 3:
				if !host.party[i].visible:
					continue
				check(host.cast_feet[i] == host.spots[i] + Vector2(0, 4.5), "mountain foot " + code)
				var delta: Vector2 = host.party[i].position - host.party[0].position
				check(delta.is_equal_approx((host.spots[i] - host.pos) * host.zoom), "mountain party " + code)
	check(host.pos == origin, "mountain return " + code)


func audit(output: String):
	var field = host.front.field
	for view in [
		["65", 17, 2, Vector2.RIGHT],
		["66", 127, 32, Vector2.UP],
		["68", 57, 5, Vector2.RIGHT],
		["36", 132, 13, Vector2.LEFT],
		["62", 29, 10, Vector2.UP]
	]:
		var code: String = view[0]
		var frames := []
		for pref in [true, false]:
			var shot: Image = await snapshot(output, view, pref)
			check(
				(
					host.on_mountain()
					and host.lens == host.FLAT
					and !host.paper.visible
					and host.get_node("Landscape").visible
				),
				"flat " + code
			)
			check(
				(
					host.grid.get_data()
					== host.map_library.images.image(host.maps[host.by_code[code]].grid).get_data()
				),
				"unchanged raw " + code
			)
			check(field.option(7)[1] == "正俯视", "menu " + code)
			var position: Vector2 = host.pos
			frames.append(shot.get_data())
			field.pages.append({"id": "settings", "rows": [7], "pos": 0})
			field.adjust(0, 1)
			field.adjust(0, -1)
			field.pages.pop_back()
			# 直接扰动隐藏的斜视相机以验证正俯视独立性，复原后再拍城镇和洞窟。
			var pitch: float = host.paper.pitch
			var tilt: float = host.paper.tilt
			host.paper.move_camera(Vector2(.2, .04))
			host.refresh()
			for j in 3:
				await RenderingServer.frame_post_draw
			check(host.tilted == pref and !host.paper.visible and host.pos == position, "locked " + code)
			check(shot.get_data() == root.get_texture().get_image().get_data(), "camera input " + code)
			host.paper.pitch = pitch
			host.paper.tilt = tilt
			host.overview = true
			host.refresh()
			check(!host.paper.visible and host.lens == host.FLAT, "overview " + code)
			host.overview = false
			host.open_map(host.index, false, -1, true, true)
			check(!host.paper.visible and host.lens == host.FLAT, "redraw " + code)
			if code in ["65", "68"]:
				check_rock(code)
			host.open_map(host.by_code["38"])
			check(host.paper.visible == pref and host.tilted == pref, "restore " + code)
		check(frames[0] == frames[1], "preference changed pixels " + code)
		print("MOUNTAIN ", code, " equal=", frames[0] == frames[1])
	host.tilted = true
	for test in [
		["65", 13, 2, Vector2.RIGHT, 21],
		["66", 122, 34, Vector2.UP, 8],
		["68", 53, 1, Vector2.RIGHT, 3],
		["36", 134, 34, Vector2.UP, 21],
		["62", 14, 2, Vector2.DOWN, 2]
	]:
		host.open_map(host.by_code[test[0]])
		mountain_walk.callv(test)
	var cities := 0
	var yards := 0
	for entry in host.maps:
		var bank := int(entry.bank)
		if entry.kind != 1 and bank not in [6, 7, 8] and entry.code != "63":
			continue
		host.open_map(host.by_code[entry.code])
		host.refresh()
		for j in 3:
			await RenderingServer.frame_post_draw
		check(host.paper.visible and host.paper.key == entry.code, "stage restored " + entry.code)
		if entry.kind == 1:
			city_edges(entry.code)
			cities += 1
		elif bank in [6, 7, 8] and check_posts(bank, entry.code):
			yards += 1
	check(cities == 32 and yards == 9 and post_count == 83, "coverage " + str([cities, yards, post_count]))
	print(
		"TERRAIN AUDIT cities=",
		cities,
		" exterior=",
		outside_count,
		" wall bases=",
		base_count,
		" fence maps=",
		yards,
		" posts=",
		post_count,
		" corners=",
		corner_count,
		" march frames=",
		march_frames
	)


func mountain_saves(output: String):
	var field = host.front.field
	var story = host.front.campaign
	var folder: String = field.records.folder
	field.records.folder = output.path_join("scratch-" + str(OS.get_process_id()))
	field.encounters = false
	field.army.reset(true)
	field.s.chapter = 6
	field.s.flags.chapter_six = story.Six.Step.BEIFA
	for id in [1, 2, 3, 8]:
		story.roster.join(id)
	story.roster.sync_story()
	var count := 0
	for view in [["36", 134, 23], ["65", 17, 2], ["66", 122, 28], ["68", 57, 5], ["62", 14, 3]]:
		var code: String = view[0]
		for pref in [true, false]:
			host.tilted = pref
			host.open_map(host.by_code[code])
			host.fly = false
			host.place_test(view[1], view[2])
			var saved: Vector2 = host.pos
			if not field.records.write(8):
				check(false, "write " + code + " " + field.records.save_error)
				continue
			host.open_map(host.by_code["38"])
			check(host.paper.visible == pref, "prior camera " + code)
			check(field.records.restore(8), "restore " + code)
			for j in 2:
				await RenderingServer.frame_post_draw
			check(host.maps[host.index].code == code and host.pos == saved, "saved position " + code)
			check(
				host.tilted == pref and host.lens == host.FLAT and !host.paper.visible, "loaded angle " + code
			)
			count += 1
	field.records.folder = folder
	print("TERRAIN SAVES restored=", count, " errors=", errors)
