extends "res://tools/story/check_story_party.gd"


## 用关平领队复现新野调兵重复，逐页、逐阵位核对博望坡。
func shot(label: String):
	if not "--shots" in OS.get_cmdline_user_args():
		return
	var folder := "res://build/bowang_view/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	app.refresh()
	f.queue_redraw()
	for i in 4:
		await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(folder + label + ".png") == OK, label)


func orders():
	c.new_game()
	setup_party(3, c.Three.Step.BOWANG, [2, 3, 7, 9, 11, 12, 8])
	f.s.flags.done_22 = true
	c.roster.arrange([9, 1, 2, 3, 7, 11, 12], false)
	f.update_walk()
	check(army.marching()[0] == 9, "fixture")
	c.run(c.Three.COUNCIL)
	check(
		f.s.order == [8, 11] and app.facing[0] == Vector2.DOWN and cell() == Vector2i(6, 6),
		"council before orders"
	)
	var seen := false
	for i in 100:
		if ui.mode == ui.Mode.APPROACH:
			for tick in 300:
				if ui.mode != ui.Mode.APPROACH:
					break
				ui.advance(1. / 60.)
		if ui.mode != ui.Mode.TALK:
			break
		if "张飞" in ui.pages[ui.page] and "遵命" in ui.pages[ui.page] and not seen:
			seen = true
			ui.advance(2.)
			await shot("orders")
			check(army.marching() == [8, 11], "Kongming leads")
			check(app.party_member_visible(0) and not app.party_member_visible(1), "stacked party")
			for id in [1, 3, 9]:
				var actor = app.people.by_role(id)
				check(actor != null and actor.at == actor.home, "remains " + str(id))
			var guan = app.people.by_role(2)
			check(
				not guan or (guan.at.y >= 240 and not guan.body.visible and not guan.flat.visible),
				"Guan Yu has left"
			)
		key(KEY_Z)
	check(seen and f.s.flags.sword_seal and not ui.busy(), "seal given once")
	check(f.s.order == [8, 11] and not app.people.by_role(3) and not app.people.by_role(9), "ambush party")


func fire(first: bool):
	var b = f.fight
	var stage = ui.battlefield
	f.fast = false
	# 日版第 23 组实测有两种开局。两名兵士先各读三次乱数，
	# 下次开局判定分别为 0 和 58，后者会先排入五个敌军行动。
	army.rng.seed = 15 if first else 86
	f.begin_combat(23)
	check(b.queue.size() == (5 if first else 0), "opening queue " + str(b.queue.size()))
	if first:
		for n in 5:
			check(
				f.play_action() and b.actor.get("side", -1) == 1 and b.fire_slot == 0,
				"opening enemy action " + str(n)
			)
		check(b.queue.is_empty() and not b.field_fire and b.live(0).size() == 2, "before the first wave")
	f.pages.clear()
	f.go("play", "", [], Callable())
	check(not b.field_fire and stage.kind == 2, "forest")
	var enemy: Array = b.sides[1]
	var preview: bool = "--preview" in OS.get_cmdline_user_args()
	if not preview:
		enemy[1].hp = 0
	for u in enemy:
		if not preview and u.hp:
			u.max_hp = 65535
			u.hp = 65535
	for round_index in 3:
		for u in enemy:
			if not u.hp:
				continue
			var before: int = u.hp
			check(
				f.play_action() and b.victim == u and b.changes.size() == 1 and u.hp < before,
				"one living slot " + str(u.slot)
			)
			check(
				b.cue == 0x30 and b.effect_id() == 2 and is_equal_approx(f.timer, 79. / 60.),
				"16-frame large fire"
			)
			check(b.field_fire == (round_index > 0), "background relative to first arrival")
			f.timer *= .54
			if round_index == 0 and u.slot == 0:
				await shot("first")
				if "--shots" in OS.get_cmdline_user_args():
					check(
						stage.fire.visible and not stage.burning.visible and stage.fire_phase < 0,
						"one fire in forest"
					)
					check(
						stage.fire.flames.filter(func(flame): return flame.visible).size() == 1, "one flame"
					)
		check(f.play_action() and b.story_page and b.actor.id == [2, 3, 9][round_index], "ambush dialogue")
		if round_index == 0:
			await shot("call")
			check(not b.field_fire, "Guan Yu speaks before fire strip")
		# 日版 #209 分两页，关平的后半句仍在应答中，不消耗新一轮行动。
		var code: String = b.Dialogue.round_keys(23, 1 + round_index * 2)[0]
		for page in range(1, b.Dialogue.pages[code].size()):
			check(
				b.step() and b.reinforcement_page and b.story_page and b.changes.is_empty(),
				"ambush continuation " + code
			)
			check(b.field_fire == (round_index > 0), "background during continuation " + code)
		check(not b.step() and b.field_fire, "burning after dialogue")
		if round_index == 0:
			f.battle_root()
			for phase in 3:
				f.clock += 16. / 60.
				await shot("burn" + str(phase))
				if "--shots" in OS.get_cmdline_user_args():
					check(
						stage.fire_phase == phase and stage.burning.visible and not stage.fire.visible,
						"phase " + str(phase)
					)
					check(
						(
							stage.burning.get_child_count() == stage.burning.fires.size()
							and stage.light.get_shader_parameter("bowang_fire")
						),
						"distant flames only"
					)
			if preview:
				return
			f.pages.clear()
			f.go("play", "", [], Callable())
	check(b.sides[0].map(func(u): return u.id) == [8, 11, 2, 3, 9], "ambush complete")
	for u in enemy:
		u.hp = 0
	enemy[0].hp = 1
	check(b.step() and b.ended == "win" and b.changes.size() == 1, "last target falls")


func branch(first: bool):
	app = load("res://game/main.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	root.add_child(app)
	app.set_process(false)
	app.front.field.records.folder = "user://qa_bowang"
	ui = app.front
	c = ui.campaign
	f = ui.field
	army = f.army
	f.fast_text = true
	f.encounters = false
	await orders()
	if not failures:
		await fire(first)
	app.queue_free()
	await process_frame


func run():
	AudioServer.set_bus_mute(0, true)
	var args := OS.get_cmdline_user_args()
	if "--enemy-first" in args:
		await branch(true)
	else:
		await branch(false)
		if not "--preview" in args and not "--shots" in args:
			await branch(true)
	print("BOWANG ", checks, " checks, ", failures, " failures")
	quit(int(failures > 0))
