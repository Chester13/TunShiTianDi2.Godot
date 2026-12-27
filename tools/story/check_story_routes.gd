extends "res://tools/check_chapter_six.gd"


func flow():
	inject([2, 3, 7, 9, 11, 12], 99)
	f.s.chapter = 6
	f.s.flags.chapter_six = Step.SHU
	for k in c.recovery.db.points.size():
		var cp: Dictionary = c.recovery.db.points[k]
		c.recovery.place(c, k)
		var room: String = cp.room
		check(c.code == room and app.history.size() == 2, "exit trail " + room + " " + cp.town)
		if app.history.size() != 2:
			continue
		app.backtrack()
		check(app.valid(app.pos), "town exit " + c.code)
		app.backtrack()
		check(c.code in ["00", "01"] and app.valid(app.pos), "world exit " + cp.town + " " + str(cell()))
	var e = c.FieldEvents
	var count := 0
	for group in e.LOCATIONS:
		var fl: Dictionary = (
			{
				38: {"done_37": true, "done_35": true, "done_36": true},
				51: {"done_50": true},
				52: {"lv_rebel": true},
				66: {"dam_open": true},
				88: {"cao_done": true},
				89: {"cao_done": true},
				90: {"cao_done": true},
				100: {"done_99": true},
				111: {"done_109": true},
				116: {"spell_done": true},
				123: {"done_119": true},
				53: {"done_52": true},
				54: {"done_52": true, "ambush_retry": true},
				55: {"done_52": true},
				61: {"zhang_retry": true},
				63: {"wang_done": true, "yang_song_fell": true},
				81: {"done_80": true},
				110: {"cao_retry": true}
			}
			. get(group, {})
		)
		if group in [101, 102, 103, 104, 105]:
			fl.done_100 = true
		if group in [106, 107]:
			fl.bo_done = true
		if group == 124:
			fl.done_119 = true
		if group == 123:
			fl.done_124 = true
		if group in [120, 121, 122]:
			fl.done_119 = true
		var chapter: int = 5 if group < 56 else 6
		var stage: int = -1
		for n in 12:
			if group in e.groups(chapter, n):
				stage = n
				break
		var tile: Vector2i = e.LOCATIONS[group]
		check(e.encounter(chapter, stage, "01", tile, fl) == group, "initial group " + str(group))
		check(e.encounter(chapter, stage, "4C", tile, fl) == -1, "indoor block " + str(group))
		fl["done_%d" % group] = true
		check(e.encounter(chapter, stage, "00", tile, fl) != group, "victory suppress " + str(group))
		count += 1
	print("FIELD EVENTS ", count)
	c.after_battle(58, "escape")
	check(not f.s.flags.has("done_58"), "retreat cannot win")
	c.after_battle(-1, "win")
	check(not f.s.flags.has("done_-1"), "random battle has no story flag")
	f.s.flags.chapter_six = Step.BEIFA
	f.s.flags.north_done = true
	warp("00", 125, 85)
	for i in 3:
		walk(Vector2i.RIGHT)
		check(cell() == Vector2i(126 + i, 85), "north pass walk " + str(i))
	check(cell() == Vector2i(128, 85), "north pass")
	for i in 3:
		walk(Vector2i.LEFT)
	check(cell() == Vector2i(125, 85), "north pass return")
	f.s.flags.chapter_six = Step.LAST
	f.s.flags.done_119 = true
	f.s.flags.bagua_done = true
	f.s.flags.halberd = true
	warp("00", 246, 84)
	walk(Vector2i.RIGHT)
	check(cell() == Vector2i(246, 84), "no teleport over Luoyang river")
	warp("00", 242, 76)
	walk(Vector2i.UP)
	for tick in 300:
		if not c.ferry.sailing:
			break
		c.advance_ferry(1. / 60., Vector2.DOWN)
	check(cell() == Vector2i(258, 84) and not c.ferry.sailing, "Luoyang ferry")
	warp("00", 233, 141)
	walk(Vector2i.UP)
	check(c.code == "3C" and app.valid(app.pos), "late Xinye")
	f.s.flags.chapter_six = Step.YAN
	warp("31", 7, 36)
	walk(Vector2i.UP)
	battle(69)
	check(not ui.busy() and f.s.flags.get("pass_fire", false), "guard after waiting")
	walk(Vector2i.UP)
	check(c.code == "R56-12", "inside Ba")
	walk(Vector2i.DOWN)
	pages()
	battle(71)
	walk(Vector2i.DOWN)
	pages()
	check(
		f.s.flags.get("pass_clear", false) and f.s.flags.get("pass_burned", false) and c.code == "32",
		"Ba fire branch"
	)


func defeat_flow():
	if failures:
		return
	c.set_stage(Step.WEI)
	f.s.flags.spell_done = true
	f.s.flags.wei_done = true
	c.after_battle(117, "escape")
	warp("85", 16, 8)
	check(not ui.busy() and not f.s.flags.has("resume_fight"), "no indoor retry shortcut")
	warp("00", 209, 77)
	walk(Vector2i.DOWN)
	check(ui.mode == ui.Mode.ENCOUNTER and ui.wipe.group == 116, "repeat counterspell at Wuzhang")
	thunder(116)
	check(c.code == "6F" and f.s.flags.recovery == 28, "timeout returns to Huang")
