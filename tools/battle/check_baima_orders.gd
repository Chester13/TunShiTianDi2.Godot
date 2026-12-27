extends "res://tools/support/play_story.gd"
## 实际走到白马坡后，复制进战队伍并在各自的随机种子下连续下达总攻。
## 不覆盖行军中的兵力、装备、等级或随机状态。样本统计只用于检查战斗分支。
const Battle = preload("res://game/battle/battle.gd")
var trials := 0
var sampled := []


func run():
	launch()
	trials = opt_number("--trials=", 1024)
	if "--normal" in opts:
		f.xp_mult = 1
		part1()
	else:
		load_game(1)
	if not stop:
		baima()
	check(sampled == [32, 33] and c.view == "guan", "return to Guan Yu")
	print("BAIMA ORDERS checks=", checks, " status=", "FAIL" if stop else "PASS")
	quit(int(stop))


func walk(d: Vector2i):
	super.walk(d)
	if not stop and not busy() and c.code == "00" and c.chapter == 2 and cell() == Vector2i(304, 113):
		if f.xp_mult == 1 or "--heal" in opts:
			top_up()
	# 1 倍经验下城外练兵要久得多，必要时从徐州南门回客栈补给。
	if stop or busy() or f.xp_mult != 1 or c.chapter != 1 or c.code != "00":
		return
	if cell() != Vector2i(321, 119) or f.s.order.size() != 5 or f.s.level >= 12:
		return
	if army.active().any(func(id): return army.member(id).hp * 3 < army.maximum(id) * 2):
		go(321, 118)
		xu_inn()
		go(21, 29)


func ji_inn():
	super.ji_inn()
	if (f.xp_mult == 1 or "--heal" in opts) and not stop:
		var orders := [[98, 1, 2], [84, 7, 9]]
		if f.s.gold >= 1250:
			orders.append([84, 1, 9])
		shop(7, 22, orders)


func top_up():
	revive()
	for unit in f.s.order:
		for donor in f.s.order:
			while (
				not stop
				and army.standing(unit)
				and army.member(unit).hp < army.maximum(unit)
				and bag_index(donor, 84) >= 0
			):
				use_pack(donor, 84, unit)


func fight(group: int):
	if group == 8 and not stop:
		roll_battles(32 if f.s.members.has("32") else 33)
	super.fight(group)
	if group in [6, 7] and not stop and (f.xp_mult == 1 or "--heal" in opts):
		top_up()


func roll_battles(guest: int):
	var b := Battle.new()
	var party := Battle.Army.new()
	party.db = army.db
	var original: Dictionary = f.s.duplicate(true)
	var saved_rng: int = army.rng.state
	var totals := {
		"guest": guest,
		"trials": trials,
		"xp": f.xp_mult,
		"jp": b.jp_orders,
		"state": stat(),
		"form": f.s.form,
		"loadout": f.s.order.map(func(id): return army.gear(id)),
		"enemy_first": 0,
		"guest_first": 0,
		"liu_first": 0,
		"chen_first": 0,
		"first_miss": 0,
		"first_ko": 0,
		"baima": 0,
		"win": 0,
		"lose": 0,
		"max_round": 0,
	}
	for sample in trials:
		party.state = original.duplicate(true)
		party.rng.seed = 20261226 + sample
		b.start(party, 8, 0)
		var opening := b.opening(b.rand(64))
		b.initiative_bonus = opening == Battle.Opening.ALLIES
		b.turn(opening == Battle.Opening.ENEMIES)
		match b.queue[0].unit.id:
			14:
				totals.enemy_first += 1
			1:
				totals.liu_first += 1
			7:
				totals.chen_first += 1
			_:
				totals.guest_first += 1
		var struck := false
		while b.ended.is_empty() and b.round_no < 80:
			if not b.step():
				b.turn()
			elif b.actor.get("id", 0) == 14 and not struck:
				struck = true
				check(b.victim.id == guest, "target guest first")
				if b.cue == 0x3d:
					totals.first_miss += 1
				else:
					check(b.actor.crit == 5, "critical when not dodged")
					if b.victim.hp == 0:
						totals.first_ko += 1
		check(b.ended in ["baima", "win", "lose"], "no loop")
		if stop:
			return
		totals[b.ended] += 1
		totals.max_round = maxi(totals.max_round, b.round_no)
	check(saved_rng == army.rng.state and original == f.s, "trial isolation")
	check(totals.baima + totals.win + totals.lose == trials, "counts")
	if trials >= 1024:
		check(totals.first_miss > 0 and totals.enemy_first < trials, "random hit and turn order")
	print("ORDERS ", JSON.stringify(totals))
	sampled.append(guest)
