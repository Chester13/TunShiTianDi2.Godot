extends SceneTree

var app
var output := ""
var failed := 0
var checked := 0


func _initialize():
	call_deferred("run")


func check(ok: bool, label: String):
	checked += 1
	if not ok:
		printerr("FAIL ", label)
		failed += 1


func snap(label: String):
	if output.is_empty():
		return
	for i in 4:
		await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(output.path_join(label + ".png")) == OK, label)


func verify(cell: Vector2i, slot: int):
	var stage = app.paper
	var label := str(app.maps[app.index].code, " ", cell, " slot ", slot)
	# 露天山道只画俯视层。检查当前地面和实际在场的队员，透视物件此时不会参与排序。
	if app.on_mountain():
		var ground: ColorRect = app.get_node("Landscape")
		var actor: Sprite2D = app.party[slot]
		var texture: Texture2D = ground.material.get_shader_parameter("grid")
		check(
			ground.is_visible_in_tree() and not stage.visible and texture != null, label + " mountain ground"
		)
		check(actor.is_visible_in_tree() and actor.z_index > ground.z_index, label + " mountain depth")
		check(actor.modulate.a == 1. and actor.self_modulate.a == 1., label + " mountain opacity")
		check(
			(
				Vector2i(app.spots[slot] / 16.) == cell
				and app.visual_grid.get_pixelv(cell) == app.grid.get_pixelv(cell)
			),
			label + " mountain grid"
		)
		if DisplayServer.get_name() != "headless":
			var shown := texture.get_image().get_pixelv(cell)
			check(shown.r8 == app.grid.get_pixelv(cell).r8 and shown.g8 == 6, label + " uploaded chest")
		return
	check(stage.actors[slot].visible, label + " actor")
	for obj in stage.all_items:
		if obj.kind != "chest" or obj.at != Vector2(cell) + Vector2(.5, 1.):
			continue
		for sprite in obj.sprites:
			check(sprite.visible and sprite.z_index < stage.actors[slot].z_index, label + " depth")
			check(not sprite.material.get_shader_parameter("behind"), label + " opacity")
		return
	check(false, label + " missing chest")


func check_maps():
	var maps := 0
	var boxes := 0
	var field = app.front.field
	for e in app.maps:
		var raw: Image = app.map_library.images.image(e.grid)
		var cells: Array[Vector2i] = []
		var data := raw.get_data()
		for i in range(0, data.size(), 3):
			if data[i] == 0 and data[i + 1] == 6:
				cells.append(Vector2i(i / 3 % raw.get_width(), i / 3 / raw.get_width()))
		if cells.is_empty():
			continue
		maps += 1
		boxes += cells.size()
		var origin := Vector2i(e.origin[0], e.origin[1])
		for opened in [false, true]:
			field.s.found.clear()
			if opened:
				for cell in cells:
					var key := "%d,%d" % [cell.x + origin.x, cell.y + origin.y]
					if field.army.db.chests.has(key):
						field.s.found[key] = true
			app.open_map(app.by_code[e.code])
			app.fly = false
			for cell in cells:
				var key := "%d,%d" % [cell.x + origin.x, cell.y + origin.y]
				if opened and not field.s.found.has(key):
					continue
				app.pos = Vector2(cell) * 16 + Vector2(8, 8)
				app.form_up(Vector2.LEFT, true)
				app.refresh()
				check(app.paper.city.grid.get_pixelv(cell).r8 == int(opened), e.code + " restored " + key)
				verify(cell, 0)
	print("Scanned ", maps, " maps, ", boxes, " chest tiles including alternate views")


func run():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			output = arg.trim_prefix("--output=")
	if output:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
	app = load("res://game/main.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	root.add_child(app)
	app.set_process(false)
	app.front.xuzhou()
	app.front.change(app.front.Mode.FIELD)
	var story = app.front.campaign
	var field = app.front.field
	field.encounters = false
	app.hidden_hud = true
	app.capture_time = 0.
	for id in [2, 3]:
		if id not in field.s.order:
			story.roster.join(id)
	field.s.order = [2, 1, 3]
	field.update_walk()
	field.s.found["57,277"] = true
	field.s.found["61,272"] = true
	app.open_map(app.by_code["03"])
	app.place_test(29, 7)
	for step in 5:
		if step:
			app.walk(Vector2.LEFT, app.step_seconds(), 1)
		app.refresh()
		if step < 2:
			continue
		verify(Vector2i(27, 7), step - 2)
		if step == 2:
			await snap("closed")
			app.update_chests(app.maps[app.index], false, "59,277")
			check(app.grid.get_pixel(27, 7).r8 == 1, "opened")
			verify(Vector2i(27, 7), 0)
			await snap("open")
		else:
			await snap("follow" + str(step - 2))
	app.place_test(27, 9)
	app.refresh()
	await snap("away")
	if "--scan" in OS.get_cmdline_user_args():
		check_maps()
	print("Chest layers ", checked, " checks, ", failed, " failures")
	quit(int(failed > 0))
