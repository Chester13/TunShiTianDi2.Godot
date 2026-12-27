extends "res://tools/check_system.gd"
## 用独立随机源选菜单路径，逐笔核对掉落、物品总数、金钱及存读档。
const Battle = preload("res://game/battle/battle.gd")
const Six = preload("res://game/story/chapter_six.gd")
const Gear = [33, 62, 67, 71, 60, 43, 73, 74]
var dice := RandomNumberGenerator.new()
var stats := {}
var trace := []
var iteration := 0
var session := 0
var battle := Battle.new()


func roll(n: int) -> int:
	return dice.randi_range(0, n - 1)


func mark(label: String):
	stats[label] = stats.get(label, 0) + 1


func history(label: String):
	trace.append(label)
	if trace.size() > 14:
		trace.pop_front()


func total() -> PackedInt64Array:
	var counts := PackedInt64Array()
	counts.resize(128)
	var groups := [field.s.armory, field.s.store]
	for m in field.s.members.values():
		groups.append(m.bag)
		groups.append(m.wear)
	for group in groups:
		for row in group:
			counts[row[0]] += row[1]
	for k in field.s.key_items:
		counts[k] += 1
	return counts


func verify(expected: PackedInt64Array, gold: int):
	var actual := total()
	check(actual == expected, "item accounting")
	check(field.s.gold == gold, "gold %d/%d" % [field.s.gold, gold])
	for id in field.s.order:
		check(party.used_slots(id) <= party.LIMIT and party.gear(id).size() == 6, "capacity " + str(id))
	check(field.s.store.size() <= 64, "warehouse capacity")
	if not field.pages.is_empty():
		var p: Dictionary = field.current
		check(p.rows.is_empty() or (p.pos >= 0 and p.pos < p.rows.size()), "cursor " + str(p.id))
		if p.id == "bag" and p.extra.id != -1:
			for e in p.extra.items:
				check(
					e.index < e.list.size() and e.list[e.index][0] == e.k and e.list[e.index][1] == e.count,
					"stale row"
				)
	if failed:
		var changed := {}
		for k in 128:
			if actual[k] != expected[k]:
				changed[k] = [expected[k], actual[k]]
		printerr(
			"seed ", session, " step ", iteration, " delta ", changed, " trail ", trace, " info ", field.info
		)


func open_menu():
	match roll(12):
		0, 1, 2, 3, 4:
			field.open_commands()
			choose(3)
		5, 6:
			field.open_commands()
			choose(2)
		7, 8, 9:
			field.service({"lines": [0x49 if roll(2) else 0x4e]})
			if roll(2):
				key(KEY_RIGHT)
		10:
			field.service({"lines": [0x8c]})
		11:
			field.open_commands()
			choose(1)


func save_cycle():
	mark("reload")
	var at := roll(4) + 1
	var before: Array = [field.s.armory, field.s.store, field.s.order, field.s.key_items].duplicate(true)
	var worn := {}
	for id in field.s.order:
		worn[id] = [party.gear(id), party.bag(id)].duplicate(true)
	check(field.records.write(at), "write " + field.records.save_error)
	if failed:
		return
	check(field.records.restore(at), "restore")
	check(
		before == [field.s.armory, field.s.store, field.s.order, field.s.key_items], "stock changed on load"
	)
	for id in field.s.order:
		check(worn[id] == [party.gear(id), party.bag(id)], "gear changed on load " + str(id))


func patrol(expected: PackedInt64Array):
	battle.start(party, -1, roll(5))
	battle.jp_orders = false
	battle.gold_mult = 0
	battle.xp_mult = 0
	for u in battle.sides[1]:
		u.hp = 0
	battle._check_defeat()
	var old: int = party.rng.state
	var k: int = battle._roll_drop_item()
	party.rng.state = old
	battle.finish()
	battle.finish()
	if k:
		expected[k] += 1
		mark("top" if k in Gear else "normal")
		check(battle.result.contains("获得" + party.item(k).name), "loot message")
	mark("patrol")


func interact(expected: PackedInt64Array, gold: int) -> int:
	if field.pages.is_empty():
		if roll(6) == 0:
			patrol(expected)
		else:
			open_menu()
		return gold
	var p: Dictionary = field.current
	var n: int = p.rows.size()
	var pick := roll(maxi(1, n))
	if p.id == "root" or n == 0:
		key(KEY_X)
		return gold
	if p.id == "offers" or (p.id == "packs" and field.pages[0].id == "market"):
		if not roll(5):
			key(KEY_LEFT)
			mark("tab")
			return gold
	if p.id == "packs" and roll(2):
		pick = n - 1
	if p.id == "bag" and n > 10 and not roll(3):
		key(KEY_PAGEDOWN if roll(2) else KEY_PAGEUP)
		mark("page")
		return gold
	if not roll(7):
		history(p.id + "/back")
		mark("back")
		key(KEY_X)
		return gold
	if p.id == "item" and p.rows[pick] in ["使用", "查看"]:
		pick = p.rows.find("转交")
		if pick < 0:
			key(KEY_X)
			return gold
	var buying: bool = field.pages[0].id == "market" and field.pages[0].pos == 0
	if buying and p.id in ["confirm", "treasure_slot"]:
		var offers: Dictionary = field.pages[1]
		var item: int = offers.extra.goods[offers.pos]
		var pay: bool = p.id == "treasure_slot" or pick == 0
		if p.extra.get("equipment", false):
			var id: int = field.s.order[p.extra.receiver]
			var slots: Array = party.gear(id)
			var ready: bool = (
				party.slot(item) != party.TREASURE or (item not in slots and 0 in slots.slice(party.TREASURE))
			)
			pay = pick == 1 or (party.compatible(id, item) and ready)
		if pay:
			expected[item] += 1
			gold -= party.item(item).price
			mark("买入")
	elif p.id == "confirm":
		pick = 1 if roll(4) else 0
		var action: String = p.rows[pick]
		if action in ["卖出", "丢弃"]:
			var bag: Dictionary = field.pages[2]
			var item: int = bag.extra.items[bag.pos].k
			expected[item] -= 1
			if action == "卖出":
				gold = mini(party.GOLD_MAX, gold + party.sale_price(item))
		mark(action)
	history("%s/%s" % [p.id, p.rows[pick]])
	mark(p.id)
	field.move_cursor(pick - p.pos)
	key(KEY_Z)
	return gold


func setup_session():
	dice.seed = session
	party.rng.seed = session + 101
	party.reset()
	field.update_walk()
	ui.xuzhou()
	var roster = ui.campaign.roster
	field.s.chapter = 6
	field.s.flags.chapter_six = Six.Step.BEIFA
	field.s.flags.north_done = true
	for id in [102, 87, 123, 8, 11, 4, 6]:
		roster.join(id)
	roster.arrange([102, 87, 123, 8, 11, 4, 6], false)
	roster.sync_story()
	field.s.gold = 3500000 if session % 2 else party.GOLD_MAX - 2
	for k in range(8, 99):
		if party.item(k).name:
			party.stash(k, 2 + roll(3))
	for k in [0x64, 0x70, 0x6e, 0x72]:
		party.receive_key(k)
	for k in [0x71, 0x6a, 0x77]:
		party.stash(k)
	for id in field.s.order:
		party.equip_set(id, true)
		for k in [84, 84, 98, 81, 86, 80, 8]:
			if roll(4):
				party.give(party.bag(id), k, party.LIMIT, true)
	for i in 63 if session % 2 else 4:
		party.give(field.s.store, 8, 64, true)
	field.update_walk()


func run():
	AudioServer.set_bus_mute(0, true)
	load_game()
	ui.change(ui.Mode.FIELD)
	var start := 104
	var steps := 2400
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="):
			start = int(arg.trim_prefix("--seed="))
		if arg.begins_with("--steps="):
			steps = int(arg.trim_prefix("--steps="))
	for s in [start, start + 1]:
		session = s
		setup_session()
		var expected := total()
		var gold: int = field.s.gold
		for i in steps:
			iteration = i
			if i % 137 == 0:
				if not field.pages.is_empty():
					field.close()
				save_cycle()
			elif not roll(30):
				field.close()
			else:
				gold = interact(expected, gold)
			verify(expected, gold)
			if failed:
				break
		field.close()
		if failed:
			break
	print("FREE INVENTORY seed=", start, " stats=", stats, " checks=", checks, " failures=", failed)
	app.queue_free()
	await process_frame
	await process_frame
	quit(int(failed > 0))
