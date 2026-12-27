extends SceneTree
## 比较日版 CPU 结果，并通过实际背包、出手队列与战斗播放状态测试。
const Army = preload("res://game/state/army.gd")
const Battle = preload("res://game/battle/battle.gd")
const Items = preload("res://game/battle/combat_items.gd")
var party := Army.new()
var b := Battle.new()
var checks := 0
var failed := 0


func check(ok: bool, reason: String):
	checks += 1
	if not ok:
		failed += 1
		if failed < 14:
			printerr("FAIL ", reason)


func setup():
	party.reset()
	party.state.chapter = 6
	party.state.level = 55
	party.state.tp = 220
	party.state.order = [8, 2, 3, 11, 70]
	party.state.advisor = 8
	for id in party.state.order:
		party.state.members[str(id)] = {"hp": party.maximum(id), "bag": [], "wear": []}
	b.start(party, 58, 7)
	b.buffs[0].form = 5
	for unit in b.sides[1]:
		unit.iq = 1
		unit.hp = 11000
		unit.max_hp = 11000
	b.sides[0][0].iq = 215
	b.sides[0][0].strength = 20
	b.set_hp(b.sides[0][0], 5000)
	b.sides[0][0].max_hp = 5000
	party.rng.seed = 706211


func give(k: int, target: Dictionary = {}):
	var u: Dictionary = b.sides[0][0]
	check(party.give(party.bag(u.id), k), "add %02X" % k)
	var aim := u if target.is_empty() else target
	b.queue = [{"unit": u, "cmd": b.choice("item", aim, k)}]


func math_cases():
	var content = FileAccess.get_file_as_string("res://tools/fixtures/items.json")
	if content.is_empty():
		check(false, "missing item fixtures")
		return
	var data: Dictionary = party.integers(JSON.parse_string(content))
	for v in data.damage:
		var damage := b.tactical_damage(v[0], v[1], v[2], v[3], v[4], v[5], bool(v[6]), v[7])
		check(v[8] == damage, "item damage %s != %s" % [v, damage])
	for v in data.hit:
		b.fixed = v[5]
		b.terrain = v[6]
		var rate := b.hit_threshold(v[0], v[1], v[2], v[3], v[4])
		check(b.hit_result(v[0], rate, v[1], v[7], v[8], v[9], v[10]) == bool(v[11]), "item hit " + str(v))
	for v in data.healing:
		var restored := b.mul(party.spell(20).power, maxi(v[0], v[1])) / maxi(1, v[2] - 1)
		check(restored == v[3], "金仙计 " + str(v))


func casts():
	for item in [63, 102, 103, 104]:
		setup()
		var u: Dictionary = b.sides[0][0]
		var own := party.bag(u.id)
		var skill: int = {63: 5, 102: 5, 103: 10, 104: 15}[item]
		give(item)
		check(b.step() and b.queue.is_empty(), "single volley %02X" % item)
		check(b.group_spell.targets == [5, 6, 7, 8, 9] and b.tactic == skill, "ordered targets")
		check(b.changes.size() == 5, "all five changes in one action " + str(b.changes))
		var values := []
		for roll in 16:
			values.append(-b.tactical_damage(skill, 215, roll, 5, 0, 5))
		for n in range(5, 10):
			check(b.changes.get(n, 0) in values, "uses actual intelligence")
		check(b.effect_id() == {63: 0, 102: 2, 103: 9, 104: 6}[item], "item FX %02X" % item)
		check(b.playback.is_item and b.playback.sounds.has([74 if item == 103 else 73, 0x2c]), "one use cue")
		check(b.playback.sounds.filter(func(q): return q[1] == 0x2c).size() == 1, "no repeated item cue")
		if item == 63:
			check("火神" not in b.message and b.cue == 0 and b.playback.effect_begin == -1, "no crossbow fire")
		check(own.size() == int(item == 63) and party.state.spent == 0, "item consumption")
		setup()
		b.buffs[1][33] = true
		give(item)
		check(b.step() and b.changes.is_empty() and b.queue.is_empty(), "immune stops volley")
		check(party.bag(b.sides[0][0].id).size() == int(item == 63), "consume book on block")
		setup()
		b.fixed = 41
		give(item)
		check(b.step() and b.changes.is_empty() and b.effect_id() == 0, "original battle protection")
		check(
			b.group_spell.targets.size() == 5 and b.queue.is_empty() and not b.spell_success,
			"all miss in one action"
		)
		setup()
		b.set_hp(b.sides[1][0], 0)
		b.sides[1][1].status[46] = true
		give(item)
		check(
			b.step() and b.victim == b.actor and b.changes.has(0) and not b.sides[1][1].status.has(46),
			"first live reflects"
		)
		check(
			b.changes.keys() == [0, 7, 8, 9] and b.group_spell.targets == [6, 7, 8, 9],
			"reflect once and skip fallen"
		)
		check(b.queue.is_empty() and b.spell_reflections == 1, "no pending target")
		check(
			"我军损失" in b.playback.pages.back()[1] and "敌军损失" in b.playback.pages.back()[1], "actual recipients"
		)


func manuals():
	for i in 8:
		setup()
		var skill: int = [38, 39, 35, 32, 33, 47, 29, 20][i]
		check(Items.route(105, i) == Vector2i(skill, [5, 5, 5, 0, 0, 5, 0, 128][i]), "manual order")
		b.terrain = 1
		if i == 7:
			for u in b.sides[0]:
				b.set_hp(u, 100)
		if i == 5:
			b.set_hp(b.sides[1][0], 3900)
		# 保留所有实际随机调用，找可命中的随机输入。第一抽必须选中所测的书页。
		var probe := RandomNumberGenerator.new()
		for seed_value in range(1, 10000):
			probe.seed = seed_value
			if probe.randi() % 8 != i:
				continue
			if i <= 5:
				var draws := Battle.FCRandom.strategy(probe.randi(), i <= 2)
				if draws.x or draws.y >= 6 or (i == 2 and draws.z >= 215):
					continue
			party.rng.seed = seed_value
			break
		give(105)
		check(
			(
				b.step()
				and b.tactic == skill
				and party.state.spent == 0
				and party.bag(b.sides[0][0].id).is_empty()
			),
			"manual %d" % i
		)
		match i:
			0, 1:
				check(b.sides[1][0].status.has(skill), "control " + str(i))
			2:
				check(b.sides[1][0].hp == 0, "assassination")
			3, 4:
				check(b.buffs[0].has(skill), "protection " + str(i))
			5:
				check(b.sides[1][0].hp == 1949 and b.effect_id() == 0, "half plus one")
			6:
				check(b.buffs[0].form == 8 and b.playback.ticks == 406, "manual veil")
			7:
				check(b.queue.is_empty() and b.changes.size() == 5, "one manual, one heal")
				check(b.playback.sounds == [[73, 0x2c], [148, 0x33]], "one use and one healing cue")
				for u in b.sides[0]:
					check(u.hp == mini(2199, u.max_hp), "whole army %s %d" % [u.title, u.hp])
	setup()
	b.buffs[0].form = 8
	var u: Dictionary = b.sides[0][0]
	var before: int = u.hp
	Items.begin(b, u, 105, 7)
	check(before == u.hp, "one veil stops golden healing")
	b.buffs[1].form = 8
	b.set_hp(u, 200)
	Items.begin(b, u, 105, 7)
	check(u.hp == 2299, "two veils allow healing")


func medicines():
	# 日版 $9C72 出手时再查使用者。下令后倒下不能靠队列里的招魂丹自救或施救。
	for self_target in [false, true]:
		setup()
		var actor: Dictionary = b.sides[0][0]
		var ally: Dictionary = b.sides[0][1]
		b.set_hp(ally, 0)
		give(98, actor if self_target else ally)
		b.set_hp(actor, 0)
		check(not b.step() and b.queue.is_empty() and not b.cue, "fallen user loses queued order")
		check(
			not b.fielded(actor) and not b.fielded(ally) and party.bag_index(actor.id, 98) >= 0,
			"no revival or pill loss"
		)
	setup()
	give(98)
	check(
		b.step() and not b.cue and party.bag_index(b.sides[0][0].id, 98) >= 0,
		"no charge for using on a living officer"
	)
	for k in [84, 85, 86, 87, 89, 90, 98]:
		setup()
		var v: Dictionary = b.sides[0][1]
		b.set_hp(v, 0 if k == 98 else 10)
		give(k, v)
		check(b.step(), "medicine use")
		check(v.hp == mini(v.max_hp, Items.amount(k) + (0 if k == 98 else 10)), "restore %02X" % k)
		check(b.effect_id() == (7 if k == 98 else 5), "heal fx %02X" % k)
		if k == 98:
			check(b.cue == 0x37, "resurrection sound")
	for k in [95, 96, 97]:
		for spent in [0, 1, 29, 30, 31, 55, 255]:
			setup()
			party.state.spent = spent
			give(k)
			check(
				(
					b.step()
					and party.state.spent == maxi(0, spent - 30)
					and party.bag(b.sides[0][0].id).is_empty()
					and b.cue == 0
				),
				"recover tactics"
			)
	setup()
	give(94)
	check(
		(
			b.step()
			and party.bag(b.sides[0][0].id).is_empty()
			and party.state.smoke == 64
			and party.state.smoke_source == 94
		),
		"battle smoke"
	)
	for item in [88, 91]:
		setup()
		var v: Dictionary = b.sides[1][0]
		b.buffs[1].form = 8
		give(item, v)
		check(b.step() and b.actor.crit == 1 and b.strikes[0].x == 0x21, "first critical rank")
	for k in [89, 90, 91]:
		var mirror := RandomNumberGenerator.new()
		mirror.seed = 277
		party.rng.seed = 277
		for i in 512:
			check(
				Items.consume(k, party.rng) == (mirror.randi() % int({89: 16, 90: 8, 91: 4}[k]) == 0),
				"stone wear"
			)


func formations():
	for side in 2:
		setup()
		var actor: Dictionary = b.sides[side][0]
		b.buffs[side].form = 0
		actor.sp = 250
		b.queue = [{"unit": actor, "cmd": b.choice("spell", {}, 29)}]
		check(b.step() and b.playback.ticks == 333 and b.cue == 0, "silent group")
		var i := 82
		for d in range(20, 1, -1):
			for frame in d:
				check(b.playback.shown(side, 8, i) == bool(d % 2), "hide tick " + str(i))
				i += 1
		check(not b.playback.shown(side, 8, -1), "invisible in menus")
		b.round_no = b.buffs[side].until
		check(b.step() and b.buffs[side].form == 0 and b.playback.ticks == 326, "expiry")
		i = 12
		for d in range(1, 20):
			for frame in d:
				check(b.playback.shown(side, 0, i) == bool(d % 2), "appear tick " + str(i))
				i += 1
		check(not b.step() and b.playback.ticks == 0, "expiry returns control")


func _initialize():
	party.db = Army.integers(preload("res://data/system.json").data.duplicate(true))
	b.jp_orders = true
	setup()
	math_cases()
	casts()
	manuals()
	medicines()
	formations()
	print("JP ITEM RULES checks=", checks, " failures=", failed)
	quit(int(failed > 0))
