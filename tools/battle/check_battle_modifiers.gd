extends SceneTree
## 日版 Rev 1。同一场战斗从战前改值到出手，再核对实际扣兵和部将页。
const Army = preload("res://game/state/army.gd")
const Battle = preload("res://game/battle/battle.gd")
const Paint = preload("res://game/ui/field_paint.gd")

class FixedBattle extends Battle:
	var roll := 0

	func rand(n: int) -> int:
		return roll if n == 256 else 0


var army := Army.new()
var b := FixedBattle.new()
var paint := Paint.new()
var checks := 0
var failures := 0


func expect(actual, expected, label: String):
	checks += 1
	if actual != expected:
		failures += 1
		printerr("FAIL ", label, " expected ", expected, " got ", actual)


func fighter(side: int, slot: int) -> Dictionary:
	return {
		"id": 8 if side == 0 else 135, "slot": slot, "side": side, "title": "武将",
		"speed": 155, "weaponId": 0, "crit": 0, "strength": 240, "ap": 180, "ac": 138,
		"iq": 255 if side == 0 else 1, "hp": 7600, "max_hp": 7600, "status": {}, "guard": false
	}


func red_cliffs():
	# $968C 写入 $668F。$9DF9 再读取这格速度，首击命中后按 256 个取值判会心。
	var u := fighter(0, 0)
	for group in [27, 28, 29]:
		b.fixed = group
		for form in [0, 7]:
			b.buffs = [{"form": form}, {"form": 0}]
			var expected := (32 if group == 28 else 20) * (2 if form else 1)
			var hits := 0
			for i in 256:
				b.roll = i
				u.crit = 0
				b._roll_critical(u)
				hits += int(u.crit > 0)
			u.crit = 0
			expect(hits, expected, "first critical %d/%d" % [group, form])
			expect(paint.critical_rate(8, u), expected / 256., "critical preview %d/%d" % [group, form])
			expect(paint.detail_values(u, 10, true)[2], 255 if group == 28 else 155, "speed preview")
			expect(u.speed, 155, "permanent speed")
	b.roll = 0


func siege():
	# $A5EF 用战号查城防。固定普通攻击浮动 14，原卡第 26 战可破防，第 123 战免疫。
	var a := fighter(0, 1)
	var front := fighter(1, 0)
	var v := fighter(1, 2)
	b.sides = [[a], [front, v]]
	b.terrain = 6
	army.state.level = 43
	for group in [26, 123]:
		b.fixed = group
		var protected_hit := 3404 if group == 26 else 1356
		for spell in [41, 42]:
			b.buffs = [{"form": 0}, {"form": 0}]
			v.status.clear()
			v.guard = false
			var hint: String = paint.combat_spell_hint(spell, a)
			expect(hint == "此战该计策无效", group == 123, "battle immunity")
			expect(b.physical(a, v, 14, 0), protected_hit, "siege")
			v.guard = true
			expect(b.physical(a, v, 14, 0), protected_hit / 2, "guard")
			v.guard = false
			army.state.spent = 0
			b.magic(a, v if spell == 41 else {}, spell, false, true)
			expect(b.spell_success, group == 26, "cast %d/%d" % [group, spell])
			expect(b.physical(a, v, 14, 0), 6810 if group == 26 else protected_hit, "target")
			var all_open: bool = group == 26 and spell == 42
			expect(paint.combat_spell_hint(42, a) == "敌军已失去城防", all_open, "feint hint")
			expect(b.physical(a, front, 14, 0), 6810 if all_open else protected_hit, "other slot")
			b.magic(front, a, 34, true)
			expect(b.physical(a, v, 14, 0), protected_hit, "restore siege")
	b.fixed = -1
	expect(paint.combat_spell_hint(42, a), "敌军没有城防", "field")
	b.fixed = 41
	expect(paint.combat_spell_hint(1, a), "此战该计策无效", "attack restriction")
	for spell in [16, 21, 30]:
		expect(paint.combat_spell_hint(spell, a), paint.spell_hint(spell, a), "unaffected command")
	expect(paint.combat_spell_hint(52, a), "复活回兵400，本回合免受攻击", "battle revival spell")
	expect(paint._combat_item_hint(0x62), paint.combat_spell_hint(52, a), "battle revival item")
	expect(paint.spell_hint(52, a), "复活一位武将，恢复 400 兵力", "field revival has no protection")


func details():
	var a := fighter(0, 0)
	var v := fighter(1, 1)
	b.fixed = 40
	expect(paint.detail_values(a, 0, true).slice(3, 5), [255, 255], "allied first slot")
	expect(paint.detail_values(v, 0, true).slice(3, 5), [180, 0], "defender second slot")
	expect(paint.detail_values(a, 0, false).slice(3, 5), [180, 138], "equipment outside battle")
	b.fixed = 44
	expect(paint.detail_values(a, 0, true)[4], 200, "temporary defense")
	b.fixed = 14
	expect(paint.detail_values(v, 0, true)[3], 10, "temporary attack")
	expect([a.ap, a.ac, v.ap, v.ac], [180, 138, 180, 138], "unchanged equipment")


func _initialize():
	army.setup()
	army.reset()
	b.army = army
	b.rules = army.db.rules
	paint.ui = {"combat": true, "fight": b, "Battle": Battle}
	paint.army = army
	red_cliffs()
	siege()
	details()
	print("BATTLE MODIFIERS checks=", checks, " failures=", failures)
	quit(int(failures > 0))
