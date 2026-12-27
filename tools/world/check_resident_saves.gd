extends "res://tools/check_chapter_two.gd"
## 从缺少中间事件的新旧档读入，按实际存读档路径检查首次载入和再次载入。
const KEYS = [
	"", "chapter_one", "chapter_two", "chapter_three", "chapter_four", "chapter_five", "chapter_six"
]


func load_at(
	ch: int,
	stage: int,
	code: String,
	flags: Dictionary,
	items: Array = [],
	team: Array = [1, 2, 3, 7, 9, 11, 12]
):
	f.army.reset(true)
	f.s.chapter = ch
	f.s.flags = flags.duplicate()
	f.s.flags[KEYS[ch]] = stage
	if ch == 2:
		f.s.flags.chapter_two_view = "liu"
	for id in team:
		c.roster.join(id)
	for k in items:
		check(c.roster.give(k), "item before saving")
	c.roster.sync_story()
	app.open_map(app.by_code[code])
	app.place_test(7, 9)
	var original: Dictionary = f.s.members.duplicate(true)
	var figures := []
	for attempt in 2:
		check(f.records.write(8), "write " + code)
		f.army.reset()
		check(f.records.restore(8), "restore " + code)
		check(c.code == code and c.step == stage, "no implicit stage change " + code)
		check(f.s.members == original, "inventory retained " + code)
		check(app.people.cue == "" and not ui.busy(), "no scene during restore " + code)
		var seen: Array = app.people.active.map(func(actor): return actor.id)
		if attempt:
			check(seen == figures, "idempotent restore " + code)
		figures = seen


func expect(ids: Array, missing: Array):
	for slot in ids:
		check(app.people.active.any(func(a): return a.id == slot), "expected " + str(slot))
	for slot in missing:
		check(not app.people.active.any(func(a): return a.id == slot), "absent " + str(slot))


func early_map():
	for ch in [4, 5]:
		var step: int = c.Four.Step.ARROWS if ch == 4 else c.Five.Step.TALLY
		load_at(ch, step, "P125-18", {"powder_used": true})
		expect([370, 372], [371])
		for inside in [Vector2i(24, 4), Vector2i(23, 6), Vector2i(23, 8), Vector2i(12, 9)]:
			app.place_test(inside.x, inside.y)
			for attempt in 2:
				check(f.records.write(8) and f.records.restore(8), "load old cave location")
				var expected: Vector2i = Vector2i(23, 8) if inside.y < 8 else inside
				check(Vector2i(app.pos / 16) == expected, "only return trapped parties to the door")
				expect([370, 372], [371])
				check(
					not f.s.found.has("312,1879") and not c.roster.carries(0x6f), "never grant a map on load"
				)
		app.place_test(24, 4)
		check(f.investigate(), "old chamber investigation")
		pages()
		check(not f.s.found.has("312,1879") and not c.roster.carries(0x6f), "no premature chest")
		load_at(ch, step, "P125-18", {"powder_used": true}, [0x6f])
		f.s.found["312,1879"] = true
		app.place_test(24, 4)
		check(f.records.write(8) and f.records.restore(8), "restore early map owner")
		expect([371], [372])
		check(
			(
				Vector2i(app.pos / 16) == Vector2i(24, 4)
				and c.roster.carries(0x6f)
				and f.s.found.has("312,1879")
			),
			"keep a looted item and the player's position"
		)
	load_at(6, c.Six.Step.XISHU, "P125-18", {"invitation": true, "meng_pass": true})
	app.place_test(24, 4)
	check(f.records.write(8) and f.records.restore(8), "restore after accepting invitation")
	check(
		Vector2i(app.pos / 16) == Vector2i(24, 4) and f.s.flags.get("meng_pass", false),
		"permitted chamber unchanged"
	)


func flow():
	early_map()
	load_at(2, Step.AUDIENCE, "10", {}, [], [1])
	expect([66, 67, 69, 70], [64, 65, 68, 71])
	load_at(2, Step.AUDIENCE, "10", {"yan_fallen": true, "wen_fallen": true}, [], [1])
	expect([66, 67, 68, 69, 70, 71], [64, 65])
	load_at(2, Step.COMPLETE, "S45-4", {})
	expect([], [73, 74])
	load_at(2, Step.COMPLETE, "S45-4", {"guanding_wait": true, "zhang_returned": true})
	expect([73], [74])
	load_at(3, c.Three.Step.VISIT, "S45-6", {"visit_once": true})
	expect([75], [76, 77])
	load_at(3, c.Three.Step.BOWANG, "22", {"visit_once": true}, [], [1, 2, 3, 8])
	expect([140], [141])
	check(app.people.approach(app, 140), "legacy Yi Ji reachable")
	key(KEY_Z)
	pages()
	check(f.s.flags.get("yiji_report", false) and 8 in f.s.order, "legacy report without removing Kongming")
	load_at(3, c.Three.Step.BOWANG, "05", {"visit_once": true, "yiji_report": true}, [], [1, 2, 3, 8])
	expect([27, 28], [29, 30, 31])
	load_at(
		3,
		c.Three.Step.BOWANG,
		"05",
		{"visit_once": true, "yiji_report": true, "done_22": true},
		[],
		[1, 2, 3, 8]
	)
	expect([], [27, 28])
	load_at(3, c.Three.Step.BOWANG, "3F", {"sword_seal": true, "done_22": true}, [], [1, 2, 3, 8, 9, 11])
	expect([252], [253, 254, 255, 256, 257, 258, 259])
	load_at(4, c.Four.Step.SEEK, "50", {"seek_boat": true, "done_25": true})
	expect([362], [367])
	load_at(4, c.Four.Step.SEEK, "50", {"done_25": true})
	expect([], [362])
	load_at(4, c.Four.Step.LAW, "50", {"lu_su_found": true})
	expect([363, 367], [362])
	load_at(5, c.Five.Step.REBEL, "9E", {"done_52": true})
	expect([], [505])
	load_at(6, c.Six.Step.YAN, "R56-12", {"done_69": true})
	expect([203], [])
	load_at(6, c.Six.Step.YAN, "R56-12", {"done_69": true, "done_76": true})
	expect([], [203])
	load_at(6, c.Six.Step.MIANZHU, "R47-14", {"jiang_joined": true}, [], [1, 2, 3, 8, 102])
	expect([377], [378])
	load_at(6, c.Six.Step.BEIFA, "94", {"king_done": true})
	expect([463], [467])
	check(not f.s.flags.get("north_done", false), "do not appoint officers early")
	load_at(6, c.Six.Step.BEIFA, "91", {"ji_done": true, "done_96": true}, [0x7e])
	expect([445], [])
	check(not f.s.flags.get("mother_done", false), "old battle does not complete treatment")
	load_at(6, c.Six.Step.BEIFA, "R47-6", {"fu_done": true, "done_96": true}, [0x7e])
	expect([125], [])
	check(f.s.flags.get("doctor_letter", false) and f.s.flags.get("ji_done", false), "old medical referral")
	load_at(6, c.Six.Step.BEIFA, "97", {"mother_done": true, "done_96": true}, [], [1, 2, 3, 8, 9])
	expect([468, 469], [])
	load_at(6, c.Six.Step.JIETING, "97", {"jiangwei_done": true}, [], [1, 2, 3, 8, 18])
	expect([468], [469])
	load_at(6, c.Six.Step.JIETING, "98", {"jiangwei_done": true}, [0x7f], [1, 2, 3, 8, 18])
	expect([470], [471])
	check(f.s.flags.get("pass_hint", false), "old crossing pass recognized")
	load_at(6, c.Six.Step.WEI, "00", {"done_112": true, "lu_dispatch": true})
	expect([13], [])
	check(not f.s.flags.get("lu_report", false), "new report still pending")
	load_at(6, c.Six.Step.WEI, "99", {"done_112": true})
	expect([472], [])
	check(f.s.flags.get("lu_audience", false), "old Lu audience completed")
	load_at(6, c.Six.Step.LAST, "85", {}, [0x65])
	expect([407], [406])
	print("RESIDENT SAVES ", checks, " checks ", failures, " failures")


func defeat_flow():
	pass
