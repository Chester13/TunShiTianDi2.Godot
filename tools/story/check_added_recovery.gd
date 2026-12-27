extends "res://tools/support/play_story.gd"
## 读本轮主线的普通存档，按玩家走法再到战场。可选 --play-losses 逐回合承伤。
## 同时验证复归房间、两层门表、渡船、未完成标记和重新接敌。
const DefeatProbe = preload("res://tools/support/defeat_probe.gd")
var attempted := {}
var retried := {}


func revive_at_checkpoint(target: int, place: String, at: Vector2i):
	# 招魂测试另存到第二槽，再读回复归原档。原档的重战不会多出丹药或兵力。
	var formation: Array = f.s.order.duplicate()
	var revived: Array = army.active()
	check(target in formation and target not in revived, "unconscious companion at checkpoint")
	var donor: int = 0
	for id in revived:
		if bag_index(id, 98) >= 0:
			donor = id
			break
	var issued := false
	if not donor:
		for id in revived:
			if army.give(army.bag(id), 98):
				donor = id
				issued = true
				break
	check(donor != 0, "conscious donor")
	if stop:
		return
	f.open_commands()
	select(f.current.rows.find("道具"))
	select(f.s.order.find(donor))
	select(f.current.rows.find("招魂丹"))
	select(f.current.rows.find("使用"))
	check(f.current.id == "pass_item" and f.current.extra.ids == formation, "choose target")
	select(formation.find(target))
	check(army.standing(target) and army.member(target).hp == mini(army.maximum(target), 400), "revival hp")
	for i in 7:
		if not busy():
			break
		key(KEY_X)
	check(
		not busy() and c.code == place and cell() == at and app.pos == app.dest,
		"no warp after using medicine"
	)
	check(
		f.s.order == formation and target in army.marching() and army.active().size() == revived.size() + 1,
		"only the selected member returns"
	)
	if stop:
		return
	check(f.records.write(2) and f.records.restore(2), "reload after revival")
	check(
		c.code == place and cell() == at and f.s.order == formation and target in army.marching(),
		"saved medicine position and party"
	)
	print(
		"REVIVAL ",
		army.who(target),
		" ",
		c.code,
		" ",
		cell(),
		" hp=",
		army.member(target).hp,
		" test_item=",
		issued,
		" active=",
		army.active()
	)
	check(
		f.records.restore(1) and not army.standing(target) and army.active() == revived,
		"original checkpoint unchanged"
	)


func recovery(group: int, place: String, at: Vector2i, town: String, world: Vector2i):
	pages()
	if ui.mode == ui.Mode.ENCOUNTER:
		ui.advance(66 * TICK)
	for n in 1200:
		if f.combat and f.current.get("id") in ["battle", "action"]:
			break
		if f.current.get("id") == "battle_text":
			key()
		else:
			ui.advance(TICK)
	check(f.combat and f.fight.fixed == group, "wipe target " + str(group))
	if stop:
		return
	if DefeatProbe.enabled():
		check(DefeatProbe.play(f, ui, key), "defeat by enemy actions " + str(group))
		if stop:
			return
	else:
		for u in f.fight.sides[0]:
			f.fight.set_hp(u, 0)
		f.fight._check_defeat()
		check(f.fight.ended == "lose", "actual loss " + str(group))
		f.settle()
	pages()
	check(f.current.get("id") == "result", "loss page " + str(group))
	if stop:
		return
	key()
	pages()
	print("RECOVERY ", group, " -> ", stage(), " history ", app.history, " party ", f.s.order)
	check(c.code == place and cell() == at and not busy() and app.pos == app.dest, "recovery square")
	check(not app.people.occupied(app.pos) and app.grid.get_pixelv(cell()).g8 < 8, "clear terrain")
	check(
		(
			app.history.size() == 2
			and app.history[1][0] == app.by_code[town]
			and Vector2i(app.history[0][1] / 16) == world
		),
		"exit stack"
	)
	check(not f.s.flags.get("done_%d" % group, false) and not army.active().is_empty(), "party can retry")
	if stop:
		return
	f.records.folder = "user://added_recovery"
	check(f.records.write(1) and f.records.restore(1), "save and load after defeat")
	check(c.code == place and cell() == at and not busy(), "recovery after reload")
	revive_at_checkpoint(256 if group == 22 else 11, place, at)
	if stop:
		return
	if group == 22:
		check(
			f.s.flags.has("xu_post") and f.s.members.has("256") and not f.s.flags.get("xu_left", false),
			"Xu stays"
		)
		go(7, 14)
		if c.code == "22":
			walk(D)
		city("1D")
		go(15, 29)
		go(217, 161)
		city("05")
		talk(11, 44)
	else:
		check(
			not f.s.flags.get("yan_done", false) and not f.s.flags.get("yan_released", false),
			"no early release"
		)
		if DefeatProbe.enabled():
			revive()
			recover(.95)
			check(c.code == place and cell() == at and army.standing(11), "rested in Fushui")
			print("RESTED AT FUSHUI ", stat(), " ", cell())
		go(7, 30)
		city("4B")
		go(15, 29)
		city("00")
		go(125, 168)
		sail(17)
		go(165, 198)
	if stop:
		return
	pages()
	if ui.mode == ui.Mode.ENCOUNTER:
		ui.advance(66 * TICK)
	check(f.combat and f.fight.fixed == group, "same battle after walking back")
	if stop:
		return
	retried[group] = true
	print("RETRY ", group, " ", stage(), " steps=", steps)


func fight(expected: int):
	if expected not in [22, 68] or attempted.has(expected):
		super.fight(expected)
		return
	attempted[expected] = true
	if expected == 22:
		recovery(22, "22", Vector2i(7, 7), "1D", Vector2i(233, 140))
	else:
		recovery(68, "93", Vector2i(7, 6), "4B", Vector2i(119, 161))
	if stop:
		return
	super.fight(expected)
	check(f.fight.ended == "win", "successful rematch " + str(expected))
	print("RETRIED ", expected, " ", f.fight.ended, " ", stat())


func run():
	launch()
	load_game(2)
	if not stop:
		march_to_vanguard()
	if not stop:
		load_game(12)
		go(15, 29)
		sail(17)
		go(165, 198)
		fight(68)
	check(retried.size() == 2, "two recoveries and two playable retries")
	print("ADDED RECOVERY checks=", checks, " retried=", retried, " status=", "FAIL" if stop else "PASS")
	quit(int(stop))
