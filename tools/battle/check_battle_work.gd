extends SceneTree
## 对照原版 $9669 的战斗工作区初值。
const Army = preload("res://game/state/army.gd")
var party := Army.new()
var battle := preload("res://game/battle/battle.gd").new()
var errors := 0
var count := 0
var group := -1
var loaded := {}
var pairs := 0
var units := 0


func compare(value, expected, what):
	count += 1
	if value == expected:
		return
	errors += 1
	if errors <= 12:
		printerr("FAIL ", group, " ", what, " expected ", expected, " actual ", value)


func _initialize():
	party.setup()
	var path := "res://tools/fixtures/battle-work.json"
	var rows = (
		JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	)
	if not rows is Array or rows.is_empty():
		printerr("FAIL 无法读取战斗工作区样本")
		quit(1)
		return
	var cases = party.integers(rows)
	for row in cases:
		group = row[0]
		if not loaded.has(group):
			setup_battle(row)
			loaded[group] = true
		var fighters := [[], []]
		battle.terrain = row[1]
		for input in row[2]:
			var side: int = input[0]
			var slot: int = input[1]
			var u: Dictionary = {
				"side": side,
				"slot": slot,
				"id": input[3],
				"ap": input[4],
				"ac": input[5],
				"speed": input[6],
				"status": {}
			}
			fighters[side].append(u)
			var result: Array = input[7]
			var speed: Array = input[8]
			compare(battle.combat_attack(u), result[0], ["attack", side, slot])
			compare(battle.combat_defense(u), result[1], ["defense", side, slot])
			compare(battle.combat_speed(u), result[2], ["speed", side, slot])
			battle.buffs[side].form = speed[0]
			compare(battle.initiative(u, speed[1]), speed[2], ["initiative", side, slot])
			if side:
				var enemy: Dictionary = battle.sides[side][slot]
				compare(enemy.sp, enemy.enemyTP if result[3] else 0, ["TP", slot])
			units += 1
		for test in row[3]:
			var a: Array = test[2]
			var u: Dictionary = fighters[a[0]][a[9]]
			var v: Dictionary = fighters[1 - a[0]][a[10]]
			u.strength = a[3]
			u.hp = a[4]
			v.guard = bool(a[6])
			party.state.level = a[1]
			battle.buffs[a[0]].form = a[7]
			battle.buffs[1 - a[0]].form = a[8]
			var hit := battle.physical(u, v, a[12], a[13])
			compare(hit, test[3], ["damage", a])
			pairs += 1
		for input in row[2]:
			var u: Dictionary = fighters[input[0]][input[1]]
			compare([u.ap, u.ac, u.speed], input.slice(4, 7), ["base", u.id])
	compare(loaded.size(), 128, "registry")
	print(
		"BATTLE WORK groups=",
		loaded.size(),
		" cases=",
		cases.size(),
		" fighters=",
		units,
		" damage=",
		pairs,
		" checks=",
		count,
		" errors=",
		errors
	)
	quit(int(errors > 0))


func setup_battle(row: Array):
	party.reset()
	party.state.chapter = (
		1
		if group < 5
		else 2 if group < 18 else 3 if group < 24 else 4 if group < 33 else 5 if group < 56 else 6
	)
	var roster = preload("res://game/state/party_roster.gd").new(party)
	var ids: Array = []
	for input in row[2]:
		if input[0] == 0:
			var id: int = input[3]
			roster.join(id)
			ids.append(id)
	roster.arrange(ids, false)
	var before: Dictionary = party.state.members.duplicate(true)
	battle.start(party, group, 0)
	compare(battle.terrain, row[1], "terrain")
	var snapshot = battle.sides.duplicate(true)
	for side in 2:
		for u in battle.sides[side]:
			if side == 1:
				compare(u.gear, Army.EnemyGear.slots(u.id, party.state.chapter), ["gear", u.id])
			battle.combat_attack(u)
			battle.combat_defense(u)
			battle.initiative(u, 0)
	compare(battle.sides, snapshot, "combat must not rewrite equipment")
	compare(party.state.members, before, "roster and gear")
