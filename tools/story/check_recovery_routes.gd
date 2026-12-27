extends "res://tools/world/check_gate_entries.gd"


## 单项注入败北，全程走城门、关口和渡头。每次复归后读一次刚存的档，再走回事件。
func shu(stage: int, point: int, extra: Dictionary):
	inject([2, 3, 8, 11, 102, 75], 99)
	f.s.chapter = 6
	var fl: Dictionary = f.s.flags
	fl.recovery = point
	fl.visited_fu = true
	fl.liu_done = true
	fl.ma_done = true
	fl.dam_open = true
	fl.done_66 = true
	fl.done_67 = stage >= Step.YAN
	fl.rein_done = stage >= Step.YAN
	fl.done_68 = point >= 21
	fl.done_78 = stage >= Step.MIANZHU
	fl.jiang_joined = true
	fl.merge(extra, true)
	c.set_stage(stage)
	topup()


func ba_return():
	check(c.code == "95" and cell() == Vector2i(7, 6), "return to Ba hall")
	record(7)
	go(7, 30)
	go(13, 29)
	go(134, 204)
	check(c.code == "31" and cell() == Vector2i(7, 15), "north after Ba defeat")


func ba_cross():
	go(7, 35)
	check(c.code == "R56-12", "walk into Ba garrison")
	go(31, 29)
	go(7, 45)
	check(c.code in ["00", "01"] and cell() == Vector2i(134, 204), "cross Ba after defeat or fire")


func to_yuejun():
	ba_return()
	ba_cross()
	go(91, 219)
	go(15, 14)
	go(87, 185)
	go(15, 0)
	check(c.code in ["00", "01"] and cell() == Vector2i(87, 185), "leave Yuejun toward Mianzhu")


func to_hanzhong():
	check(
		c.code == "93" and cell() == Vector2i(7, 6) and f.s.flags.recovery == 20,
		"before Hanzhong return to Fushui"
	)
	record(7)
	go(7, 30)
	go(15, 29)
	go(119, 123)
	go(7, 29)
	go(114, 112)
	go(13, 14)
	go(119, 110)
	go(79, 21)
	walk(Vector2i.RIGHT)
	go(114, 99)
	go(7, 29)
	go(119, 82)


func hanzhong():
	# 南郑到汉中。正面攻城失利后守军换阵，王平开门后则改走城内一战。
	shu(Step.SHU, 20, {"done_58": true, "done_59": true, "done_66": false, "dam_open": false})
	warp("00", 119, 83)
	walk(Vector2i.UP)
	lose_battle(60)
	check(f.s.flags.get("zhang_retry", false) and not f.s.flags.get("done_60", false), "front assault retry")
	to_hanzhong()
	topup()
	battle(61)
	yes()
	check(
		f.s.flags.get("yang_invited", false) and f.s.flags.recovery == 20,
		"await first visit for Hanzhong checkpoint"
	)
	if failures:
		return
	shu(
		Step.SHU,
		20,
		{"wang_done": true, "done_58": true, "done_59": true, "done_66": false, "dam_open": false}
	)
	warp("00", 119, 83)
	walk(Vector2i.UP)
	lose_battle(62)
	check(
		not f.s.flags.get("zhanglu_done", false) and f.s.flags.get("yang_song_fell", false),
		"no duplicate Yang Song or early checkpoint"
	)
	to_hanzhong()
	topup()
	battle(63)
	yes()
	go(119, 82)
	check(c.code == "4C" and f.s.flags.recovery == 22, "register Hanzhong on entry")
	go(15, 29)
	party_down(64)
	check(
		c.code == "94" and cell() == Vector2i(7, 6) and not f.s.flags.get("done_64", false),
		"Yang Huai retry in Hanzhong"
	)
	record(7)
	topup()
	go(7, 30)
	go(15, 29)
	go(114, 99)
	go(7, 29)
	go(122, 110)
	go(0, 21)
	walk(Vector2i.LEFT)
	go(114, 112)
	go(13, 14)
	go(119, 123)
	go(7, 29)
	approach(119, 161)
	battle(64)
	go(119, 161)
	check(c.code == "4B" and f.s.flags.recovery == 20, "Fushui reentry overwrites Hanzhong")
	party_down(-1)
	check(c.code == "93" and app.people.by_role(277) == null, "Fushui before relief")


func yuejun_front():
	# 第 77 战城外硬攻。沿用本套件的控血胜场，验证 $6349 的双位和旧档。
	shu(
		Step.MIANZHU,
		21,
		{"done_70": true, "pass_clear": true, "done_75": true, "camp_retreat": true, "done_78": false}
	)
	warp("00", 87, 186)
	walk(Vector2i.UP)
	battle(77)
	check(
		f.s.flags.get("done_77", false) and f.s.flags.get("done_78", false),
		"Yuejun outside victory must clear both guards"
	)
	if failures:
		return
	f.s.flags.erase("done_78")
	record(7)
	check(
		f.s.flags.get("done_78", false) and not f.s.flags.get("jiang_gate", false),
		"legacy storm victory without false escort"
	)
	go(87, 185)
	check(
		c.code == "49" and not ui.busy() and not app.people.by_role(96) and app.people.by_role(79) != null,
		"no Li Yan after frontal win"
	)
	if failures:
		return
	approach(15, 12)
	yes()
	check(79 in f.s.order + f.s.reserve, "Wu Yi after storm")
	go(15, 0)
	check(c.code in ["00", "01"] and cell() == Vector2i(87, 185), "leave Yuejun after storm")


func flow():
	hanzhong()
	if failures:
		return
	yuejun_front()
	if failures:
		return
	shu(Step.LUOFENG, 20, {})
	warp("00", 118, 161)
	party_down(67)
	check(
		c.code == "93" and app.people.by_role(277) != null and not f.s.flags.get("done_67", false),
		"relief regardless of defeat"
	)
	record(7)
	go(7, 29)
	walk(Vector2i.DOWN)
	check(c.code == "93" and cell() == Vector2i(7, 29), "cannot depart without the reinforcements")
	approach(8, 5)
	check(c.step == Step.YAN and 8 in f.s.order and 2 in f.s.order, "reinforcements rejoin")
	if failures:
		return
	# 不等暗号。火起后退回北面，再穿过火后的关口。
	shu(Step.YAN, 21, {})
	warp("00", 134, 203)
	walk(Vector2i.DOWN)
	go(7, 35)
	c.after_battle(69, "win")
	check(c.walk_scene.quiet and c.walk_scene.active, "Ba signal waits")
	ui.advance(1. / 60.)
	key(KEY_Z)
	check(not ui.busy() and not f.s.flags.get("pass_fire", false), "skip signal")
	record(7)
	go(7, 35)
	check(c.code == "R56-12" and not app.people.by_role(252), "no guard on interrupted wait")
	go(31, 29)
	battle(71)
	go(31, 29)
	pages()
	check(c.code == "32" and cell() == Vector2i(7, 33), "Ba on fire")
	walk(Vector2i.DOWN)
	pages()
	check(cell() == Vector2i(7, 33), "must retreat")
	record(7)
	go(7, 14)
	check(c.code == "00" and cell() == Vector2i(134, 203), "north exit from burning Ba")
	walk(Vector2i.DOWN)
	ba_cross()
	if failures:
		return
	for group in [70, 71]:
		shu(Step.YAN, 21, {"done_69": true, "pass_warned": group == 70})
		warp("R56-12", 31, 28)
		party_down(group)
		ba_return()
		go(7, 35)
		battle(73 if group == 70 else 72)
		if group == 71:
			go(7, 35)
			approach(31, 23)
			yes()
			go(31, 29)
			battle(70)
			go(31, 29)
			go(7, 45)
		else:
			ba_cross()
		check(f.s.flags.get("pass_clear", false) and cell() == Vector2i(134, 204), "retry Ba " + str(group))
		if failures:
			return
	shu(
		Step.MIANZHU,
		21,
		{"done_70": true, "pass_clear": true, "done_75": true, "camp_retreat": true, "jiang_gate": true}
	)
	warp("30", 7, 4)
	party_down(80)
	to_yuejun()
	go(81, 151)
	go(0, 5)
	walk(Vector2i.LEFT)
	go(72, 148)
	check(c.code == "30" and not ui.busy(), "no forced retry at entrance")
	go(7, 4)
	walk(Vector2i.RIGHT)
	battle(80)
	check(
		not f.s.flags.has("resume_fight") and f.s.flags.get("done_80", false),
		"Mianzhu retry without a second pot"
	)
	if failures:
		return
	f.s.flags.done_81 = true
	warp("00", 54, 146)
	party_down(82)
	to_yuejun()
	go(72, 148)
	go(7, -1)
	go(71, 123)
	go(15, 29)
	go(54, 145)
	walk(Vector2i.DOWN)
	yes()
	battle(82)
	check(c.step == Step.HANZHONG, "retry duel")
	if failures:
		return
	shu(
		Step.HANZHONG,
		23,
		{
			"done_80": true,
			"done_81": true,
			"done_82": true,
			"done_83": true,
			"chengdu_rest": true,
			"liu_surrender": true,
			"cao_done": true,
			"done_88": true,
			"done_89": true
		}
	)
	warp("00", 118, 82)
	party_down(90)
	check(
		c.code == "86" and cell() == Vector2i(7, 6) and app.people.by_role(1) != null,
		"Hanzhong retry from Chengdu"
	)
	record(7)
	go(7, 30)
	go(16, 44)
	go(71, 123)
	go(15, 29)
	go(102, 121)
	go(21, 29)
	go(119, 123)
	go(7, 29)
	go(114, 112)
	go(13, 14)
	go(119, 110)
	go(79, 21)
	walk(Vector2i.RIGHT)
	go(114, 99)
	go(7, 29)
	go(119, 82)
	battle(90)
	go(119, 82)
	check(c.code == "4C" and f.s.flags.recovery == 22, "after retry register Hanzhong")
	party_down(-1)
	check(c.code == "94" and not app.people.by_role(1), "before Hanzhong inn Liu Bei stays in Chengdu")
	record(7)
	go(7, 30)
	stay(19, 20, "hanzhong_returned")
	party_down(-1)
	check(c.code == "94" and app.people.by_role(1) != null, "Hanzhong after night in town")
	north(
		Step.BEIFA,
		22,
		{
			"done_90": true,
			"done_93": false,
			"done_95": false,
			"mother_done": false,
			"ji_done": false,
			"doctor_letter": false,
			"done_97": false,
			"done_98": false,
			"done_99": false,
			"done_100": false,
			"tianshui_entered": false,
			"jiangwei_done": false
		}
	)
	warp("00", 193, 124)
	walk(Vector2i.UP)
	lose_battle(95)
	check(
		c.code == "94" and f.s.flags.recovery == 22 and not f.s.flags.ji_done and not c.roster.carries(0x7e),
		"no Ji Ping without Anding"
	)
	record(7)


func defeat_flow():
	pass
