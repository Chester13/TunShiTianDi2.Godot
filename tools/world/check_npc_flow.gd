extends "res://tools/check_chapter_two.gd"


## 独立存档。跳过邀请、无家书、已击败王植的旧档和跨章替换。
func flow():
	f.army.reset(true)
	f.s.level = 99
	f.s.flags.chapter_one = ChapterOne.Step.COMPLETE
	c.init_chapter_two()
	c.swap_parties()
	c.set_stage(Step.LUO_PASS)
	c.roster.join(Two.LADY)
	f.army.grant_red_hare()
	f.update_walk()
	warp("1A", 7, 14)
	pages()
	check(f.s.flags.get("temple_invited", false) and app.people.by_role(158) != null, "direct entry")
	var original: int = army.member(2).hp
	for n in 3:
		yes()
		check(army.member(2).hp == (original >> (n + 1)), "drink " + str(n + 1))
	battle(11)
	check(not app.people.by_role(158) and app.people.by_role(281) != null, "temple after victory")
	warp("00", 279, 109)
	walk(Vector2i.UP)
	check(c.code == "1B" and ui.mode == ui.Mode.TALK, "automatic welcome")
	pages()
	check(cell() == Vector2i(5, 5) and not ui.busy(), "lodging without letter")
	visit(6, 5)
	check(not ui.busy() and not f.s.flags.has("done_12"), "no letter")
	go(5, 4)
	check(c.code == "1F", "inn entered")
	go(12, 5)
	app.facing[0] = Vector2.UP
	check(app.people.look(app, app.pos, Vector2.UP) == app.people.by_role(329), "across inn table")
	if failures:
		return
	key(KEY_Z)
	check(f.current.get("id", "") == "inn" and f.inn.price == 14, "lodging offered")
	f.current.pos = 1
	key(KEY_Z)
	ui.advance(1.)
	check(ui.words.text == "这样啊，\n请别太勉强自己。", "ordinary decline")
	key(KEY_Z)
	ui.advance(.5)
	check(not ui.busy(), "decline")
	f.s.gold = 0
	key(KEY_Z)
	key(KEY_Z)
	ui.advance(1.5)
	check(ui.words.text == "钱不够，恕不能让您住店。" and c.code == "1F", "insufficient fare")
	key(KEY_Z)
	ui.advance(.5)
	f.s.gold = 14
	f.s.spent = 2
	army.member(2).hp = army.maximum(2) - 3
	key(KEY_Z)
	key(KEY_Z)
	ui.advance(4.5)
	check(ui.black.visible and f.inn.line == 0x156 and ui.words.text == f.inn.FIRE_TEXT[0], "room on fire")
	check(c.code == "00" and cell() == Vector2i(279, 108) and app.history.is_empty(), "outside Xingyang")
	check(
		f.s.gold == 0 and f.s.spent == 2 and army.member(2).hp == army.maximum(2) - 3, "no rest during fire"
	)
	key(KEY_Z)
	ui.advance(1.1)
	check(ui.words.text == f.inn.FIRE_TEXT[1] and f.inn.ready and not f.combat, "fire second page")
	key(KEY_Z)
	ui.advance(1.7)
	check(not f.curtain.visible and not ui.black.visible and app.bgm.current_track == 5, "fade into battle")
	battle(12, true)
	check(c.step == Step.QIN_QI, "fire and departure")
	check(
		c.code == "00" and cell() == Vector2i(279, 108) and app.facing[0] == Vector2.DOWN, "return to field"
	)
	walk(Vector2i.UP)
	check(c.code == "00" and cell() == Vector2i(279, 107), "walk north")
	if failures:
		return
	f.s.flags.erase("hu_invited")
	c.set_stage(Step.XINGYANG)
	warp("1B", 5, 22)
	record(8)
	visit(5, 21)
	check(c.step == Step.QIN_QI and not ui.busy(), "old victory without replay")


func defeat_flow():
	pass
