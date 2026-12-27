extends SceneTree
## 核对行船正背侧、队首切换、第二艘追船和曹军。实际地图截图可加 --shots。
const Frames = preload("res://game/world/boat_frames.gd")
var errors := 0


func check(ok: bool, what: String):
	if ok:
		return
	errors += 1
	if errors < 10:
		printerr("FAIL ", what)


func _initialize():
	call_deferred("run")


func compare(raw: Array[Texture2D], row: int):
	var colors := {}
	var sail := raw[0].get_image().get_pixel(5, 3)
	for n in 6:
		var src := raw[n].get_image()
		var dst := Frames.painted(row, n)
		for y in 16:
			for x in 16:
				var a := src.get_pixel(x, y)
				var b := dst.get_pixel(x, y)
				var foam := y >= 9 and a == sail
				if foam:
					check(b.a8 in [64, 104, 184], "foam alpha %d/%d" % [row, n])
				else:
					check(a.a8 == b.a8, "ship alpha %d/%d" % [row, n])
				if a.a8 == 0:
					continue
				if y < 9 and a == sail:
					check(b.r8 == b.g8 and b.g8 == b.b8 and b.r8 >= 209, "white sail %d/%d" % [row, n])
					if row > 0 and row < 256:
						check(b == Frames.atlas.get_pixel(n * 16 + x, y), "captain changed sail")
				check(colors.get(b, a) == a, "ship index %d/%d" % [row, n])
				colors[b] = a
	check(colors.size() >= 40, "ship material colors %d" % row)


func run():
	var normal := Frames.load_frames(false)
	for id in 256:
		compare(normal, id)
	compare(Frames.load_frames(false, true), Frames.CAO)
	var app = load("res://game/maps.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	app.hidden_hud = true
	app.capture_time = 3.
	app.open_map(app.by_code["0C"])
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(Frames.atlas.get_region(Rect2i(0, Frames.ANCHORED * 16, 96, 16)).get_data())
	check(
		hash.finish().hex_encode() == "c4e5bc182141fb7ecc30f53cfa564c3d572af0b815a96697dc792f62b40642ca",
		"ship, foam and chain pixels"
	)
	for tile in app.fleet.SHIPS + app.fleet.CHAINS:
		var dst := Frames.painted(Frames.ANCHORED, (app.fleet.SHIPS + app.fleet.CHAINS).find(tile))
		var actual: Image = app.fleet.tile(tile).get_image()
		check(actual.get_data() == dst.get_data(), "fleet texture %02x" % tile)
		for y in 16:
			for x in 16:
				var alpha := actual.get_pixel(x, y).a8
				if tile in app.fleet.CHAINS or y < 9:
					check(alpha in [0, 255], "opaque ship and chain")
				else:
					check(alpha in [0, 64, 104, 184, 255], "original foam")
	var army = app.front.field.army
	var ferry = app.front.campaign.ferry
	var chase = app.front.campaign.chibi_fleet
	army.reset()
	app.refresh()
	var original: PackedByteArray = app.fleet.frames[0].get_image().get_data()
	var foil: PackedByteArray
	for id in [1, 2, 3]:
		army.state.order = [id, 1 if id != 1 else 2, 3 if id != 3 else 2]
		app.refresh()
		check(app.fleet.captain_id == id, "player ship captain")
		var first: PackedByteArray = app.fleet.frames[0].get_image().get_data()
		check((original == first) == (id == 1), "player hull changes")
		if id == 2:
			foil = first
			if "--shots" in OS.get_cmdline_user_args():
				for i in 4:
					await RenderingServer.frame_post_draw
				check(
					root.get_texture().get_image().save_png("res://build/palette_review/赤壁实机.png") == OK,
					"ship screenshot"
				)
		ferry.dock = app.pos
		ferry.display(app, false, false, Vector2.ZERO, 1.)
		check(ferry.frames[0].get_image().get_data() == first, "crossing identity")
		app.people.cue = "naval_escape"
		chase.display(app, false, Vector2.ZERO, 1.)
		check(chase.graphics[0][0].get_image().get_data() == first, "chase player")
		check(chase.boats[1].texture in chase.graphics[2], "chase ally")
		check(chase.boats[2].texture in chase.graphics[1], "chase enemy")
		app.people.cue = ""
		chase.hide()
		ferry.hide()
	army.state.order = [1, 2, 3]
	army.member(1).hp = 0
	app.refresh()
	check(app.fleet.frames[0].get_image().get_data() == foil, "first active crewman")
	check(app.fleet.escort_images.size() == app.fleet.wings.size(), "escort group")
	for escort in app.fleet.escort_images:
		check(escort.size() == 6, "all six escort poses retained")
	print("SHIP COLORS rows=257 poses=1542 captains=3 errors=", errors)
	quit(1 if errors else 0)
