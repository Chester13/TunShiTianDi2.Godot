extends SceneTree
## 验证御座遮挡、皇帝六帧换色和同图案人物。--shots 在窗口模式保存对照画面。
var app
var errors := 0
var output := "res://build/court_alignment/check"
var shots := false


func _initialize():
	call_deferred("run")


func check(ok: bool, why: String):
	if ok:
		return
	errors += 1
	printerr("FAIL ", app.maps[app.index].code, " ", why)


func snap(tag: String):
	if not shots:
		return
	for i in 3:
		await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(output.path_join(tag + ".png")) == OK, tag)


func original(sheet: int) -> Image:
	return app.people.atlas.get_region(Rect2i(0, sheet * 16, 96, 16))


func check_costume(npc):
	var base := original(int(npc.data.sheet))
	var dyed := base.duplicate() as Image
	app.people.Palette.emperor(dyed)
	if shots:
		check(npc.sheet.flat.get_image().get_data() == dyed.get_data(), "flat sheet")
		var plain: Image = npc.sheet.plain.get_image()
		for f in 6:
			check(
				(
					plain.get_region(Rect2i(f * 18 + 1, 1, 16, 16)).get_data()
					== dyed.get_region(Rect2i(f * 16, 0, 16, 16)).get_data()
				),
				"HD frame " + str(f)
			)
	# 换色后每个颜色仍能还原为唯一的原图色号，包括透明区。
	var ink := {}
	for frame in 6:
		var colors := {}
		for y in 16:
			for x in range(frame * 16, frame * 16 + 16):
				var a := base.get_pixel(x, y).to_rgba32()
				var b := dyed.get_pixel(x, y).to_rgba32()
				check((a & 255) == (b & 255), "alpha")
				check(ink.get(b, a) == a, "merged source pixels")
				ink[b] = a
				colors[b] = true
		check(colors.size() >= 12, "palette " + str(frame))
	check(app.people.portrait(npc.id) == null, "no new portrait")
	print("EMPEROR six frames, colors=", ink.size() - 1)


func layers(npc):
	app.refresh()
	var stage = app.paper
	if app.tilted:
		var throne
		for piece in stage.all_items:
			if piece.kind == "throne":
				throne = piece.sprites.back()
		check(throne != null and throne.visible and npc.body.visible, "throne and resident")
		check(
			throne.z_index < npc.body.z_index and npc.body.z_index < stage.actors[0].z_index,
			"throne < resident < party"
		)
		check(
			(
				stage.actors[0].z_index < stage.actors[1].z_index
				and stage.actors[1].z_index < stage.actors[2].z_index
			),
			"party order"
		)
		check(not npc.shadow.visible, "no floating shadow")
		var foot: Vector2 = app.actor_foot(npc.at) / 16.
		var floor_point: Vector2 = stage.project(foot)
		var heel: Vector2 = npc.body.position + Vector2.DOWN * stage.ratio(foot) * stage.ACTOR_CENTER
		check(heel.distance_to(floor_point) < .01, "standing on dais at NPC cell")
		check(throne.material.get_shader_parameter("foot") == foot, "throne and ground anchor aligned")
	else:
		check(npc.flat.visible and npc.flat.z_index < app.party[0].z_index, "flat order")
	check(app.people.look(app, app.pos, Vector2.UP) == npc, "talk tile")


# 关闭光影后，两根金柱内侧从墙顶到地面都要逐行对应原帘纹。
func check_curtain(center: int):
	var stage = app.paper
	app.place_test(center, 6)
	var unlit: bool = app.unlit
	app.unlit = true
	app.refresh()
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	for x: int in [center - 5, center + 5]:
		var tile := int(app.grid.get_pixel(x, 2).r8)
		check(tile in [0x44, 0x45], "curtain tile")
		var source: Vector2i = stage.city.pos(tile)
		for y in 16:
			var at := Vector2(x + 8.5 / 16., 3.)
			var h: float = stage.wall_height() * (1. - (y + .5) / 16.)
			var p := Vector2i(stage.project(at, -h))
			var actual := frame.get_pixelv(p)
			var expected: Color = stage.city.atlas.get_pixelv(source + Vector2i(8, y))
			check(actual.to_html(false) == expected.to_html(false), "curtain %d row %d" % [x, y])
	app.unlit = unlit


func press(key: Key):
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	app._input(event)
	app.refresh()


func view_pixels() -> PackedByteArray:
	for i in 2:
		await RenderingServer.frame_post_draw
	return root.get_texture().get_image().get_data()


func check_lighting():
	# 全程用实际 F 键。固定机位、动画相位与 HUD，避免提示文字导致假阳性。
	var stage = app.paper
	var old_hud: bool = app.hidden_hud
	app.hidden_hud = true
	app.place_test(7, 6)
	for tilt in [true, false]:
		app.tilted = tilt
		app.refresh()
		check(app.court_view and not app.air.visible, "court only")
		var full := await view_pixels()
		press(KEY_F6)
		check(full == await view_pixels(), "F6 has no effect")
		press(KEY_F10)
		var base := await view_pixels()
		press(KEY_F6)
		check(base == await view_pixels(), "F6 has no effect without HDR")
		press(KEY_F10)
		var restored := await view_pixels()
		check(full == restored and full != base, "independent HDR toggle")
		if tilt:
			press(KEY_F12)
			check(not stage.dof and stage.finish.visible and stage.hdr, "HDR independent of focus")
			press(KEY_F12)
		press(KEY_F2)
		var raw := await view_pixels()
		press(KEY_F6)
		press(KEY_F10)
		var off := await view_pixels()
		check(raw == off, "F2 bypass")
		press(KEY_F10)
		press(KEY_F6)
		press(KEY_F2)
		var reset := await view_pixels()
		check(full == reset, "master toggle restores frame")
		print("PALACE no normals / F10 / F2 tilt=", tilt)
	app.tilted = true
	app.hidden_hud = old_hud


func run():
	for arg in OS.get_cmdline_user_args():
		if arg == "--shots":
			shots = true
		if arg.begins_with("--output="):
			output = arg.trim_prefix("--output=")
	if shots:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
	app = load("res://game/main.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	root.add_child(app)
	app.set_process(false)
	app.front.xuzhou()
	app.front.change(app.front.Mode.FIELD)
	app.front.field.encounters = false
	app.capture_time = 0.
	if shots:
		app.paper.dof = true
		await check_lighting()
	var halls := 0
	var curtains := 0
	for i in app.maps.size():
		if app.maps[i].bank != 3:
			continue
		app.tilted = true
		app.paper.reset_camera()
		app.open_map(i)
		if not app.paper.city.court:
			continue
		var x := floori(app.paper.city.center)
		if shots:
			await check_curtain(x)
			curtains += 1
		var npc = app.people.at_cell(Vector2(x + .5, 5.5) * 16.)
		if not npc:
			continue
		halls += 1
		if shots:
			app.place_test(x, 9)
			app.refresh()
			await snap("hall_" + app.maps[i].code)
		app.place_test(x, 10)
		for n in 4:
			app.route_step(Vector2.UP, app.maps[i].code)
			if n == 2 and npc.data.id == 0x117:
				app.refresh()
				await snap("stairs")
		layers(npc)
		if npc.data.id == 0x117:
			check_costume(npc)
			await snap("audience")
			npc.gait = 128
			layers(npc)
			await snap("stride")
			app.paper.distance = 7.
			layers(npc)
			await snap("zoom")
		layers(npc)
		if npc.data.id == 0x117:
			await snap("low")
		app.paper.move_camera(Vector2(.18, .08))
		layers(npc)
		if npc.data.id == 0x117:
			await snap("side")
		app.tilted = false
		app.manual_zoom = true
		app.zoom = 5.
		layers(npc)
		if npc.data.id == 0x117:
			await snap("flat")
		app.manual_zoom = false
	check(halls == 12, "occupied halls")
	if shots:
		check(curtains == 19, "curtain coverage")
		print("CURTAINS halls=", curtains)
		for who in ["华佗", "司马徽"]:
			var id: int = app.people.by_name[who]
			var row: Dictionary = app.people.cast[id]
			app.open_map(app.by_code[row.codes[0]], false, id)
			var npc = app.people.active[0]
			check(
				npc.id == id and npc.sheet.flat.get_image().get_data() == original(int(row.sheet)).get_data(),
				who + " original"
			)
	print("COURT occupied halls=", halls, " errors=", errors)
	app.queue_free()
	await process_frame
	await process_frame
	quit(1 if errors else 0)
