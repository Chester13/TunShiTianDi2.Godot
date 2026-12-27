extends SceneTree
## 俯视和低透视共用 16 像素人物、帧外 1 像素边线与未经法线调制的原图颜色。
var app
var errors := 0
var checks := 0


func _initialize():
	call_deferred("run")


func check(ok: bool, msg: String):
	checks += 1
	if not ok:
		printerr("FAIL ", msg)
		errors += 1


func run():
	AudioServer.set_bus_mute(0, true)
	app = load("res://game/main.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	root.add_child(app)
	app.set_process(false)
	app.front.xuzhou()
	app.front.change(app.front.Mode.FIELD)
	var army = app.front.field.army
	army.state.order = [1, 2, 3]
	for id in army.state.order:
		army.state.members[str(id)] = {"hp": army.maximum(id), "bag": []}
	app.front.field.update_walk()
	app.fly = false
	app.hidden_hud = true
	app.open_map(app.by_code["0D"])
	app.place_test(7, 6)
	app.form_up(Vector2.DOWN)
	app.spots[1] = app.pos + Vector2.DOWN * 16
	app.spots[2] = app.pos + Vector2.DOWN * 32
	app.tilted = false
	app.capture_time = 1.6
	var positions := []
	for mode in [true, false, true]:
		app.paper.set_outline(mode)
		app.refresh()
		for i in 3:
			var actor = app.party[i]
			var sheet = app.paper.frames[i]
			check(actor.visible and actor.texture == (sheet.outlined if mode else sheet.plain), "party")
			check(not sheet.has("normal") and not sheet.has("relief"), "no party normals")
			check(actor.get_rect().size == Vector2(18, 18), "frame extent")
			if positions.size() <= i:
				positions.append(actor.position)
			check(actor.position == positions[i], "stable feet")
			var source = sheet.flat.get_image()
			var img = actor.texture.get_image()
			for k in 6:
				var opaque := 0
				for y in 18:
					for x in 18:
						var pixel = img.get_pixel(k * 18 + x, y)
						var ink = (
							x == 0
							or y == 0
							or x == 17
							or y == 17
							or source.get_pixel(16 * k + x - 1, y - 1).a == 0
						)
						if ink and pixel.a > 0:
							opaque += 1
						if not ink and pixel != source.get_pixel(16 * k + x - 1, y - 1):
							check(false, "original pixels")
				check((opaque > 0) == mode, "outline outside source")
		var count := 0
		for npc in app.people.active:
			if not npc.flat.visible:
				continue
			count += 1
			check(npc.flat.texture == (npc.sheet.outlined if mode else npc.sheet.plain), "NPC sheet")
			check(not npc.sheet.has("normal") and not npc.sheet.has("relief"), "no NPC normals")
		check(count > 0, "palace NPC")
		if "--shots" in OS.get_cmdline_user_args():
			await RenderingServer.frame_post_draw
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/flat_outline"))
			root.get_texture().get_image().save_png(
				"res://build/flat_outline/" + ("on" if mode else "off") + ".png"
			)
	app.tilted = true
	app.refresh()
	check(app.paper.actors[0].texture == app.paper.frames[0].outlined, "return to perspective")
	app.tilted = false
	army.state.order = [3, 2, 1]
	app.front.field.update_walk()
	app.refresh()
	check(app.party[0].texture == app.front.field.army.sheet(3).outlined, "leader change")
	print("FLAT OUTLINE ", checks, " checks, ", errors, " failures")
	app.queue_free()
	await process_frame
	quit(1 if errors else 0)
