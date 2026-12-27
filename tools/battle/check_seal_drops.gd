extends "res://tools/check_battle_drops.gd"
## 对照未持有时的逐席最终概率，并把抽值落到每个非空区间内实测。
const WIDTH := 1 << 32


class SealProbe:
	extends "res://game/battle/battle.gd"
	var ticket := 0
	var calls: Array[int] = []

	func rand(n: int) -> int:
		calls.append(n)
		return ticket % n


func award_at(probe: SealProbe, ticket: int, item: int):
	probe.ticket = ticket
	probe.calls.clear()
	var found := probe._roll_drop_item()
	check(found == item, "award %d wanted %d at %d" % [found, item, ticket])
	check(probe.calls == [WIDTH], "one shared roll")


func compare_team(probe: SealProbe, ids: Array):
	probe.sides[1] = ids.map(func(id): return {"id": id})
	party.take_key(party.IMPERIAL_SEAL)
	var plain := probe.preview_drops()
	party.receive_key(party.IMPERIAL_SEAL)
	var boosted := probe.preview_drops()
	check(not plain.seal_active and boosted.seal_active, "active only when held")
	check(boosted.by_slot.size() == ids.size(), "all drop slots")
	var total := 0.
	for i in ids.size():
		var old := plain.by_slot[i].items
		var current := boosted.by_slot[i].items
		check(old.keys() == current.keys(), "same item pool")
		for item in old:
			var rate: float = old[item] * 2.
			check(current[item] == rate, "exact double, slot %d item %d" % [i, item])
			award_at(probe, int((total + rate * .5) * WIDTH), item)
			total += rate
	check(boosted.late_rate == 2. * plain.late_rate, "each northern gear item")
	if boosted.late_rate:
		for item in Battle.LATE_GEAR:
			award_at(probe, int((total + plain.late_rate) * WIDTH), item)
			total += boosted.late_rate
	check(total <= 1., "disjoint intervals, at most one prize")
	award_at(probe, WIDTH - 1, 0)
	if total > 0. and total < 1.:
		award_at(probe, ceili(total * WIDTH), 0)


func check_probabilities():
	var probe := SealProbe.new()
	probe.start(party, 0, 0)
	probe.ended = "win"
	var regular: Array = probe.sides[1].map(func(u): return u.id)
	compare_team(probe, regular)
	var seed_before: int = party.rng.state
	var ticket := 21 * (WIDTH / 512)
	award_at(probe, ticket, 84)
	award_at(probe, ticket * 2 - 1, 84)
	check(probe.preview_drops().pick(42. / 512., true) != 84, "exclusive upper bound")
	# 未取得玉玺保留原卡判定顺序和随机数用量。
	party.take_key(party.IMPERIAL_SEAL)
	probe.ticket = 0
	probe.calls.clear()
	check(probe._roll_drop_item() == 84 and probe.calls == [256, 64], "unboosted two rolls")
	probe.ticket = 255
	probe.calls.clear()
	check(
		probe._roll_drop_item() == 0 and probe.calls.size() == 5 and probe.calls.count(256) == 5,
		"normal misses"
	)
	probe.fixed = -1
	party.state.chapter = 6
	party.state.flags.chapter_six = Six.Step.BEIFA
	var groups := 0
	for id in party.db.generals.size():
		if not party.db.generals[id].has("loot"):
			continue
		compare_team(probe, [id, 252, 151, id, 251])
		groups += 1
	compare_team(probe, [151])
	check(probe.preview_drops().late_rate == (0. if probe.jp_orders else 12. / 256.), "officer-led")
	compare_team(probe, [252])
	check(probe.preview_drops().late_rate == (0. if probe.jp_orders else 2. / 256.), "soldier-led")
	var saved_mode := probe.jp_orders
	probe.jp_orders = not saved_mode
	compare_team(probe, [151, 252, 252, 252, 252])
	probe.jp_orders = saved_mode
	party.state.flags.chapter_six = Six.Step.HANZHONG
	check(not probe.preview_drops().late_rate, "no early team prize")
	probe.fixed = 0
	probe.rules = probe.rules.duplicate(true)
	var key_id: int = party.officer(25).loot
	var tables: Array = party.db.rules.drops + [[84, 0, 0, 84, 0, 84], [0, 0, 0, 0, 0, 0]]
	for row in tables:
		probe.rules.drops[key_id] = row
		compare_team(probe, [25, 25, 25, 25, 25])
	check(party.rng.state == seed_before, "preview does not advance RNG")
	print("SEAL PROBABILITY groups=", groups, " tables=", tables.size(), " jp=", probe.jp_orders)


func check_awards():
	party.reset()
	party.receive_item(party.IMPERIAL_SEAL)
	for outcome in ["escape", "lose", "passage", "petition", "baima", "story", "timed", "duel", "win"]:
		var probe := SealProbe.new()
		probe.start(party, 0, 0)
		probe.ended = outcome if outcome in ["escape", "lose", "passage", "petition", "baima"] else "win"
		if outcome == "duel":
			probe.fixed = 50
		if outcome == "timed":
			probe.timed_exit = "pursuit"
		probe.ticket = 30 * (WIDTH / 512)
		probe.calls.clear()
		probe.finish(outcome == "story")
		probe.finish()
		check(probe.result.contains("获得") == (outcome == "win"), "award eligibility " + outcome)
		check(probe.calls.size() == (1 if outcome == "win" else 0), "no repeated roll " + outcome)
	check(party.bag(party.leader()).any(func(r): return r[0] == 84 and r[1] == 1), "one item in bag")
	check(party.state.key_items == [party.IMPERIAL_SEAL], "seal preserved")


func run():
	AudioServer.set_bus_mute(0, true)
	load_game()
	await process_frame
	ui.xuzhou()
	ui.change(ui.Mode.FIELD)
	party.reset()
	field.update_walk()
	check_probabilities()
	check_awards()
	for language in ["hans", "hant"]:
		field.chinese.select(language)
		var font: Font = field.chinese.pixel_font()
		for ch in field.chinese.display("传国玉玺本将掉落（玉玺×2）持有即生效，战利品掉落率变为原来的两倍"):
			check(font.has_char(ch.unicode_at(0)), language + " glyph " + ch)
	print("SEAL DROPS ", checks, " checks, ", failed, " failures")
	app.queue_free()
	await process_frame
	quit(int(failed > 0))
