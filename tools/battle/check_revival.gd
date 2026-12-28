extends "res://tools/battle/check_item_rules.gd"
## 招魂保护只属于本场战斗中刚被救回的武将，持续到本回合的火攻结算结束。


func revive_unit(unit: Dictionary, by_item: bool):
	var caster: Dictionary = b.sides[0][0]
	b.set_hp(unit, 0, true)
	var spent: int = party.state.spent
	if by_item:
		give(0x62, unit)
	else:
		b.queue = [{"unit": caster, "cmd": b.choice("spell", unit, 52)}]
	check(b.step() and b.cue == 0x37 and unit.hp == 400, "revival succeeds")
	if by_item:
		check(party.bag(caster.id).is_empty(), "revival consumes one item")
	check(party.state.spent == spent + (0 if by_item else party.spell(52).cost), "revival cost")
	check(unit in b.live(0) and party.standing(unit.id), "revived unit still counts as alive")


func orders_and_expiry(by_item: bool):
	setup()
	var unit: Dictionary = b.sides[0][1]
	var foe: Dictionary = b.sides[1][0]
	var ally: Dictionary = b.sides[0][2]
	var locked := b.choice("hit", unit)
	revive_unit(unit, by_item)
	check(is_same(b.next_target(b.sides[0][0]), ally), "skip revived slot on follow-up")
	foe.hp = 100
	b.queue = [{"unit": foe, "cmd": locked}]
	check(b.step() and is_same(b.victim, ally) and unit.hp == 400, "redirect a queued hit")
	for i in 32:
		check(not is_same(b.automatic_target(0), unit), "patrol and automatic attacks")
		check(not is_same(b.confused_target(ally), unit), "confusion")
	foe.hp = foe.max_hp
	foe.sp = 0
	b.enemy_squad.focus = unit.slot
	for siege in [false, true]:
		b.city_siege = siege
		for i in 32:
			var order := b.opponent(foe)
			check(order.action == "hit" and not is_same(order.target, unit), "boss focus and siege targeting")
	b.magic(foe, b.sides[1][0], 34, true)
	check(not b.attackable(unit), "dispel does not remove revival protection")
	b.magic(foe, unit, 35, true)
	check(unit.hp == 400, "assassination")
	b.magic(foe, unit, 37, true)
	check(not unit.status.has(37), "confusion spell")
	b.magic(foe, unit, 47, true)
	check(unit.hp == 400, "single-target damage spell")
	b.magic(ally, unit, 20, true)
	check(unit.hp > 400, "can still receive healing")
	var hp: int = unit.hp
	var lead: Dictionary = b.sides[0][0]
	var before: int = lead.hp
	foe.iq = 240
	var rng_state := party.rng.state
	var share := b.spell_damage(foe, 5, b.spell_variation(), 5, before)
	party.rng.state = rng_state
	b.magic(foe, {"all": true, "side": 0}, 5, true)
	check(unit.hp == hp and not b.group_spell.targets.has(unit.slot), "no group hit or effect")
	check(before - lead.hp == share and share > 0, "no extra damage transferred to teammates")
	check(not b.step() and b.round_no == 2, "next round begins")
	check(is_same(b.next_target(b.sides[0][0]), unit), "slot becomes targetable again")
	b.strike(foe, unit, 1)
	check(unit.hp < hp, "ordinary hit next round")


func follow_up():
	setup()
	var foe: Dictionary = b.sides[1][0]
	var lead: Dictionary = b.sides[0][0]
	var unit: Dictionary = b.sides[0][1]
	revive_unit(unit, false)
	b.buffs[1].form = 2
	b.buffs[0].form = 3
	b.set_hp(lead, 1)
	b.strike(foe, lead, 1)
	check(lead.hp == 0 and b.queue.size() == 1, "first strike knocks out the leader")
	check(b.step() and is_same(b.victim, b.sides[0][2]) and unit.hp == 400, "follow-up skips revival")


func reflected_attacks():
	setup()
	var unit: Dictionary = b.sides[0][1]
	var foe: Dictionary = b.sides[1][0]
	revive_unit(unit, true)
	foe.status[46] = true
	b.magic(unit, foe, 5, true)
	check(unit.hp == 400 and foe.hp == foe.max_hp, "reflected spell cannot hurt the revived caster")
	b.set_form(1, 9, 4)
	b.strike(unit, foe, 1)
	check(unit.hp == 400 and foe.hp == foe.max_hp, "counter gate cannot hit the revived attacker")


func last_survivor():
	setup()
	var unit: Dictionary = b.sides[0][1]
	var foe: Dictionary = b.sides[1][0]
	revive_unit(unit, true)
	for ally in b.live(0):
		if not is_same(ally, unit):
			b.set_hp(ally, 0, true)
	check(not b.defeated(0) and b.automatic_target(0).is_empty(), "alive with no attack targets")
	b.queue = [
		{"unit": foe, "cmd": b.choice("hit", unit)},
		{"unit": foe, "cmd": b.choice("enemy")},
		{"unit": foe, "cmd": b.choice("spell", {"all": true, "side": 0}, 5)}
	]
	for i in 5:
		if not b.step():
			break
		check(b.strikes.is_empty() and b.changes.is_empty(), "no phantom damage")
	check(unit.hp == 400 and b.round_no == 2 and b.ended == "", "last survivor reaches next round")
	check(is_same(b.automatic_target(0), unit), "normal targeting resumes")


func fire_and_healing():
	setup()
	var first: Dictionary = b.sides[0][1]
	var second: Dictionary = b.sides[0][2]
	revive_unit(first, true)
	revive_unit(second, false)
	b.magic(b.sides[0][0], {"all": true, "side": 0}, 20, true)
	check(first.hp > 400 and second.hp > 400, "group healing reaches both revived slots")
	b.scripted_fire = 12
	b.field_fire = true
	var burned := []
	for i in 7:
		if not b.step():
			break
		burned.append(b.victim.slot)
	check(burned == [0, 3, 4] and b.round_no == 2, "round-end fire skips both revivals")
	check(b.live(0).size() == 5, "protected slots remain in the formation")
	b.start(party, 58, 7)
	check(is_same(b.next_target(b.sides[0][0]), b.sides[0][1]), "no carryover into a new battle")


func unsuccessful_revival():
	setup()
	var unit: Dictionary = b.sides[0][1]
	give(0x62, unit)
	check(b.step() and not party.bag(b.sides[0][0].id).is_empty(), "unused pill is kept")
	b.magic(b.sides[0][0], unit, 52, true)
	check(not b.spell_success and is_same(b.next_target(b.sides[0][0]), unit), "no protection on failure")
	b.set_hp(unit, 200)
	b.magic(b.sides[0][0], unit, 20, true)
	check(is_same(b.next_target(b.sides[0][0]), unit), "normal healing gives no protection")
	b.set_hp(unit, 0, true)
	b.buffs[1][33] = true
	b.magic(b.sides[0][0], unit, 52)
	check(not unit.hp and not b.revival_protected(unit), "blocked revival grants no protection")


func _initialize():
	party.db = Army.integers(preload("res://data/system.json").data.duplicate(true))
	b.jp_orders = false
	orders_and_expiry(true)
	orders_and_expiry(false)
	follow_up()
	reflected_attacks()
	last_survivor()
	fire_and_healing()
	unsuccessful_revival()
	print("REVIVAL checks=", checks, " failures=", failed)
	quit(int(failed > 0))
