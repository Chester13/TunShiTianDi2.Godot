extends "res://tools/support/play_story.gd"
## 从大地图进关到人物开口。逐帧比较滚屏、夫人、卞喜和胡班，包含庙门换图。
const BASE := "res://build/fc2-run/jp/scenes/"
const OUT := "res://build/fc2-run/escorts/"
var observed := {}
var frames := 0


func screen(at: Vector2, face: Vector2) -> Array:
	var p := Vector2i(at - app.pos) + Vector2i(128, 107)
	return [p.x, p.y, dir(face)]


func shot(name: String):
	if not "--shots" in opts:
		return
	app.refresh()
	for i in 3:
		await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(OUT + name + ".png") == OK, "capture " + name)


func compare_row(row: Array, lead: bool, age: int):
	var note := "at " + str(age) + " frame " + str(row[0])
	check(app.maps[app.index].source == row[1], "map " + note)
	var guide = app.people.by_role(158 if lead else 270)
	var actor: Array = row[5]
	check(app.walk_count == 2 and f.s.order == [2, 250], "Guan Yu and Lady " + note)
	check(app.party_member_visible(1), "visible follower " + note)
	for i in 2:
		var party := screen(app.spots[i], app.facing[i])
		check(
			PackedInt32Array(party) == PackedInt32Array(row[3 + i]),
			"party " + str(i) + " " + note + " " + str(party) + " vs " + str(row[3 + i])
		)
	check((guide != null) == (actor[0] != 0), "present " + note)
	if guide:
		var actual := screen(guide.at, guide.face)
		var expected := actor.slice(3, 6)
		check(
			PackedInt32Array(actual) == PackedInt32Array(expected),
			"guide " + note + " " + str(actual) + " vs " + str(expected)
		)
		check(guide.sheet.plain == app.people.frame_set(int(guide.data.sheet)).plain, "CHR " + note)
	frames += 1


func escort(name: String):
	if stop:
		return
	var lead := name == "bian"
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BASE + name + "-outside.json"))
	check(ui.mode == ui.Mode.TALK and ui.pages[ui.page].begins_with("卞喜" if lead else "胡班"), "invitation")
	await shot(name + "-invitation")
	for i in 8:
		if ui.mode != ui.Mode.TALK:
			break
		key()
	if stop:
		return
	var first := int(doc.ticks[0][0])
	var last := int(doc.ticks[-1][0])
	var row := 0
	var distance := 0
	var shades := []
	var old_alpha := 0.
	for tick in range(first, last):
		if stop:
			return
		var age := tick - first
		if row < doc.ticks.size() and doc.ticks[row][0] == tick:
			compare_row(doc.ticks[row], lead, age)
			row += 1
			if row in [16, 80, 152, 241, 325, 458, 481, 508, 624, 685]:
				await shot(name + "-" + str(row))
		check(ui.mode == ui.Mode.APPROACH, "input locked " + str(age))
		var previous: Vector2 = app.pos
		var map: int = app.index
		ui.advance(TICK)
		var alpha: float = f.curtain.color.a if f.curtain.visible else 0.
		if not is_equal_approx(old_alpha, alpha):
			shades.append(age + 1 - 480)
		old_alpha = alpha
		if map == app.index and previous != app.pos:
			if distance >= doc.steps.size():
				check(false, "extra movement")
				return
			var step: Array = doc.steps[distance]
			check(
				(
					PackedInt32Array([dir(app.pos - previous), int(previous.distance_to(app.pos)), tick])
					== PackedInt32Array(step)
				),
				"scroll " + str(tick)
			)
			distance += 1
	if stop:
		return
	compare_row(doc.after, lead, last - first)
	check(row + 1 == doc.ticks.size() and distance == doc.steps.size(), "every frame")
	check(shades == (range(4, 20) + range(59, 75) if lead else []), "temple door tween " + str(shades))
	check(ui.mode == ui.Mode.TALK and not f.curtain.visible, "arrived")
	await shot(name + "-arrived")
	observed[name] = {elapsed = last - first, rows = row + 1, distance = distance, fade = shades}
	pages()


func run():
	launch()
	load_game(1)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	if not stop:
		f.records.folder = "user://escort_tests"
		baima()
		hu_hua()
		go(255, 103)
		fight(9)
		recover()
		go(257, 118)
		fight(10)
		recover()
		go(274, 123)
		await escort("bian")
	if not stop:
		select(1)
		fight(11)
		recover()
		go(7, 15)
		go(23, 29)
		go(279, 108)
		await escort("huban")
	if not stop:
		check_field()
		check(app.facing[0] == Vector2.UP, "Hu Ban turns alone")
		meet(6, 5)
		check(
			(
				not c.roster.carries(0x70)
				and f.s.flags.get("hu_letter_used", false)
				and c.step == c.Two.Step.XINGYANG
			),
			"letter accepted, inn available"
		)
	if not stop:
		FileAccess.open(OUT + "game.json", FileAccess.WRITE).store_string(JSON.stringify(observed))
	print("ESCORTS JAPAN ", checks, " checks, ", frames, " compared frames ", "FAIL" if stop else "PASS")
	quit(int(stop))
