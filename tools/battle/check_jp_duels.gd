extends "res://tools/check_chapter_two.gd"
## 日版 $AC8C 古城、$A34E 孟津、$A386 周仓。首访与重访、回合事件与提前歼敌分开测。
const DIR := "res://build/fc2-run/duels/"
const FC := "res://build/fc2-run/jp/duels/"
var shots := "--shots" in OS.get_cmdline_user_args()
var history := []


func photo(label: String):
	if not shots:
		return
	f.queue_redraw()
	for i in 3:
		await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(DIR + label + ".png") == OK, "screenshot " + label)


func start_at(step: int):
	army.reset(true)
	f.s.level = 85
	f.s.chapter = 2
	f.s.flags.chapter_two = step
	f.s.flags.chapter_two_view = "guan"
	f.s.flags.guan_room_started = true
	f.s.flags.mengjin_crossed = true
	c.roster.join(2)
	c.roster.leave([1])
	c.roster.join(Two.LADY)
	army.member(2).hp = army.maximum(2)
	army.rng.seed = 9107
	f.update_walk()
	ui.change(ui.Mode.FIELD)


func check_gate(repeated: bool):
	var tag := "gucheng2" if repeated else "gucheng"
	var original: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FC + tag + ".json"))
	var xp := [f.s.xp, f.s.gold, army.member(2).hp]
	var actors := []
	var stage = ui.battlefield
	walk(Vector2i.UP)
	check(ui.mode == ui.Mode.ENCOUNTER and ui.wipe.group == 16 and not f.combat, "$F7DE first")
	if failures:
		return
	for tick in range(1, 136):
		ui.advance(1. / 60.)
		check(not f.combat and not ui.field.visible, "no orders " + str(tick))
		check(ui.wipe.visible == (tick < 66), "transition " + str(tick))
		check(ui.black.visible == (tick >= 66 and tick < 110), "blackout " + str(tick))
		check(stage.visible == (tick >= 110) and app.visible == (tick < 110), "city transition " + str(tick))
		check(ui.box.visible == (tick == 135), "dialogue onset " + str(tick))
		if tick == 110:
			check(
				(
					stage.NAMES[stage.kind] == "City"
					and stage.light.get_shader_parameter("panorama") == stage.BACKGROUNDS[stage.CITY]
				),
				"live city panorama"
			)
			check(f.curtain.visible and f.curtain.color.a == 1., "switch under black")
		if tick == 121:
			check(f.curtain.visible and is_equal_approx(f.curtain.color.a, .5), "city half revealed")
		if tick == 132:
			check(not f.curtain.visible, "city fully revealed before dialogue")
			await photo(tag + "-city")
	check(ui.mode == ui.Mode.TALK and ui.pages.size() == original.pages.size(), "same number of prompts")
	if failures:
		return
	var rect: Rect2 = ui.box.text_rect()
	for index in ui.pages.size():
		check(ui.page == index and ui.mode == ui.Mode.TALK, "still talking")
		var face: Dictionary = ui.gate_dialogue[ui.page].actor
		if actors.is_empty() or actors.back()[0] != face.id:
			actors.append([face.id, face.side])
		check(
			not f.combat and stage.visible and stage.kind == stage.CITY and not ui.black.visible,
			"city behind dialogue"
		)
		check(
			(
				not stage.units.any(func(u): return u.visible)
				and not stage.contacts.any(func(s): return s.visible)
			),
			"empty city"
		)
		check(
			(
				not stage.deck.visible
				and not stage.fire.visible
				and not stage.tactics.visible
				and not stage.burning.visible
			),
			"no previous effects"
		)
		check(ui.box.text_rect() == rect and ui.words.get_line_count() <= 3, "fixed dimensions")
		check(
			ui.portrait.visible and ui.portrait.accessibility_name == army.who(face.id),
			"officer " + army.who(face.id)
		)
		check(
			ui.portrait.flip_h == (face.id == 2) and (ui.portrait.position.x < 0) == (face.id == 2),
			"portrait direction"
		)
		check(not app.people.by_role(248) or repeated, "Cai Yang appears after first talk")
		var name := tag + "-" + str(index + 1)
		history.append([name, ui.pages[index], face])
		await photo(name)
		key(KEY_X)
		check(
			ui.mode == ui.Mode.TALK and ui.page == index and stage.visible, "B keeps gate page " + str(index)
		)
		key(KEY_Z)
	check(
		actors == original.faces.map(func(row): return [int(row[1]), int(row[2])]),
		"same role changes as JP " + str(actors)
	)
	check(
		ui.mode == ui.Mode.FIELD and not ui.black.visible and not stage.visible and app.visible, "back to map"
	)
	check(
		app.people.by_role(248) != null and c.code == "00" and cell() == Vector2i(353, 36),
		"Cai Yang at the gate"
	)
	check(f.s.flags.get("done_16", false) and not f.s.flags.get("done_17", false), "pursuit only")
	check(xp == [f.s.xp, f.s.gold, army.member(2).hp], "no hit or winnings")
	await photo(tag + "-return")


func test_round(group: int, early: bool, yes_now := false):
	start_at(Step.BANDITS if group == 15 else Step.FERRY)
	if group == 15:
		f.s.flags.done_14 = true
	warp("00", 296, 49)
	var before := [f.s.xp, f.s.gold]
	ui.encounter(group)
	ui.advance(66. / 60.)
	var captured := []
	var opening := []
	var turn := 0
	var asked := false
	for n in 360:
		if not f.combat:
			break
		var b = f.fight
		match f.current.id:
			"siege":
				ui.advance(.5)
			"battle_text":
				var event: String = f.current.extra.event
				if event == "opening":
					opening.append(b.message)
				else:
					var tag := str(group) + "-" + event + "-" + str(captured.size() + 1)
					captured.append([event, b.actor.get("id", 0)])
					history.append([tag, b.message, captured.back()])
					if not early and (group == 14 or yes_now):
						await photo(tag)
				key(KEY_Z)
			"confirm":
				check(group == 15 and not early and not asked, "unique Zhou prompt")
				asked = true
				if yes_now:
					await photo("15-offer")
				if yes_now:
					key(KEY_Z)
				else:
					key(KEY_X)
			"battle":
				if early:
					for u in b.sides[1]:
						u.hp = 1
					# 同一回合只剩一名敌将，检查确实从通常胜利路径离开。
					for i in range(1, b.sides[1].size()):
						b.sides[1][i].hp = 0
					f.current.pos = 1
					key(KEY_Z)
				else:
					turn += 1
					f.combat_command(6)
			"action":
				f.current.pos = 4
				key(KEY_Z)
			"result":
				check(early and b.ended == "win", "early victory")
				key(KEY_Z)
			"play":
				if b.story_page:
					key(KEY_Z)
				f.advance(3.)
			_:
				check(false, "unexpected command " + f.current.id)
				return
	check(not f.combat and ui.mode == ui.Mode.FIELD, "complete without menu")
	check(f.s.flags.get("done_%d" % group, false), "completed " + str(group))
	check(opening.size() == (2 if group == 15 else 3), "opening pages")
	if early:
		check(
			captured.is_empty() and not asked and f.fight.ended == "win",
			"no late scene after early win " + str(captured)
		)
		if group == 15:
			check(c.step == Step.BANDITS and not f.s.members.has("12"), "can recruit in camp after early win")
			walk(Vector2i.UP)
			check(c.code == "06" and app.people.by_role(12) != null, "living in camp")
			visit(22, 24)
			yes()
			check(f.s.members.has("12") and c.step == Step.GUCHENG, "recruited in camp")
		return
	check(before == [f.s.xp, f.s.gold] and turn == 2, "no reward at two-round interruption " + str(turn))
	if group == 14:
		check(
			captured.map(func(r): return r[1]) == [0, 0, 0, 136, 0, 171, 171, 136, 2, 2, 2],
			"messengers and Mengjin release"
		)
		check(c.step == Step.BANDITS and f.fight.ended == "passage", "Xiahou Dun releases party")
	else:
		check(asked and captured.size() == 8 and captured.back()[0] == "zhou", "recruitment window")
		check(f.s.members.has("12") == yes_now, "accept or cancel")
		check(c.step == (Step.GUCHENG if yes_now else Step.BANDITS), "surrender outcome")


func run():
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	app = load("res://game/main.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	root.add_child(app)
	app.front.field.records.folder = "user://qa_jp_duels"
	app.set_process(false)
	app.set_process_input(false)
	ui = app.front
	c = ui.campaign
	f = ui.field
	army = f.army
	f.fast_text = true
	f.encounters = false
	f.xp_mult = 8
	f.gold_mult = 1
	ui.xuzhou()
	await process_frame
	start_at(Step.GUCHENG)
	f.s.flags.done_14 = true
	f.s.flags.done_15 = true
	c.roster.join(12)
	f.update_walk()
	warp("00", 353, 36)
	await check_gate(false)
	if not failures:
		await check_gate(true)
	if not failures:
		await test_round(14, false)
	if not failures:
		await test_round(14, true)
	if not failures:
		await test_round(15, false, true)
	if not failures:
		await test_round(15, false, false)
	if not failures:
		await test_round(15, true)
	var log_file := FileAccess.open(DIR + "game.json", FileAccess.WRITE)
	log_file.store_string(JSON.stringify({"pages": history, "checks": checks, "failures": failures}))
	print("JP DUELS ", checks, " checks ", history.size(), " pages ", failures, " failures")
	app.queue_free()
	await process_frame
	await process_frame
	quit(int(failures > 0))
