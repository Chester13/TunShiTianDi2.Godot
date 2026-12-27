extends "res://tools/support/play_story.gd"
## 功能测试从两侧的野外入口起步。导出的方向序列可在原版逐格重放。
const OUT := "res://build/fc2-run/canal/"
var shots := false
var voyages := []
var route_taken := []
var canal


func snap(name: String):
	if not shots:
		return
	app.refresh()
	for i in 3:
		await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(OUT + name + ".png") == OK, "capture " + name)


func reload_boat():
	if stop:
		return
	var old: Vector2 = app.pos
	var ship: Vector2 = canal.moored
	var riding: bool = canal.riding
	var dir_old: Vector2 = canal.orientation
	check(f.records.write(1), "save " + f.records.save_error)
	app.open_map(app.by_code["00"])
	check(not canal.active and not c.ferry.aboard(), "clear after exit")
	check(f.records.restore(1), "load")
	check(
		(
			canal.active
			and c.ferry.visible
			and app.pos == old
			and riding == canal.riding
			and ship == canal.moored
			and dir_old == canal.orientation
		),
		"resumed position"
	)
	check(app.party_member_visible(0) != riding, "visible leader")
	check(app.bgm.current_track == 17, "waterway music after load")


func leg(directions: Array):
	if stop:
		return
	var actions := ""
	for d in directions:
		var pos := cell()
		actions += "UDLR"[dir(Vector2(d))]
		walk(d)
		if c.code == "27":
			check(cell() == pos + d, "ship moved")
			check((app.grid.get_pixelv(cell()).g8 == 10) == canal.riding, "terrain")
			check(app.bgm.current_track == 17, "uninterrupted track")
		if stop:
			return
	route_taken.append(actions)
	app.refresh()


func run():
	shots = "--shots" in opts
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	app = load("res://game/main.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	root.add_child(app)
	app.set_process(false)
	app.set_process_input(false)
	ui = app.front
	f = ui.field
	c = ui.campaign
	army = f.army
	c.new_game()
	canal = c.ferry.canal
	f.fast_text = true
	f.records.folder = "user://canal_test"
	f.encounters = false
	c.roster.join(2)
	c.roster.join(3)
	f.s.chapter = 4
	f.s.flags.chapter_four = c.Four.Step.CHAIN
	f.update_walk()
	for south in [false, true]:
		if stop:
			break
		var d := U if south else D
		app.open_map(app.by_code["00"])
		app.pos = (Vector2(345, 271) if south else Vector2(343, 267)) * 16 + Vector2(8, 8)
		app.form_up(Vector2(d), true)
		walk(d)
		city("27")
		check(canal.active and not canal.riding, "on foot")
		check(Vector2i(canal.moored / 16) == (canal.SOUTH if south else canal.NORTH), "moored")
		route_taken = []
		await snap("game-" + str(int(south)) + "-in")
		if not south:
			go(9, 3)
			walk(D)
			check(cell() == Vector2i(9, 3) and not canal.riding, "water blocked")
			go(10, 0)
		leg([U] if south else [D, D, D, D])
		check(canal.riding and not c.ferry.sailing and not ui.busy(), "manual boat")
		reload_boat()
		await snap("game-" + str(int(south)) + "-0")
		if not south:
			leg(route(Vector2i(42, 46), false))
			leg([D, D])
			check(not c.ferry.aboard() and cell() == Vector2i(42, 48), "island")
			check(canal.moored == Vector2(42.5, 46.5) * 16, "island mooring")
			action()
			check(f.s.found.has("186,423") and c.roster.carries(52), "island chest")
			reload_boat()
			check(f.s.found.has("186,423") and c.roster.carries(52), "island chest persists")
			await snap("game-0-2")
			leg([U, U])
		leg(route(canal.NORTH if south else canal.SOUTH, false))
		check(canal.riding, "opposite port")
		leg([U, U, U, U, U] if south else [D, D])
		city("00")
		check(not canal.active and not c.ferry.aboard(), "cleared")
		check(cell() == (Vector2i(343, 268) if south else Vector2i(345, 270)), "opposite mouth")
		voyages.append(route_taken)
	if not stop:
		var log_file := FileAccess.open(OUT + "game.json", FileAccess.WRITE)
		log_file.store_string(JSON.stringify(voyages))
		log_file.close()
	f.records.erase(1)
	print("CANAL ", checks, " checks ", int(stop), " failures")
	quit(int(stop))
