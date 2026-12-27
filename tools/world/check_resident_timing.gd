extends "res://tools/check_chapter_two.gd"


## 主章回归走拒绝后再收，本例走当场答应、再访和不换图的刷新。
func flow():
	f.army.reset(true)
	f.s.level = 99
	f.s.chapter = 2
	f.s.flags.chapter_two = Step.FERRY
	f.s.flags.chapter_two_view = "guan"
	f.s.flags.guan_room_started = true
	c.roster.join(2)
	c.roster.leave([1])
	c.roster.join(Two.LADY)
	f.army.grant_red_hare()
	f.update_walk()
	for room in ["06", "18", "13", "P37-1", "S45-4", "2C"]:
		warp(room, 8, 8)
		check(app.people.active.is_empty(), "before crossing " + room)
	f.s.flags.done_14 = true
	c.set_stage(Step.BANDITS)
	warp("13", 8, 8)
	check(app.people.active.size() == 1, "Guan Ding available after crossing")
	warp("00", 296, 49)
	walk(Vector2i.UP)
	check(c.code == "00" and cell() == Vector2i(296, 49), "before entering camp")
	battle(15)
	answer_zhou(true)
	check(12 in f.s.order and c.step == Step.GUCHENG, "immediate surrender")
	walk(Vector2i.UP)
	check(c.code == "06" and app.people.active.size() == 3, "only bandits on first visit")
	check(not app.people.occupied(Vector2(22.5, 24.5) * 16), "leader does not block")
	for a in app.people.active:
		check(c.talk(a.id), "bandit greeting")
		check(ui.pages[0] == "头领还好吗？", "16F")
		pages()
	warp("00", 353, 36)
	walk(Vector2i.UP)
	ui.advance(135. / 60.)
	check(ui.mode == ui.Mode.TALK and not f.combat, "no Zhang Fei battle")
	pages()
	check(app.people.by_role(248) != null, "Cai Yang on same map")
	warp("18", 26, 20)
	check(app.people.active.is_empty(), "cannot speak to Zhao Yun before Cai Yang")
	warp("00", 353, 36)
	visit(350, 36)
	battle(17)
	go(353, 35)
	visit(27, 13)
	if failures:
		return
	f.current.pos = 1
	key(KEY_Z)
	pages()
	check(not f.s.members.has("3") and f.current.get("id", "") == "confirm", "Zhang Fei asks again")
	yes()
	check(3 in f.s.order and not app.people.by_role(248), "Zhang Fei joins after retry")
	warp("00", 353, 36)
	walk(Vector2i.UP)
	check(app.people.active.size() == 4 and not app.people.by_role(3), "three guards and Zhao Yun")
	visit(26, 13)
	yes()
	check(11 in f.s.order and app.people.active.size() == 3, "guards remain")
	# 下一章重访旧地点不能重新生成战前人物。
	f.s.chapter = 3
	f.s.flags.chapter_three = c.Three.Step.REBELS
	warp("9C", 8, 8)
	check(
		app.people.active.size() == 4 and not app.people.by_role(123) and not app.people.by_role(124),
		"only regular residents before Ma Chao"
	)
	for room in ["06", "18"]:
		warp(room, 8, 8)
		check(
			app.people.active.size() == 3 and not app.people.by_role(3) and not app.people.by_role(12),
			"only ordinary guards after crossing " + room
		)
	for room in ["1B", "2C"]:
		warp(room, 8, 8)
		check(app.people.active.is_empty(), "no stale actors " + room)


func defeat_flow():
	pass
