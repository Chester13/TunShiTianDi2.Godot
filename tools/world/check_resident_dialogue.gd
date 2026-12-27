extends SceneTree
## 从原卡回调得到的输入/输出向量与实际主场景互动分开核对。
const SOURCE := "res://build/fc2-run/source/"
var app
var ui
var debates := 0
var c
var f
var script_rules
var failures := 0
var checks := 0


func _initialize():
	call_deferred("run")


func check(ok: bool, msg: String):
	checks += 1
	if ok:
		return
	failures += 1
	if failures <= 16:
		printerr("FAIL ", msg)


func cpu_vectors(direct := false):
	var path := SOURCE + ("talk-path-tests.json" if direct else "dialogue-tests.json")
	if not FileAccess.file_exists(path):
		check(false, "缺少居民对话样本 " + path)
		return
	var vectors: Array = JSON.parse_string(FileAccess.get_file_as_string(path))
	check(vectors.size() == 605 if direct else not vectors.is_empty(), "empty or incomplete callback vectors")
	for v in vectors:
		var lines: Array = v[2].map(func(i): return int(i))
		script_rules.apply_rule(
			v[0],
			int(v[1]),
			lines,
			{
				"ram": v[3],
				"events": v[4].map(func(i): return int(i)),
				"items": v[5].map(func(i): return int(i))
			}
		)
		var expected: Array = v[6].map(func(i): return int(i))
		check(lines == expected, "%s x=%d expected=%s got=%s" % [v[0], v[1], expected, lines])
	print("ROM callback vectors=", vectors.size(), " errors=", failures)


func key(k: Key):
	var event := InputEventKey.new()
	event.pressed = true
	event.keycode = k
	app._input(event)


func stage(ch: int, step: int, flags: String, party: Array):
	f.army.reset(true)
	f.s.chapter = ch
	f.s.flags = {}
	for flag in flags.split(" ", false):
		f.s.flags[flag] = true
	f.s.flags[["", "chapter_one", "chapter_two", "chapter_three", "chapter_four", "chapter_five", "chapter_six"][ch]] = step
	for id in party:
		c.roster.join(id)
	c.roster.arrange(party, false)
	f.update_walk()


func open(code: String):
	app.history.clear()
	app.open_map(app.by_code[code])
	app.form_up(Vector2.UP)
	ui.change(ui.Mode.FIELD)


func expect(id: int, expected: int):
	var actual: int = script_rules.select(c, id)
	check(actual == expected, "%s actor=%d expected=%03X got=%03X" % [c.code, id, expected, actual])


func talk(id: int, line):
	if not app.people.approach(app, id):
		check(false, "cannot reach actor " + str(id))
		return
	app.dest = app.pos
	ui.talk()
	# 地图对白按该次选中的日版编号核对每一页，包括说话人、停顿和末页。
	var ok: bool = (
		("\f".join(ui.pages) == c.text_for("%x" % line))
		if line is int
		else "".join(ui.pages).replace("\n", "").contains(line)
	)
	check(
		ui.mode == ui.Mode.TALK and ok,
		"talk %d %s %s" % [id, "%03X" % line if line is int else line, str(ui.pages)]
	)
	for n in 120:
		if ui.mode != ui.Mode.TALK:
			return
		if ui.page == 0 and ui.pages[0] == c.Four.CHAISANG_TALKS["238"][0]:
			debates += 1
		if ui.pages[ui.page].begins_with("张昭："):
			check(
				(
					not ui.portrait.visible
					and not ui.box.portrait_frame.visible
					and ui.words.text.begins_with("张昭：")
				),
				"Zhang Zhao speaks without a portrait"
			)
		key(KEY_Z)
		ui.advance(1. / 60.)
	check(false, "stalled " + str(id))


func check_chaisang_debate():
	var pages := Array(ui.pages)
	check(
		debates == 1 and pages == c.Four.CHAISANG_TALKS["238"],
		"first audience delivers the debate once, in order"
	)
	var position := -1
	for who in ["张昭", "虞翻", "步骘", "薛综", "陆绩", "严畯", "程秉"]:
		var ask: int = pages.find_custom(func(page): return page.begins_with(who + "："))
		check(
			ask > position and ask + 1 < pages.size() and pages[ask + 1].begins_with("诸葛亮："),
			"question and answer " + who
		)
		position = ask
	var text := "".join(pages)
	check(
		(
			pages.find_custom(func(page): return page.begins_with("黄盖：")) > position
			and text.find("孙权：") > text.find("黄盖：")
			and text.contains("共破曹")
		),
		"Huang Gai intervenes before Sun Quan"
	)
	check(
		c.step == c.Four.Step.TASKS and not ui.busy() and f.s.members.has("238"),
		"audience leaves the three tasks open"
	)


func exercise():
	stage(3, c.Three.Step.XINYE, "xinye_given", [1, 2, 3, 7, 9, 11, 12])
	open("R45-20")
	talk(123, 0x144)
	check(f.current.get("id", "") == "inn", "late Hu stay")
	for n in 300:
		if ui.mode == ui.Mode.FIELD:
			break
		ui.advance(1. / 60.)
	check(f.s.flags.get("hu_lodged", false) and not c.roster.carries(0x70), "uncollected letter")
	expect(123, 0x145)
	check(f.records.write(2), "save before accepting letter")
	check(f.records.restore(2), "load before accepting letter")
	talk(123, 0x145)
	check(f.s.flags.get("hu_letter", false) and c.roster.carries(0x70), "collect once on revisit")
	expect(123, 0x146)
	talk(123, 0x146)
	open("1D")
	talk(121, 0x79)
	check(f.current.get("id", "") == "shop", "Xinye provisional office")
	f.close()
	open("3B")
	talk(241, 0x79)
	check(f.current.get("id", "") == "shop", "Jingzhou provisional office")
	f.close()
	stage(3, c.Three.Step.VISIT, "xinye_given", [1, 2, 3, 7, 9, 11, 12])
	open("1D")
	expect(116, 0x1ca)
	open("22")
	talk(140, "客舍东边")
	check(
		not ui.busy() and not f.s.members.has("256") and not f.s.flags.has("yiji_report"),
		"Yi Ji provides directions only"
	)
	open("1D")
	var guest = app.people.by_role(256)
	check(guest != null and not ui.busy(), "meet Shan Fu outside")
	if not guest:
		return
	check(app.people.approach(app, guest.id), "approach Shan Fu")
	app.dest = app.pos
	ui.talk()
	var greeted := false
	var horse_questions := 0
	var heard_report := false
	for n in 240:
		if ui.mode == ui.Mode.APPROACH:
			ui.advance(1. / 60.)
		elif f.current.get("id", "") == "confirm":
			check(
				f.current.title == c.Three.Xu.HORSE_QUESTION and not f.s.members.has("256"),
				"only the horse question"
			)
			horse_questions += 1
			f.move_cursor(1 - f.current.pos)
			key(KEY_Z)
		elif ui.mode == ui.Mode.TALK:
			if "".join(ui.pages).contains("整衣下拜"):
				check(
					guest.at.distance_to(app.pos) == 16. and guest.face == -app.facing[0],
					"Shan Fu faces the speaker"
				)
				greeted = true
			check(not ui.pages[ui.page].contains("伊籍："), "no remote Yi Ji dialogue in the street")
			if "".join(ui.pages).contains("正领一万曹兵"):
				check(ui.pages[0].begins_with("徐庶："), "Xu Shu reports the vanguard")
				heard_report = true
			key(KEY_Z)
			ui.advance(1. / 60.)
		else:
			break
	check(
		(
			greeted
			and horse_questions == 1
			and heard_report
			and f.s.flags.get("yiji_report", false)
			and not ui.busy()
			and f.s.order.count(256) == 1
		),
		"decline horse, give orders and join"
	)
	open("22")
	expect(140, 0x1cf)
	talk(140, 0x1cf)
	open("1D")
	expect(116, 0x1ca)
	f.s.flags.done_22 = true
	expect(116, 0x1b6)
	stage(4, c.Four.Step.TASKS, "lu_su_found lu_spoke done_25", [8, 2, 3, 9, 11, 12, 238])
	open("50")
	expect(361, 0x235)
	talk(361, 0x235)
	expect(361, 0x236)
	open("3A")
	# 也可以先问军械，不能抢先消耗孙权的初见对白。
	talk(233, 0x23b)
	expect(231, 0x238)
	talk(231, 0x238)
	check_chaisang_debate()
	expect(231, 0x239)
	talk(231, 0x239)
	check(ui.pages.size() == 1 and ui.pages[0].contains("三桩难事"), "short reminder on repeat")
	talk(234, 0x23c)
	expect(232, 0x23a)
	talk(232, 0x23a)
	expect(232, 0x23a)
	check(f.records.write(1), "save 3A " + f.records.save_error)
	f.s.flags.erase("npc_spoken")
	check(f.records.restore(1), "reload 3A")
	expect(231, 0x239)
	talk(231, 0x239)
	check(debates == 1, "no second debate on reload")
	f.s.flags.witch_done = true
	f.s.flags.chapter_four = c.Four.Step.POWDER
	open("3A")
	expect(232, 0x256)
	talk(232, 0x256)
	expect(232, 0x257)
	expect(234, 0x23c)
	expect(233, 0x23b)
	stage(
		4,
		c.Four.Step.CHAIN,
		"lu_spoke lu_su_found done_25 done_26 witch_done powder_done",
		[8, 2, 3, 9, 11, 12, 238]
	)
	open("3A")
	expect(231, 0x294)
	expect(233, 0x263)
	talk(233, 0x263)
	expect(234, 0x260)
	talk(231, 0x294)
	expect(231, 0x295)
	f.s.flags.chain_done = true
	expect(231, 0x266)
	stage(6, c.Six.Step.BEIFA, "cao_done king_done north_done", [8, 9, 11, 12])
	open("R45-20")
	expect(123, 0x792)
	var money: int = f.s.gold
	var hp: int = f.army.maximum(8)
	f.army.member(8).hp = 1
	talk(123, 0x792)
	check(f.current.get("id", "") == "inn", "guest lodge")
	for n in 300:
		if ui.mode == ui.Mode.FIELD:
			break
		ui.advance(1. / 60.)
	check(ui.mode == ui.Mode.FIELD and f.army.member(8).hp == hp and f.s.gold == money, "free healing")
	check(not f.s.flags.get("luoyang_rest", false), "lodging does not trigger Luoyang")
	talk(123, 0x794)
	open("R45-20")
	expect(123, 0x792)
	f.s.flags.luoyang_rest = true
	open("R45-20")
	talk(123, "谢谢")
	open("S41-4")
	expect(36, 0x55)
	stage(6, c.Six.Step.XISHU, "wine_received wine_given pang_done", [2, 3, 15])
	open("92")
	expect(452, 0x5e3)
	expect(456, 0x5e4)
	f.s.flags.invitation = true
	expect(452, 0x5e6)
	expect(456, 0x5e5)
	# 日版以开箱为准。先核对未招孟达已开箱，再换成只有孟达、还没有开箱。
	f.s.found["312,1879"] = true
	expect(452, 0x5ef)
	expect(456, 0x5f0)
	f.s.found.erase("312,1879")
	c.roster.join(75)
	expect(452, 0x5e6)
	expect(456, 0x5e5)
	f.s.found["312,1879"] = true
	expect(452, 0x5ef)
	expect(456, 0x5f0)
	# 首次交谈不插选择，礼释后重新交谈时才可接受或拒绝招募。
	stage(6, c.Six.Step.YAN, "done_67 rein_done done_68", [3, 8, 11, 2])
	open("48")
	check(app.people.approach(app, 308), "reach Yan Yan")
	app.dest = app.pos
	check(f.records.write(2) and f.records.restore(2), "resume Ba city before first meeting")
	talk(308, "严老将军")
	check("\f".join(ui.pages) == c.Six.RELEASE_YAN, "entire release dialogue")
	check(
		f.s.flags.get("yan_released", false) and not ui.busy() and not f.s.flags.get("yan_done", false),
		"first talk releases without a prompt"
	)
	talk(308, "可肯让老夫")
	check(f.current.get("id", "") == "confirm", "offer only on next visit")
	key(KEY_DOWN)
	key(KEY_Z)
	check(ui.mode == ui.Mode.TALK and ui.pages[0] == c.text_for("484"), "original decline reply")
	key(KEY_Z)
	check(
		not ui.busy() and not f.s.flags.get("yan_done", false) and app.people.by_role(86) != null,
		"Yan Yan stays available"
	)
	stage(6, c.Six.Step.HANZHONG, "done_64 done_60 done_61 done_62 done_63", [8, 2, 3])
	open("4B")
	expect(327, 0x45c)
	expect(330, 0x417)
	open("4E")
	expect(347, 0x4e2)
	f.s.flags.chengdu_rest = true
	expect(347, 0x640)
	for i in 5:
		check(
			app.people.text_for(347 + i, true) == c.text_for("%x" % (0x640 + i)),
			"Chengdu archive second conversation " + str(i)
		)
	f.s.flags.cao_done = true
	open("4B")
	expect(327, 0x651)
	expect(330, 0x64e)
	open("4C")
	expect(336, 0x65e)
	for i in 4:
		var record: int = [0x65e, 0x65b, 0x65c, 0x65d][i]
		check(
			app.people.text_for(336 + i, true) == c.text_for("%x" % record),
			"Hanzhong archive second conversation " + str(i)
		)
	stage(6, c.Six.Step.EPILOG, "done_119", [8, 9, 11, 12])
	open("8C")
	expect(412, 0x7a3)
	expect(418, 0x7a9)


func projection():
	var tests: Array = JSON.parse_string(FileAccess.get_file_as_string(SOURCE + "projection.json"))
	var gaps := []
	var matched := 0
	var steps := [{}, c.Step, c.Two.Step, c.Three.Step, c.Four.Step, c.Five.Step, c.Six.Step]
	var original: int = app.index
	for sample in tests:
		var ch := int(sample.ch)
		stage(ch, steps[ch][sample.stage], " ".join(sample.flags), sample.party.map(func(i): return int(i)))
		if ch == 2:
			f.s.flags.chapter_two_view = sample.view
		for id in sample.items:
			c.roster.give(int(id))
		app.index = app.by_code[sample.code]
		app.facing[0] = Vector2.UP
		for key in sample.expected:
			var index := int(key)
			var actual: int = script_rules.select(c, index)
			var expected := int(sample.expected[key][0])
			if actual != expected:
				gaps.append([sample.label, sample.code, index, expected, actual, sample.expected[key][1]])
			else:
				matched += 1
	app.index = original
	check(gaps.is_empty() and matched > 0, "projected state mismatches " + str(gaps.slice(0, 4)))
	print("projection ", matched, " equal, ", gaps.size(), " different")
	var out := FileAccess.open(SOURCE + "projection-gaps.json", FileAccess.WRITE)
	out.store_string(JSON.stringify(gaps))
	out.close()


func run():
	if "--paths" in OS.get_cmdline_user_args():
		script_rules = preload("res://game/story/resident_dialogue.gd").new()
		cpu_vectors(true)
		print("JP TALK PATHS checks=", checks, " failures=", failures)
		quit(1 if failures else 0)
		return
	app = load("res://game/main.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	root.add_child(app)
	app.set_process(false)
	ui = app.front
	c = ui.campaign
	f = ui.field
	script_rules = c.resident_dialogue
	f.fast_text = true
	f.encounters = false
	f.records.folder = "user://dialogue_test"
	await process_frame
	for k in [KEY_ENTER, KEY_ENTER]:
		key(k)
		await process_frame
	preload("res://tools/support/dialogue_steps.gd").opening(ui, true)
	cpu_vectors()
	if "--project" in OS.get_cmdline_user_args():
		projection()
	exercise()
	print("RESIDENT DIALOGUE ", checks, " checks, ", failures, " failures")
	app.queue_free()
	await process_frame
	await process_frame
	quit(1 if failures else 0)
