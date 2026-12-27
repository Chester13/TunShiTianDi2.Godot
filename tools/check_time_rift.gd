extends "res://tools/story/check_chapter_audit.gd"
## 独立存档、实按对话与调查。章节全流程另用 check_chapter_{four,five,six} -- --rift。
const Rift = preload("res://game/story/time_rift.gd")


func guest():
	return app.people.by_role(Rift.LIN)


func checkpoint(slot := 1):
	check(f.records.write(slot), "write checkpoint")
	check(f.records.restore(slot), "read checkpoint")
	app.gate_delay = 0.


func check_letter():
	reset(Step.LETTER)
	place("1E", 8, 4)
	for n in 11:
		key()
		pages()
	check(not f.s.flags.has("zheng_visits") and not guest(), "no map, no counter")
	f.s.found["59,272"] = true
	key()
	key()
	pages()
	check(
		c.step == Step.FERRY and c.roster.carries(Chapter.LETTER) and not f.s.flags.has("zheng_visits"),
		"letter event is not a repeat"
	)
	for n in 9:
		key()
		check(
			ui.mode == ui.Mode.TALK and not guest() and f.s.flags.get("zheng_visits", 0) == n,
			"only completed talks count"
		)
		pages()
	check(f.s.flags.get("zheng_visits", 0) == 9 and not guest(), "ninth talk")
	checkpoint()
	key()
	pages()
	check(guest() != null and not f.s.flags.get("rift_letter", false), "tenth talk reveals guest only")
	if not guest():
		return
	var actor = guest()
	check(
		actor.home.distance_to(app.people.by_role(260).home) == 16. and app.people.active.size() == 2,
		"next to Zheng"
	)
	check(
		(
			actor.sheet.flat.get_image().get_data()
			== preload("res://assets/characters/walk/lin_ke_si.png").get_data()
		),
		"six unmodified frames"
	)
	check(
		(
			app.people.portrait(Rift.LIN).get_image().get_data()
			== preload("res://assets/characters/portraits/lin_ke_si.png").get_data()
		),
		"original portrait"
	)
	check(
		(
			actor.body.material.get_shader_parameter("actor_opacity") == Rift.ALPHA
			and is_equal_approx(actor.flat.self_modulate.a, Rift.ALPHA)
		),
		"two camera modes"
	)
	checkpoint(2)
	check(guest() != null, "guest survives reload")
	if not guest():
		return
	place("1E", int(guest().cell.x / 16), 4)
	app.tilted = true
	key()
	check(
		ui.mode == ui.Mode.TALK and ui.portrait.accessibility_name == "林克斯" and ui.words.text.contains("屏幕"),
		"fourth wall"
	)
	check(not ui.box.portrait.flip_h, "first remake portrait direction")
	await snap("lin")
	app.tilted = false
	await snap("lin_flat")
	app.tilted = true
	pages()
	check(
		(
			f.s.flags.get("rift_letter", false)
			and quantity(Chapter.LETTER) == 1
			and f.s.flags.zheng_visits == 10
		),
		"one letter plus privilege"
	)
	key()
	check(ui.words.text.contains("柴桑"), "return hint")
	pages()
	place("1E", 8, 4)
	key()
	pages()
	check(app.people.active.size() == 2 and f.s.flags.zheng_visits == 10, "no duplication")
	checkpoint(3)
	check(f.s.flags.get("rift_letter", false), "reward persists")
	check(
		f.records.restore(1) and not guest() and not f.s.flags.get("rift_letter", false), "slots independent"
	)
	check(f.records.restore(3), "return to unlocked slot")
	c.init_chapter_two()
	place("16", 7, 6)
	key()
	pages()
	check(
		not ui.busy() and c.roster.carries(Chapter.LETTER) and f.s.flags.get("rift_letter", false),
		"greeting keeps both letters"
	)
	checkpoint(3)
	key()
	pages()
	check(
		(
			f.current.get("id", "") == "confirm"
			and f.current.get("extra", {}).get("items", []) == [Chapter.LETTER]
		),
		"Yuan Shao reads original"
	)
	key()
	pages()
	check(
		(
			f.s.members.has("32")
			and not c.roster.carries(Chapter.LETTER)
			and f.s.flags.get("rift_letter", false)
		),
		"normal Yan Liang"
	)
	reset(Step.FERRY)
	place("1E", 9, 3, Vector2.LEFT)
	for n in 10:
		key()
		pages()
	check(
		guest() != null and guest().cell != app.pos and not f.s.flags.get("rift_letter", false),
		"side visit doesn't block leader, new game resets reward"
	)
	var tile: Vector2 = guest().cell
	place("1E", 9, 4)
	checkpoint()
	check(guest().cell == tile, "guest keeps side after save")


func recruit(id: int, screen := ""):
	var who: String = army.who(id)
	key()
	check(ui.mode == ui.Mode.TALK and not "".join(ui.pages).contains("颜良"), "bespoke letter " + who)
	if screen:
		if ui.pages.size() > 1:
			key()
		await snap(screen)
	pages()
	check(ui.mode == ui.Mode.COMMAND and f.current.get("id", "") == "confirm", "offer " + who)
	if ui.mode != ui.Mode.COMMAND:
		return
	if screen:
		await snap(screen + "_choice")
	key()
	pages()
	check(
		(
			Rift.recruited(f.s.flags, id)
			and f.s.members.has(str(id))
			and (f.s.order + f.s.reserve).count(id) == 1
		),
		"join once " + who
	)
	check(army.member(id).hp == army.maximum(id) and army.maximum(id) > 0, "real troops " + who)


func check_thrones():
	reset(Step.COMPLETE)
	for id in [2, 3, 8, 9, 11, 12, 238]:
		c.roster.join(id)
	c.init_chapter_four()
	c.set_stage(c.Four.Step.CHAIN)
	c.roster.arrange([2, 3, 8, 9, 11, 12, 238])
	check(f.s.order.size() == 7, "full expedition")
	place("3A", 7, 6)
	f.s.flags.chain_done = true
	f.s.flags.rift_letter = true
	key()
	pages()
	check(c.step == c.Four.Step.RED and not f.s.members.has("239"), "chain report before offers")
	f.s.flags.erase("rift_letter")
	check(not Rift.offer(c, 231), "ordinary save")
	f.s.flags.rift_letter = true
	place("3A", 6, 5, Vector2.RIGHT)
	check(not Rift.offer(c, 231), "wrong facing")
	place("3A", 7, 6)
	key()
	pages()
	key(KEY_X)
	pages()
	check(not f.s.members.has("239") and not Rift.recruited(f.s.flags, 239), "cancel, can retry")
	for id in Rift.CHAISANG:
		await recruit(id, "zhou" if id == 239 else "")
		check(not app.people.by_role(id) and id in f.s.reserve, "full party and remove hall resident")
		checkpoint()
		check(not app.people.by_role(id) and (f.s.order + f.s.reserve).count(id) == 1, "save / reload")
	check(not Rift.offer(c, 231), "three letters only")
	c.roster.deploy_wu()
	check(not Rift.offer(c, 231), "no offers during pursuit")
	check(f.s.order == c.roster.WU, "pursuit party")
	c.roster.recall_wu(false)
	check(Rift.CHAISANG.all(func(id): return id in f.s.reserve), "Chibi defeat preserves all three")
	c.init_chapter_five(true)
	c.set_stage(c.Five.Step.WULING)
	place("9E", 7, 6)
	check(not Rift.offer(c, 278), "before banquet")
	f.s.flags.done_48 = true
	f.s.flags.banquet_done = true
	f.s.flags.lv_rebel = true
	check(not Rift.offer(c, 278), "cannot recruit after revolt")
	f.s.flags.erase("lv_rebel")
	app.people.sync_story(app, c.code)
	await recruit(67, "lu")
	check(not app.people.by_role(278), "no second Lü Bu")
	f.s.flags.done_49 = true
	place("5B", 7, 6)
	for parent in ["41", "42", "43", "45"]:
		app.history = [[app.by_code[parent], Vector2(12.5, 9.5) * 16, Vector2.DOWN]]
		check(not c.investigate(), "shared hall " + parent)
	app.history = [[app.by_code["47"], Vector2(20.5, 9.5) * 16, Vector2.DOWN]]
	checkpoint()
	await recruit(55)
	check(not c.investigate(), "empty seat spent")
	c.set_stage(c.Five.Step.REBEL)
	check(
		army.give(army.bag(67), 0x64) and not army.bag(67).has([0x64, 1, false]),
		"letter bypasses Lü Bu's bag"
	)
	var lu_hp: int = army.member(67).hp
	c.roster.arrange([67, 2, 3, 8, 11, 12, 9])
	f.s.advisor = 67
	c.run([["flag", "lv_rebel"]])
	pages()
	check(
		(
			67 not in f.s.order
			and 67 in f.s.reserve
			and f.s.advisor != 67
			and army.Deployment.stationed(f.s, 67)
		),
		"rebel parked"
	)
	checkpoint()
	check(67 not in f.s.order and 67 in f.s.reserve, "no double after reload")
	f.s.flags.done_55 = true
	c.set_stage(c.Five.Step.ALLIANCE)
	check(not army.Deployment.stationed(f.s, 67), "available after rebellion")
	check(
		army.member(67).hp == lu_hp and c.roster.carries(0x64), "troops and token preserved through rebellion"
	)
	c.roster.remove_item(0x64)
	c.init_chapter_six()
	c.set_stage(c.Six.Step.LUOFENG)
	c.roster.join(15)
	check(army.Deployment.locked(f.s, 15), "original military adviser stays locked")
	check(c.roster.give(0x6f), "shared Shu map")
	c.roster.leave([15])
	f.s.flags.done_66 = true
	f.s.flags.done_67 = true
	place("93", 7, 6)
	check(not c.investigate(), "wait for relief")
	c.roster.fushui_relief()
	c.set_stage(c.Six.Step.YAN)
	var before_pang: Array = f.s.order.duplicate()
	await recruit(15, "pang")
	check(not army.Deployment.locked(f.s, 15), "returned Pang Tong may leave")
	check(
		before_pang.size() < 7 or (f.s.order == before_pang and 15 in f.s.reserve),
		"returned Pang Tong does not displace anyone"
	)
	checkpoint()
	check(not c.investigate(), "Pang Tong returns once")
	check(
		(
			f.s.key_items.count(0x6f) == 1
			and not army.bag(15).any(func(item): return item[0] == 0x6f)
			and not f.s.flags.left_gear.has("15")
		),
		"Pang Tong returns without duplicating map"
	)
	for id in [239, 236, 234, 67, 55, 15]:
		check((f.s.order + f.s.reserve).count(id) == 1, "final roster " + army.who(id))


# 从实际六人入队后的快照枚举柴桑招募 0～3 人及另三个名额的取舍。
# 刻意把彩蛋武将全部排在最前，再走存档恢复使用的整队规则。
func check_partial_parties():
	var all_guests: Array = Rift.CHAISANG + [67, 55, 15]
	var final_state: Dictionary = f.s
	var total := 0
	for count in 4:
		for mask in 8:
			army.state = final_state.duplicate(true)
			var invited: Array = Rift.CHAISANG.slice(0, count)
			for i in 3:
				if mask & (1 << i):
					invited.append(all_guests[3 + i])
			for id in all_guests:
				if id in invited:
					continue
				f.s.flags.erase("rift_join_%d" % id)
				f.s.members.erase(str(id))
				f.s.order.erase(id)
				f.s.reserve.erase(id)
			c.roster.arrange(invited + f.s.order)
			c.roster.restore_story()
			var front: Array = f.s.order
			var roster: Array = front + f.s.reserve
			check(
				front.size() <= 7 and [2, 3, 8].all(func(id): return id in front),
				"required officers " + str(invited)
			)
			check(
				all_guests.all(func(id): return roster.count(id) == int(id in invited)),
				"no duplicates " + str(invited)
			)
			check(f.records.valid(f.records.snapshot()), "loadable party " + str(invited))
			total += 1
	army.state = final_state
	print("RIFT party combinations ", total)


func run():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--dir="):
			output = "res://build/" + arg.trim_prefix("--dir=")
	if output:
		DirAccess.make_dir_recursive_absolute(output)
	AudioServer.set_bus_mute(0, true)
	app = load("res://game/main.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	root.add_child(app)
	app.set_process(false)
	ui = app.front
	f = ui.field
	c = ui.campaign
	army = f.army
	f.records.folder = "user://rift_" + str(OS.get_process_id())
	await check_letter()
	await check_thrones()
	if not failed:
		check_partial_parties()
	for i in range(1, 4):
		f.records.erase(i)
	print("TIME RIFT ", checks, " checks, ", failed, " failures")
	app.queue_free()
	await process_frame
	quit(int(failed > 0))
