extends "res://tools/support/play_story.gd"
## 从第三章报捷后的正常进度走到新野。三战只下达普攻命令，不加血、不削敌。
## 以同等级、同装备、同种子分别抽样。另验前两战连续救援不补兵的结果。
const Rescue = preload("res://game/state/changban_party.gd")


func sample(group: int, start_hp: int, seed_value: int) -> Array:
	var b = f.fight
	army.set_troops(11, start_hp)
	if group == Rescue.BRIDGE:
		army.replenish(3)
	army.rng.seed = seed_value
	b.start(army, group, 0)
	var hp := 0
	for u in b.sides[1]:
		hp += int(u.max_hp)
	var rounds := 0
	while b.ended == "" and rounds < 100:
		b.turn()
		rounds += 1
		for n in 160:
			if not b.step():
				break
	var left := 0
	for u in b.sides[0]:
		if u.id == 11:
			left = int(u.hp)
	return [int(b.ended == "win"), rounds, hp, start_hp - left]


func run():
	launch()
	load_game(3)
	if not stop:
		reach_changban()
	if stop:
		quit(1)
		return
	var samples := opt_number("--samples=", 256)
	var strength: int = army.maximum(11)
	print("RESCUE LEVEL ", f.s.level, " ZHAO ", strength, " GEAR ", army.gear(11))
	var consecutive := 0
	for group in [Rescue.WEST, Rescue.EAST, Rescue.BRIDGE]:
		if group == Rescue.BRIDGE:
			Rescue.deploy(c, true)
		var totals := [0, 0, 0, 0]
		for i in samples:
			var row := sample(group, strength, 1700 + i)
			for k in totals.size():
				totals[k] += row[k]
			if group == Rescue.WEST and row[0]:
				consecutive += sample(Rescue.EAST, strength - row[3], 2700 + i)[0]
		print("RESCUE SAMPLE ", group, " ", Rescue.FOES[group].size(), " ", samples, " ", totals)
		check(totals[0] > 0 and totals[1] > 0 and totals[1] < samples * 100, "viable " + str(group))
	check(consecutive > 0, "both rescues without a rest")
	print("RESCUE CONSECUTIVE ", consecutive, "/", samples, " status=", "FAIL" if stop else "PASS")
	quit(int(stop))
