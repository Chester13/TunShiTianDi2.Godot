extends "res://tools/support/play_story.gd"
## 提前来访的阻挡格和对白。起步存档取自主线，不修改剧情、队列、物品或战果。
const ACCESS := "res://build/fc2-run/access/"
var result := {"guards": [], "trips": {}}


func snap(label: String):
	if stop or "--shots" not in opts:
		return
	app.refresh()
	for i in 3:
		await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(ACCESS + label + ".png") == OK, "capture " + label)


func actual() -> Array:
	var p: Vector2i = cell() + Vector2i(app.people.origin)
	return [p.x, p.y]


func start(slot: int):
	load_game(slot)
	f.records.folder = "user://early_visits"
	f.encounters = false


func jiangxia():
	start(2)
	go(23, 30)
	leave_jing()
	go(247, 202)
	city("38")
	check(cell() == Vector2i(15, 28), "Jiangxia south entrance")
	var row := {"first": actual()}
	await snap("jiangxia")
	walk(U)
	row.north = actual()
	walk(L)
	walk(U)
	row.west = actual()
	check(
		cell() == Vector2i(14, 28) and route(Vector2i(14, 14), false).is_empty(), "guards at both entrances"
	)
	result.guards.append(row)


func changsha_gate():
	start(7)
	cave()
	go(217, 289)
	check(cell() == Vector2i(217, 289), "approach Changsha")
	walk(U)
	check(cell() == Vector2i(217, 289) and c.code in ["00", "01"], "Huang Zhong guards city")
	result.guards.append({"first": actual()})
	await snap("changsha")


func passage(source: String, path: Array):
	if source == "jiangxia":
		start(6)
		exit_jiangxia()
	else:
		start(9)
		go(7, 30)
		go(24, 44)
	var places := directions(path)
	if stop:
		return
	var actor = app.people.by_role(75)
	check(
		actor != null and actor.id == 372 and actor.face == Vector2.DOWN, "guard and direction before talking"
	)
	if stop:
		return
	var coord := Vector2i(actor.cell / 16) + Vector2i(app.people.origin)
	var spot := {
		"steps": path.size(),
		"places": places,
		"guard": [coord.x, coord.y],
		"dialogs": [int(actor.data.lines[0])]
	}
	walk(U)
	spot.position = actual()
	check(cell() == Vector2i(23, 8), "stopped outside chamber")
	await snap(source + "-gate")
	key()
	check(
		ui.mode == ui.Mode.TALK and ui.pages.size() == 2 and "\f".join(ui.pages) == c.text_for("5e7"),
		"both pages of #5E7"
	)
	if stop:
		return
	for j in 2:
		check(ui.page == j, "page index " + str(j))
		ui.advance(240 * TICK)
		await snap(source + ("-reply" if j else "-talk"))
		key()
		if ui.mode == ui.Mode.TALK and ui.page == j:
			key()
	check_field()
	result.trips[source] = spot


func directions(path: Array) -> Array:
	var places := []
	for n in path.size():
		if stop:
			return []
		var r: Array = path[n]
		var old: String = c.code
		var at: Array = r[2]
		walk({"U": U, "D": D, "L": L, "R": R}[r[1]])
		check(c.code == at[0] and cell() == Vector2i(at[1], at[2]), "direction " + str(n + 1))
		if old != c.code:
			places.append([n + 1, [c.code, cell().x, cell().y]])
	return places


func luo_guards() -> Array:
	var actors := []
	for a in app.people.active:
		if a.data.id != 252:
			continue
		var tile := Vector2i(a.at / 16) + Vector2i(app.people.origin)
		actors.append([tile.x, tile.y])
	return actors


func luo(path: Array):
	start(13)
	to_firepot()
	check(
		c.code == "00" and cell() == Vector2i(80, 144) and c.roster.carries(0x7d),
		"west exit before burning Mianzhu"
	)
	var places := directions(path)
	if stop:
		return
	var before := {"steps": path.size(), "places": places, "guards": luo_guards(), "stops": [], "dialogs": []}
	check(c.code == "4A" and before.guards == [[478, 177], [479, 177]], "two guards at Luo")
	await snap("luo-entry")
	for side in 2:
		if side:
			walk(L)
		walk(U)
		before.stops.append(actual())
		check(cell() == Vector2i(15 - side, 28), "guard stops the party")
		key()
		check(
			ui.mode == ui.Mode.TALK and ui.talking == 326 - side and "\f".join(ui.pages) == c.text_for("4cb"),
			"Luo refusal #4CB"
		)
		if stop:
			return
		var actor = app.people.look(app, app.pos, app.facing[0])
		check(
			actor != null and actor.id == ui.talking and actor.face == Vector2.DOWN, "guard faces the speaker"
		)
		if stop:
			return
		before.dialogs.append(int(actor.data.lines[0]))
		ui.advance(240 * TICK)
		await snap("luo-left" if side else "luo-right")
		pages()
		check_field()
	walk(D)
	check(
		c.code == "00" and cell() == Vector2i(71, 124) and app.facing[0] == Vector2.DOWN,
		"retreat to the tile south of Luo"
	)
	before.exit = actual()
	await snap("luo-return")
	# 第 14 段结束时成都已克，从成都正常返回雒城。
	start(14)
	go(7, 30)
	go(16, 44)
	go(71, 123)
	var after := {"guards": luo_guards()}
	check(
		c.code == "4A" and after.guards.is_empty() and f.s.flags.get("done_81", false),
		"unguarded Luo after battle"
	)
	walk(D)
	check(
		c.code == "00" and cell() == Vector2i(71, 123) and app.facing[0] == Vector2.DOWN,
		"return to the gate after victory"
	)
	after.exit = actual()
	await snap("luo-free")
	result.luo = {"before": before, "after": after}


func run():
	launch()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ACCESS))
	var data: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://build/fc2-run/source/access-tests.json")
	)
	await jiangxia()
	if not stop:
		await changsha_gate()
	if not stop:
		await passage("jiangxia", data.jiangxia)
	if not stop:
		await passage("xinye", data.xinye)
	if not stop:
		await luo(data.luo)
	if not stop:
		FileAccess.open(ACCESS + "game.json", FileAccess.WRITE).store_string(JSON.stringify(result))
	print("ACCESS checks=", checks, " steps=", steps, " status=", "FAIL" if stop else "PASS")
	quit(int(stop))
