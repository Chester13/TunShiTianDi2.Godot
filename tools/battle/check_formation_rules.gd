extends "res://tools/battle/check_item_rules.gd"
## 位置初值、变阵、命令、学习、倍率。期望值由日版 ROM 的独立 CPU 运行产生。
const Formation = preload("res://game/battle/formation_rules.gd")
var tested_frames := 0
var transitions := 0


func observed(v: Array):
	var side: int = v[0]
	b.playback.clear()
	b.playback.formation(side, v[1], v[2], false, 0)
	check(b.playback.ticks == v[3], "cast duration %s vs %s" % [v.slice(0, 4), b.playback.ticks])
	var j := 0
	var seq: Array = v[4]
	for tick in v[3] + 1:
		if j + 1 < seq.size() and seq[j + 1][0] <= tick + 1:
			j += 1
		for slot in 5:
			var x := b.playback.position(side, v[2], slot, tick)
			check(
				(240 - x if side else x) == seq[j][1][slot],
				"cast %d %d tick %d slot %d x %d" % [side, v[2], tick, slot, x]
			)
		tested_frames += 1


func coordinates(v: Array):
	var list: Array = v[4]
	for tick in list.size():
		for slot in 5:
			var x := Formation.position(v[1], v[2], v[3], slot, tick + 1)
			check(
				(240 - x if v[0] else x) == list[tick][slot],
				"move %s tick %d slot %d x %d" % [v.slice(0, 4), tick, slot, x]
			)
		transitions += 1
	for slot in 5:
		var end := Formation.position(v[1], v[2], v[3], slot, Formation.duration(v[1], v[2], v[3]))
		check(end == Formation.origin(v[2], slot), "did not arrive")


func arrangements(d: Dictionary):
	for v in d.real:
		observed(v)
	for v in d.movement:
		coordinates(v)
	for v in d.gates:
		b.buffs[v[0]] = {"form": 9, "gate": v[1]}
		check(b.gate_result({"side": v[0], "slot": v[2]}) == v[3], "gate " + str(v))
	for v in d.extra:
		b.buffs[v[0]] = {"form": v[1]}
		b.buffs[1 - v[0]] = {"form": v[2]}
		var u := {"side": v[0], "id": 70 if v[4] == 4 else 1, "weaponId": v[3]}
		check(b.hit_count(u) == v[5], "strikes " + str(v))
	for v in d.dodge:
		var enemy: Dictionary = {"form": v[1]}
		if v[2]:
			enemy[50] = true
		b.buffs[1 - v[0]] = enemy
		check(b.dodge_threshold(v[0]) == v[3], "avoid " + str(v))
	for v in d.critical:
		b.buffs[v[0]] = {"form": v[1]}
		b.buffs[1 - v[0]] = {"form": v[2]}
		var count := b.first_critical_rolls({"side": v[0], "speed": v[3], "weaponId": v[4]})
		check(count == v[5], "critical " + str(v) + " vs " + str(count))


func knowledge(d: Dictionary):
	for v in d.selection:
		b.buffs[0] = {"form": v[1]}
		b.buffs[1] = {"form": v[2]}
		b.near_water = bool(v[3])
		b.near_trees = bool(v[4])
		var permitted := b.eligible(v[0]) and b.enough_members(v[0], v[5])
		check(permitted == bool(v[6]), "selection " + str(v))
	for v in d.books:
		var battle := party.skills_for_school(v[0], false, v[1]).filter(
			func(k): return k <= 30 or k in b.jp.battleSkills
		)
		var field := party.skills_for_school(v[0], true, v[1])
		var outside := field.filter(func(k): return k < 21 or k > 30)
		var forms := field.filter(func(k): return k >= 21 and k <= 30)
		check(battle == v[2] + v[3] + v[4], "school %s vs %s" % [v, battle])
		check(outside == v[5], "field %s vs %s" % [v, outside])
		check(forms == v[3].filter(func(k): return k < 28), "field formations " + str(v))


func numbers(d: Dictionary):
	for v in d.speed:
		b.terrain = v[3]
		b.buffs[v[0]].form = v[1]
		var actual := b.initiative({"id": 1, "side": v[0], "slot": v[2], "speed": v[4]}, v[5])
		check(actual == v[6], "speed %s vs %d" % [v, actual])
	for v in d.damage:
		b.terrain = v[3]
		b.buffs[v[0]].form = v[1]
		b.buffs[1 - v[0]].form = v[2]
		var actual := b.formation_damage(v[6], v[0], v[4], v[5])
		check(actual == v[7], "damage %s vs %d" % [v, actual])


func cursors(cases: Array):
	setup()
	var teams := b.sides.duplicate()
	for v in cases:
		var side: int = v[0]
		var slots: Array = teams[side].filter(func(u): return v[1] & (1 << u.slot))
		b.sides[side] = slots
		b.buffs[side].form = v[3]
		for u in slots:
			u.hp = 100 if v[2] & (1 << u.slot) else 0
		for action in ["item", "spell"]:
			var selector: Dictionary = b.targets(
				side, action, (5 if side else 20) if action == "spell" else (0x58 if side else 0x62)
			)
			var candidates: Array = selector.units
			var group: bool = candidates.back().get("all", false)
			if group:
				candidates.pop_back()
			check(group == (action == "spell" and bool(v[6])), "entire side " + str(v))
			check(candidates[selector.start].slot == v[4], "initial " + str(v))
			var order := []
			for step in [1, -1]:
				for i in range(1, 6):
					var index := wrapi(selector.start + i * step, 0, candidates.size())
					order.append(candidates[index].slot)
			check(order == v[5], "cycle " + str([v, order]))
		if side == 0:
			check(not b.targets(0, "spell", 52).units.back().get("all", false), "revive one")
	b.sides = teams


func _initialize():
	party.db = Army.integers(preload("res://data/system.json").data.duplicate(true))
	b.jp_orders = true
	setup()
	var content = FileAccess.get_file_as_string("res://tools/fixtures/formations.json")
	if content.is_empty():
		printerr("Missing formation fixtures.")
		quit(1)
		return
	var cases: Dictionary = party.integers(JSON.parse_string(content))
	arrangements(cases)
	knowledge(cases)
	numbers(cases)
	cursors(cases.cursors)
	print(
		"JP FORMATIONS checks=",
		checks,
		" failures=",
		failed,
		" casts=",
		cases.real.size(),
		" cast_frames=",
		tested_frames,
		" paths=",
		cases.movement.size(),
		" steps=",
		transitions
	)
	quit(int(failed > 0))
