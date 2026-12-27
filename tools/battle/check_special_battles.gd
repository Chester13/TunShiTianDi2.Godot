extends SceneTree
## 逐个战号核对日版和中文版的特殊战斗分支。
## 日版 Rev 1 是移植规则。中文卡不同的会心、免疫单列，不取两者并集。
const Army = preload("res://game/state/army.gd")
const Battle = preload("res://game/battle/battle.gd")
const Dialogue = preload("res://game/battle/battle_dialogue.gd")
const SAMPLES = "res://tools/fixtures/special-battles.json"


class FixedRoll:
	extends Battle
	var roll := 0
	var enemies := false

	func rand(n: int) -> int:
		return roll % n

	# 枚举撤退比较的全部取值。实战中的追击和落点由街亭分支回放检查。
	func turn(enemy_only := false):
		enemies = enemy_only


var army := Army.new()
var b := FixedRoll.new()
var checks := 0
var failed := 0
var label := ""


func same(key: String, got, want):
	checks += 1
	if got != want:
		failed += 1
		if failed < 20:
			print("FAIL ", label, " ", key, " actual=", str(got).left(90), " expected=", str(want).left(90))


func prepare(group: int):
	army.reset()
	army.state.chapter = 2 if group <= 18 else 6
	army.state.level = 50
	army.state.advisor = 0
	army.state.tp = 240
	army.state.order = [8, 67, 11, 3, 12, 2, 9]
	for id in army.state.order:
		army.state.members[str(id)] = {"hp": 4000, "wear": [], "bag": []}
	b.start(army, 58, 0)
	b.fixed = group
	b.terrain = 0


func withdrawals(turn: int, bonus: bool, row: int, expected: Array):
	b.round_no = turn + 1
	b.initiative_bonus = bonus
	for draw in 32:
		b.roll = draw
		b.ended = ""
		b.enemies = false
		b.jieting_steps = 0
		var allowed: bool = draw < expected[0]
		same("撤退", b.escape(row), allowed)
		same("返回纵坐标", b.jieting_steps, expected[1])
		same("单方追击", b.enemies, not allowed)
		same("战果", b.ended, "escape" if allowed else "")


func compare(data: Dictionary):
	var actual := {}
	for v in data.samples:
		var g: int = v[0]
		label = "战号 %d 队首 %d" % [g, v[1]]
		prepare(g)
		b.sides[1][0].id = v[1]
		if g >= 0:
			actual[g] = true
			same("编组", army.db.battles[g][0], v[1])
		for draw in 64:
			same("先手", b.opening(draw), v[2][draw])
		withdrawals(0, false, 0, v[3][0])
		withdrawals(1, false, 0, v[3][1])
		withdrawals(0, true, 0, v[3][2])
		if g in [101, 102, 103, 104, 105]:
			for row in 15:
				withdrawals(0, false, row + 75, data.street[row])
			b.jieting_steps = 0
			b.roll = 31
			b.initiative_bonus = false
			same("首次失败", b.escape(86), false)
			same("再次成功", b.escape(86), true)
			same("两次合计", b.jieting_steps, 2)
		for spell in [1, 5, 11, 15, 35, 36, 37, 38, 39, 40, 41, 42, 43]:
			var blocked: bool = (
				v[4][0] != 0 or (v[4][1] and spell in [38, 39, 41, 42]) or (spell == 43 and g >= 0)
			)
			same("策略限制 %d" % spell, b.hit_threshold(spell, 255, 30, 0, 0) == 0, blocked)
		var crit: Array = data.crit.get(str(g), data.crit["-1"])
		var damage: Array = data.damage.get(str(g), data.damage["-1"])
		for side in 2:
			for id in 256:
				if crit[side][id] != -1:
					same("强制会心", b.forced_critical(id, side), crit[side][id] == 1)
			for turn in 3:
				b.round_no = turn + 1
				same("伤害写回", b.final_loss(side, 0x103ff), damage[side * 3 + turn])
		var stats: Array = data.overrides.get(str(g), data.overrides["-1"])
		if g >= 0 and army.db.battles[g][0] != 0:
			b.start(army, g, 0)
			same("地形", b.terrain, army.db.rules.flags[g] & 31)
			same(
				"阵容", b.sides[1].map(func(u): return u.id), army.db.battles[g].filter(func(i): return i != 0)
			)
			for u in b.sides[1]:
				same("敌军谋略", u.sp, 0 if not stats[3][u.slot * 2] else u.enemyTP)
				var index: int = 7 + u.slot
				u.ap = 181 + index
				u.ac = 151 + index
				same("敌军攻击", b.combat_attack(u), stats[0][index])
				same("敌军防御", b.combat_defense(u), stats[1][index])
			for u in b.sides[0]:
				# 区分 $6610 战位与人物实体槽。关羽决斗借用第 5 槽，追击战只有赵云或张飞。
				var index: int = u.slot
				if g == 30:
					index = 3
				if g == 31:
					index = 4
				if g == 48:
					index = int(u.id == 67)
				u.ap = 181 + index
				u.ac = 151 + index
				same("我军攻击", b.combat_attack(u), stats[0][index])
				same("我军防御", b.combat_defense(u), stats[1][index])
		for t in 7:
			var end: Array = data.rounds.get(str(g), {}).get(str(t), [[], 0, false])
			same("轮末对白 %d" % t, Dialogue.round_keys(g, t), end[0])
	same("固定战号", actual.size(), 128)


func boundaries(data: Dictionary):
	# 强制让两侧的保护都在这一轮消失。赵云和张飞直接离场，其他人在提示后再收兵。
	for group in [14, 15, 29, 30, 31, 50]:
		label = "收兵 %d" % group
		prepare(group)
		b.roll = 7
		b.round_no = 1 if group in [29, 30] else 2
		b.buffs[0][32] = 1
		b.buffs[1][33] = 1
		var before: bool = data.before.get(str(group), {}).has(str(b.round_no - 1))
		same("产生事件", b.step(), true)
		same("失效页顺序", b.showing_expiry, not before)
		same("我军保护", b.buffs[0].has(32), before)
		same("敌军保护", b.buffs[1].has(33), before)
		if not before:
			same("对白不得提早", b.timed_exit, "")
			same("失效后收兵", b.step(), true)
		same("定时退场", b.timed_exit, {14: "passage", 15: "petition", 50: "recall"}.get(group, "pursuit"))
		same("不会重复", b.step(), false)
		prepare(group)
		b.ended = "win"
		same("全歼不触发收兵", b.step(), false)
		same("不改早胜", b.timed_exit, "")
	prepare(48)
	b.roll = 255
	var target: Dictionary = b.sides[0][0]
	var hp: int = target.hp
	b.strike(b.sides[1][0], target)
	same("赵范伏兵必失手", target.hp, hp)
	prepare(50)
	army.state.members["2"].hp = 0
	b.start(army, 50, 0)
	same("关羽暂借兵力", [b.sides[0][0].hp, b.sides[0][0].max_hp], [100, 100])
	b.round_no = 2
	b.step()
	b.finish()
	same("关羽原零兵复归", army.member(2).hp, 1)


func _initialize():
	army.db = Army.integers(preload("res://data/system.json").data.duplicate(true))
	if not FileAccess.file_exists(SAMPLES):
		printerr("缺少特殊战斗样本")
		quit(1)
		return
	var cards: Dictionary = Army.integers(JSON.parse_string(FileAccess.get_file_as_string(SAMPLES)))
	same("两卡各行撤退", cards.jp.street, cards.zh.street)
	same("两卡轮末", cards.jp.rounds, cards.zh.rounds)
	same("两卡收兵", cards.jp.before, cards.zh.before)
	same("两卡强制伤害", cards.jp.damage, cards.zh.damage)
	compare(cards.jp)
	boundaries(cards.jp)
	print("SPECIAL BATTLES checks=", checks, " failures=", failed)
	quit(int(failed > 0))
