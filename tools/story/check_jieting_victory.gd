extends "res://tools/battle/check_retreat_paths.gd"
## 街亭从第 86 行向南进张郃战，第一次撤退失败后靠战斗取胜。
## 来自同模式主线第 16 段的普通记录。等级、金钱、武器和丹药均通过游戏获取。
var training := false
var heals := 0
var pills := 0
var recoveries := 0


func shop(x: int, y: int, items: Array, arms := false):
	# 日版决策下只要在天水多带智复丹，已有装备足以坚持到战斗结束。
	if f.fight.jp_orders and c.code == "8E":
		if arms:
			items = [[56, 0, 2], [58]]
		else:
			items = [[98, 11, 9], [97, 6, 9], [97, 123, 9], [97, 4, 9]]
	super.shop(x, y, items, arms)


func train_outside_tianshui():
	# 默认出招下张郃会多次施完复计。出发前打野战，购置药品并穿戴所得装备。
	training = true
	cast_smoke = false
	var start := randoms
	var north := Vector2i(193, 124)
	go(north.x, north.y)
	for n in 16000:
		if stop or (f.s.level >= 99 and f.s.gold >= 630000):
			break
		if army.available() < 62 or f.s.order.any(func(id): return not army.standing(id)):
			go(193, 123)
			revive()
			stay(13, 22)
			go(17, 29)
			go(north.x, north.y)
			if f.s.form != 2:
				magic(23, 0)
		walk(D if cell() == north else U)
	training = false
	cast_smoke = true
	var trained := randoms - start
	print("TRAIN battles=", trained, " ", stat())
	check(trained > 0 and f.s.level == 99 and f.s.gold >= 630000, "天水野战与补给")
	if stop:
		return
	savepoint(3)
	resume_point(3)
	go(193, 123)
	shop(19, 22, [[97, 6, 9], [97, 4, 9], [97, 123, 9], [97, 18, 9]])
	shop(7, 22, [[65, 0, 2], [42, 0, 5]], true)
	stay(13, 22)
	go(17, 29)
	for id in f.s.order:
		army.equip_set(id, false)
	for id in [11, 123, 18, 4, 6, 87, 102]:
		army.equip_set(id, true)
	if f.s.form != 2:
		magic(23, 0)


func contact(x: int, y: int, group: int):
	if group == 98 and not f.fight.jp_orders:
		train_outside_tianshui()
	super.contact(x, y, group)


func hold_gate(b):
	var units: Array = b.live(0)
	var pill := bag_index(f.chosen.id, 97)
	if (
		pill >= 0
		and b.available_tp() < (39 if b.jp_orders else 55)
		and not b.plans.values().any(func(p): return p.k == 97)
	):
		select(4 if f.current.id == "battle" else 3)
		select(pill)
		return
	var hurt: int = units.find_custom(func(u): return u.hp * 5 < u.max_hp * 3)
	if hurt >= 0 and f.chosen.slot == 0 and b.available_tp() >= 4 and 20 in b.tactics():
		select(2)
		select(f.current.extra.spells.find(20))
		select(hurt)
		return
	select(0)
	if f.current.id == "target":
		select(0)


func combat_turn(group: int):
	if stop:
		return
	if training and group == -1:
		if f.current.id in ["battle", "action"]:
			order_tactics()
			return
	if group == 101 and attempts == 1:
		var b = f.fight
		if f.current.id in ["battle", "action"]:
			hold_gate(b)
			return
		if f.current.id == "play":
			if b.message.contains("张郃 施展完复计"):
				heals += 1
				print("HEAL round=", b.round_no, " ", b.message, " SP=", b.sides[1][0].sp)
			if b.message.contains("智复丹"):
				pills += 1
			if b.message.contains("金仙计"):
				recoveries += 1
	super.combat_turn(group)


func run():
	launch()
	load_game(16)
	f.records.folder = "user://jieting_victory"
	ambush_outward()
	go(153, 86)
	savepoint(1)
	resume_point(1)
	camp()
	arrange_line([11, 123, 4, 18, 6, 87, 102])
	advise(87)
	magic(23, 0)
	print("BEFORE ", stat())
	cross_group(101, 31, 1, "win")
	print("AFTER ", stat())
	check(f.fight.round_no > 1 and f.fight.live(1).is_empty(), "撤退失败后全歼张郃")
	walk(U)
	walk(D)
	check_field()
	check(cell() == Vector2i(153, 87) and not f.combat, "击破后再次经过不打")
	savepoint(2)
	resume_point(2)
	walk(U)
	walk(D)
	check_field()
	check(f.s.flags.get("done_101", false) and cell() == Vector2i(153, 87) and not f.combat, "胜利读档不重战")
	print(
		"JIETING VICTORY heals=",
		heals,
		" pills=",
		pills,
		" recoveries=",
		recoveries,
		" checks=",
		checks,
		" status=",
		"FAIL" if stop else "PASS"
	)
	quit(int(stop))
