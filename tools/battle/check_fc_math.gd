extends SceneTree
const Party = preload("res://game/state/army.gd")
var party := Party.new()
var battle := preload("res://game/battle/battle.gd").new()


func _initialize():
	party.setup()
	battle.army = party
	battle.rules = party.db.rules
	var path: String = (
		OS.get_cmdline_user_args()[0]
		if OS.get_cmdline_user_args().size()
		else "res://tools/fixtures/formulas.json"
	)
	var data = party.integers(JSON.parse_string(FileAccess.get_file_as_string(path)))
	var errors := 0
	for c in data.damage:
		var a: Array = c[0]
		var u := {"side": a[0], "ap": a[2], "strength": a[3], "hp": a[4], "slot": a[9]}
		var v := {"side": 1 - a[0], "ac": a[5], "guard": a[6], "slot": a[10]}
		party.state.level = a[1]
		battle.buffs[a[0]] = {"form": a[7]}
		battle.buffs[1 - a[0]] = {"form": a[8]}
		battle.terrain = a[11]
		battle.fixed = a[14] if a.size() > 14 else -1
		battle.round_no = a[15] if a.size() > 15 else 1
		if a.size() > 16 and a[16]:
			battle.buffs[0][42] = true
		# 两版数值样本已将攻防写入 $66B1 / $66BD，直接进入伤害段，不重复套战役修正。
		var hit := battle.physical_work(u, v, a[12], a[13], u.ap, v.ac)
		if hit != c[1]:
			if errors < 5:
				print("Damage ", a, " actual ", hit, " FC ", c[1])
			errors += 1
	print("Damage ", data.damage.size(), " errors ", errors)
	var before := errors
	for c in data.rewards:
		var a: Array = c[0]
		battle.fixed = a[1]
		party.state.chapter = a[0]
		battle.sides[1].clear()
		for f in a[2]:
			battle.sides[1].append({"id": f[0], "max_hp": f[1], "strength": f[2], "iq": f[3]})
		var grant := battle.rewards()
		if grant != c[1]:
			if errors - before < 5:
				print("Grant ", a, " actual ", grant, " FC ", c[1])
			errors += 1
	print("Reward ", data.rewards.size(), " errors ", errors - before)
	for c in data.heal:
		var a: Array = c[0]
		if battle.mul(party.spell(a[0]).power, maxi(a[1], a[2])) != c[1]:
			errors += 1
	before = errors
	battle.fixed = -1
	for c in data.speed:
		var a: Array = c[0]
		battle.buffs[a[0]].form = a[1]
		battle.terrain = a[3]
		var speed := battle.initiative({"side": a[0], "speed": a[4], "slot": a[2]}, a[5])
		if speed != c[1]:
			if errors - before < 3:
				print("Speed ", a, " actual ", speed, " FC ", c[1])
			errors += 1
	for c in data.spell:
		var a: Array = c[0]
		var loss := battle.tactical_damage(
			a[0],
			a[1],
			a[2],
			a[3],
			a[4],
			a[5] if a.size() > 5 else 1,
			bool(a[6]) if a.size() > 6 else false,
			a[7] if a.size() > 7 else 0
		)
		if loss != c[1]:
			if errors - before < 4:
				print("Tactic ", a, " actual ", loss, " FC ", c[1])
			errors += 1
	before = errors
	for c in data.get("hit", []):
		var a: Array = c[0]
		battle.fixed = a[5]
		battle.terrain = a[6]
		var rate: int = battle.hit_threshold(a[0], a[1], a[2], a[3], a[4])
		var ok := battle.hit_result(a[0], rate, a[1], a[7], a[8], a[9], a[10])
		if ok != c[1]:
			if errors - before < 5:
				print("Hit ", a, " actual ", ok, " FC ", c[1])
			errors += 1
	print(
		"FC2 MATH checks=",
		(
			data.get("hit", []).size()
			+ data.damage.size()
			+ data.rewards.size()
			+ data.heal.size()
			+ data.speed.size()
			+ data.spell.size()
		),
		" errors=",
		errors
	)
	quit(int(errors > 0))
