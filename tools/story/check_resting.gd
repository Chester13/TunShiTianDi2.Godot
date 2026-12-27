extends "res://tools/story/check_story_cast.gd"


## 床上人物的图块、坐标、朝向和剧情换位。传 --shots 检查实际透视投影。
func shot(tag: String):
	app.refresh()
	if "--shots" not in OS.get_cmdline_user_args():
		return
	var path := "res://build/bed_frames/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path))
	for i in 4:
		await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(path + tag + ".png") == OK, tag)


func pixels():
	var matched := 0
	for row in app.people.cast:
		if not row.get("resting", false):
			continue
		var index: int = row.sheet
		var sheet = app.people.bed_frame(index, int(row.dir) == 3, true)
		var flat: Image = sheet.flat.get_image()
		var frame: Image = sheet.outlined.get_image()
		var exact := true
		for y in 16:
			for x in 16:
				var source: Color = app.people.atlas.get_pixel(
					y, 16 * index + (x if int(row.dir) == 3 else 15 - x)
				)
				if (
					source != flat.get_pixel(x, y)
					or (source.a > 0. and source != frame.get_pixel(x + 1, y + 1))
				):
					exact = false
		var exposed: Image = sheet.covered.flat.get_image()
		for y in 16:
			for x in 16:
				var under: bool = (x if int(row.dir) == 3 else 15 - x) >= 11 and y >= 2
				if exposed.get_pixel(x, y) != (Color.TRANSPARENT if under else flat.get_pixel(x, y)):
					exact = false
		check(exact, "recolored frame and visible pixels " + row.name)
		matched += 1
	check(matched == 6, "all resting rows")


func bedside(code: String, role: int, at: Vector2i, label: String):
	app.open_map(app.by_code[code])
	if label == "night":
		app.people.cue = "night"
		app.people.sync_story(app, code)
	var a = app.people.by_role(role)
	check(a != null, "spawn " + label)
	if not a:
		return
	check(a.resting and Vector2i(a.cell / 16) == at, "original position " + label)
	app.place_test(at.x, at.y + 1)
	var directions := 0
	for d: Vector2 in app.people.DIRS:
		var cell: Vector2 = a.cell - d * 16
		if not app.valid(cell) or app.people.occupied(cell):
			continue
		app.pos = cell
		app.form_up(d)
		check(app.people.begin(app) == a.id, "look " + label)
		app.people.advance(app, .06, true)
		app.people.finish()
		check(a.face == Vector2.DOWN and not a.gait, "static during dialogue")
		directions += 1
	check(directions > 0, "accessible " + label)
	app.pos = a.cell + Vector2(16, 16)
	app.form_up(Vector2.LEFT)
	await shot(label)
	check(a.body.hframes == 1 and a.flat.hframes == 1, "single frame " + label)
	check(app.paper.city.bed_tiles.has(at), "mattress " + label)
	if app.paper.visible:
		var mid: Vector2 = app.paper.city.bed_tiles[at].position + app.people.BED_CENTER / 16.
		var surface: Vector2 = app.paper.project(
			mid, -app.paper.city.bed_height(mid) * app.paper.stair_lift()
		)
		var size: float = app.paper.ratio(mid)
		check(a.body.scale.is_equal_approx(Vector2.ONE * size / 16.), "square pixels " + label)
		check(absf(a.body.position.y - surface.y) < .01, "bed height " + label)
		check(
			a.shadow.texture == a.sheet.covered.plain and a.shadow.visible == app.paper.depth_effects,
			"contact shadow " + label
		)
		check(a.body.visible and a.body.frame == 0, "render " + label)
		check(
			a.body.texture in [a.sheet.covered.outlined, a.sheet.covered.plain],
			"covered body and shadow " + label
		)
		var beds := 0
		for item in app.paper.all_items:
			if item.kind == "bed" and item.sprites[0].material.get_shader_parameter("tucked"):
				beds += 1
		check(beds == 1, "only occupied bed " + label)
	app.tilted = false
	await shot(label + "_flat")
	check(
		(
			a.flat.visible
			and a.flat.texture == (a.sheet.covered.outlined if app.paper.outlined else a.sheet.covered.plain)
		),
		"flat blanket " + label
	)
	app.tilted = true
	app.refresh()


func run():
	AudioServer.set_bus_mute(0, true)
	app = load("res://game/main.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	root.add_child(app)
	app.set_process(false)
	ui = app.front
	ui.field.records.folder = "user://qa_resting"
	c = ui.campaign
	f = ui.field
	army = f.army
	f.encounters = false
	c.new_game()
	ui.change(ui.Mode.FIELD)
	pixels()
	stage(3, c.Three.Step.RAID, {"xinye_given": true})
	room("21")
	var standing = app.people.by_role(266)
	check(
		not standing.resting and standing.bed_costume and not standing.sheet.has("covered"),
		"healthy Liu Biao"
	)
	check(app.people.bed_roles[45] == app.people.bed_roles[297], "Liu Qi alias")
	check(app.people.bed_roles[283] == app.people.bed_roles[325], "Jiang mother alias")
	stage(4, c.Four.Step.DEATH, {"liu_qi_summon": true})
	await bedside("21", 266, Vector2i(10, 4), "liu_biao")
	stage(4, c.Four.Step.YIELD, {"death_done": true})
	await bedside("50", 297, Vector2i(10, 4), "liu_qi")
	stage(3, c.Three.Step.VISIT, {"kongming_back": true})
	await bedside("S45-6", 8, Vector2i(3, 4), "kongming")
	f.s.flags.kongming_awake = true
	app.people.sync_story(app, c.code)
	check(not app.people.by_role(8).resting and app.people.by_role(8).body.hframes == 6, "awake")
	var awake = app.people.by_role(8)
	for side in [Vector2.RIGHT, Vector2.DOWN, Vector2.UP]:
		app.pos = awake.cell + side * 16
		app.form_up(-side)
		var drawn: Vector2 = app.people.display_point(app, awake)
		check(
			drawn != app.pos and not app.paper.city.bed_tiles.has(Vector2i(drawn / 16)), "standing beside bed"
		)
		check(app.people.look(app, app.pos, -side) == awake, "unchanged interaction")
		if side == Vector2.RIGHT:
			await shot("awake_right")
	await shot("awake")
	check(not awake.sheet.has("covered") and awake.body.hframes == 6, "awake uncropped")
	for item in app.paper.all_items:
		if item.kind == "bed":
			check(not item.sprites[0].material.get_shader_parameter("tucked"), "bed reset")
	stage(3, c.Three.Step.SIMA2)
	await bedside("33", 268, Vector2i(3, 6), "night")
	stage(6, c.Six.Step.BEIFA)
	await bedside("R47-18", 325, Vector2i(2, 3), "mother")
	print("RESTING ", checks, " checks, ", failures, " failures")
	app.queue_free()
	await process_frame
	quit(int(failures > 0))
