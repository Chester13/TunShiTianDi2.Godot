extends SceneTree

var failures := 0


func check(ok: bool, label: String):
	if not ok:
		printerr("FAIL ", label)
		failures += 1


func cuts(layout: Image) -> int:
	var data := layout.get_data()
	var stride := layout.get_width() * 3
	var count := 0
	for i in range(0, data.size(), 3):
		if data[i] != 0x50:
			continue
		if i % stride > 0 and data[i - 3] == 3:
			count += 1
		if (i + 3) % stride > 0 and data[i + 3] == 3:
			count += 1
		if i >= stride and data[i - stride] == 3:
			count += 1
		if i + stride < data.size() and data[i + stride] == 3:
			count += 1
	return count


func _initialize():
	call_deferred("run")


func run():
	var folder := "res://build/world_edges"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			folder = arg.trim_prefix("--output=")
	var shots := "--shots" in OS.get_cmdline_user_args()
	if shots:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	var app = load("res://game/main.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	root.add_child(app)
	app.set_process(false)
	app.front.xuzhou()
	app.front.change(app.front.Mode.FIELD)
	app.front.field.encounters = false
	app.hidden_hud = true
	app.capture_time = 0.
	for row in [
		["00", 282, 68, "baima"],
		["00", 215, 31, "north"],
		["00", 319, 20, "jizhou"],
		["00", 55, 161, "chengdu"],
		["01", 84, 328, "south"],
		["05", 24, 23, "bowang"],
		["05", 16, 49, "forest"],
		["00", 282, 68, "return"]
	]:
		app.open_map(app.by_code[row[0]])
		app.place_test(row[1], row[2])
		app.fly = false
		app.refresh()
		var raw: Image = app.grid
		var view: Image = app.visual_grid
		check(
			raw.get_data() == app.map_library.images.image(app.maps[app.index].grid).get_data(),
			"original grid " + row[3]
		)
		check(app.paper.city.grid.get_data() == view.get_data(), "layers " + row[3])
		if row[0] == "05":
			check(view.get_pixel(64, 36) == raw.get_pixel(63, 36), "Bowang water")
			check(view.get_pixel(32, 51) == raw.get_pixel(30, 51), "Bowang canopy")
			var chest := Vector2i(24, 22)
			raw.set_pixelv(chest, Color8(1, 6, 0))
			check(app.display_grid(5, "05").get_pixelv(chest) == raw.get_pixelv(chest), "saved chest")
			raw.set_pixelv(chest, view.get_pixelv(chest))
		else:
			check(cuts(raw) == 854 and cuts(view) == 0, "mountain / sea " + row[3])
			var island: bool = row[3] == "south"
			check(app.island_view == island, "region " + row[3])
			if island:
				check(
					view.get_pixel(214, 23).r8 == 0x50 and view.get_pixel(80, 330).r8 == 0x42, "island alone"
				)
			else:
				# 西侧山体在河边由丘陵接到山脚，不再向左重复铺满同一种山。
				check(
					(
						view.get_pixel(271, 65).r8 == 0x26
						and view.get_pixel(272, 65).r8 == 7
						and view.get_pixel(273, 65).r8 == 3
					),
					"Hebei foothills"
				)
				for x in range(265, 280):
					check(
						view.get_pixel(x, 70).r8 == 0x42 and view.get_pixel(x, 71).r8 == 0x50,
						"Hebei coast " + str(x)
					)
				check(
					view.get_pixel(214, 23).r8 == 0x30 and view.get_pixel(80, 330).r8 != 0x42,
					"mainland alone"
				)
			check(raw.get_pixel(214, 23).r8 == 0x30 and raw.get_pixel(80, 330).r8 == 0x42, "FC shore pages")
			var ferry = app.front.campaign.ferry
			for tile in ferry.db.berths:
				var ship := Vector2i(tile[0], tile[1])
				if app.YAMATAI_AREA.has_point(ship) != island:
					continue
				check(view.get_pixelv(ship).r8 == 0x50, "ship " + str(ship))
			check(raw.get_pixel(215, 23).g8 < 9, "Huang's village is on land")
		if shots and row[3] != "return":
			for frame in 5:
				await RenderingServer.frame_post_draw
			check(root.get_texture().get_image().save_png(folder + "/" + row[3] + ".png") == OK, "screenshot")
	print("World edges failures ", failures)
	quit(1 if failures else 0)
