extends "res://tools/story/check_xingyang.gd"
## 过五关绕行洛阳。由城门走进大殿，校验交谈时机、读档、换队和错过赠礼的走法。
const Rift = preload("res://game/story/time_rift.gd")


func lin():
	return app.people.by_role(Rift.LIN)


func enter_palace():
	go(287, 121)
	check(c.code == "8C" and not ui.busy(), "early Luoyang city")
	go(23, 9)
	check(c.code == "9A" and cell() == Vector2i(7, 29), "walk through palace entrance")
	check(lin() != null and not ui.busy(), "only voluntary talk")
	if not lin():
		return
	check(Vector2i(lin().home / 16.) == Vector2i(8, 5), "beside throne")
	check(not app.valid(Vector2(7.5, 5.5) * 16.), "throne tile")
	check(not app.people.occupied(Vector2(7.5, 6.5) * 16.), "throne approach clear")
	check(
		(
			lin().sheet.flat.get_image().get_data()
			== preload("res://assets/characters/walk/lin_ke_si.png").get_data()
		),
		"original six frames"
	)
	check(
		(
			app.people.portrait(Rift.LIN).get_image().get_data()
			== preload("res://assets/characters/portraits/lin_ke_si.png").get_data()
		),
		"portrait"
	)
	app.people.sync_story(app, c.code)
	check(app.people.active.filter(func(a): return a.id == Rift.LIN).size() == 1, "one visitor after refresh")


func leave_palace():
	go(7, 30)
	check(c.code == "8C" and not lin(), "guest stays in palace")
	go(23, 44)
	check(c.code == "00" and not lin(), "back on map")


func flow():
	escort(Step.XINGYANG)
	warp("00", 274, 123)
	check(not army.has_imperial_seal() and not f.s.flags.has("zheng_visits"), "fresh visit")
	enter_palace()
	if failures:
		return
	go(7, 6)
	key(KEY_Z)
	pages()
	check(not army.has_imperial_seal(), "no automatic reward or throne search")
	leave_palace()
	go(279, 108)
	pages()
	check(c.code == "1B" and f.s.flags.get("hu_invited", false), "can skip seal and meet Hu Ban")
	check(not army.has_imperial_seal(), "no grant on exit")
	if failures:
		return
	escort(Step.XINGYANG)
	warp("00", 274, 123)
	enter_palace()
	if failures:
		return
	go(8, 6)
	app.facing[0] = Vector2.UP
	record(8)
	check(lin() != null and not army.has_imperial_seal(), "unclaimed after reload")
	if failures:
		return
	var stage: int = c.step
	var k: int = army.IMPERIAL_SEAL
	var cash: int = f.s.gold
	var storage: Array = [army.bag(2), f.s.armory, f.s.store].duplicate(true)
	check(army.important(k) and army.slot(k) < 0 and army.sale_price(k) == 0, "important and unsellable")
	app.facing[0] = Vector2.UP
	key(KEY_Z)
	for phrase in ["见过你", "传国玉玺", "保管"]:
		check(ui.mode == ui.Mode.TALK and ui.portrait.accessibility_name == "林克斯", "speaker " + phrase)
		check(ui.words.text.contains(phrase), "dialogue " + phrase + " " + ui.words.text)
		check(not army.has_imperial_seal(), "gift only after speech")
		key(KEY_Z)
	check(ui.mode == ui.Mode.TALK and ui.words.text.contains("两倍"), "passive effect explained")
	check(c.roster.carries(k) and f.s.key_items.count(k) == 1, "one seal in important items")
	pages()
	check(f.s.gold == cash and [army.bag(2), f.s.armory, f.s.store] == storage, "no cost or personal slot")
	check(
		c.step == stage and not ui.busy() and not f.s.flags.has("rift_letter"),
		"no main story or letter changes"
	)
	check("两倍" in f.paint.item_hint(k), "inventory hint")
	check(
		f.packs.groups().any(func(g): return g.id < 0 and g.items.any(func(e): return e.k == k)),
		"key visible"
	)
	record(9)
	check(lin() != null and army.has_imperial_seal(), "received after reload")
	app.facing[0] = Vector2.UP
	key(KEY_Z)
	check(ui.mode == ui.Mode.TALK and ui.words.text.contains("拜托"), "repeat reminder")
	pages()
	check(f.s.key_items.count(k) == 1, "no stacking")
	leave_palace()
	go(279, 108)
	pages()
	check(c.code == "1B" and c.step == stage and c.roster.carries(k), "continue to Hu Ban with seal")
	if failures:
		return
	check(f.records.restore(8), "load prior save")
	check(not army.has_imperial_seal(), "no cross-save effect")
	f.s.flags.zheng_visits = Rift.VISITS
	f.s.flags.rift_letter = true
	app.facing[0] = Vector2.UP
	key(KEY_Z)
	key(KEY_X)
	check(ui.mode == ui.Mode.TALK and ui.page == 0, "B keeps the seal dialogue open")
	pages()
	check(f.s.key_items.count(k) == 1 and f.s.flags.rift_letter, "seal and letter coexist")
	c.swap_parties()
	check(c.view == "liu" and c.roster.carries(k), "handoff to Liu Bei")
	warp("9A", 7, 6)
	check(not lin() and not c.talk(Rift.LIN), "not available in Liu Bei's view")
	escort(Step.BANDITS)
	warp("9A", 7, 6)
	check(not lin() and not c.talk(Rift.LIN), "after crossing")
	f.s.chapter = 6
	f.s.flags = {"chapter_six": c.Six.Step.EPILOG, "luoyang_rest": true, "zheng_visits": Rift.VISITS}
	warp("9A", 7, 6)
	check(not lin() and not c.talk(Rift.LIN), "no seal giver at final palace")
	check(not army.has_imperial_seal(), "fresh army clears seal")
	print("LUOYANG SEAL early=9A tile=(8,5) repeat reload handoff bypass final checked")


func defeat_flow():
	pass
