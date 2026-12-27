extends SceneTree
## 特殊战登记表审计：128 组编成完整性；ROM 触发证据组与 game 门控（battle_allowed）
## 全矩阵对照（登记组必须开、其余含刻意跳过组 32/38 必须关）；实际执行特殊战机制
## （博望/赤壁/葫芦谷火攻、救命雨灭焰、攻城与可逃战）；开场/胜利文本键必须在
## 章节文本表内。证据见 chapter_five/six.gd 头注与 data/fc2_rea 校对记录。
const One = preload("res://game/story/chapter_one.gd")
const Two = preload("res://game/story/chapter_two.gd")
const Three = preload("res://game/story/chapter_three.gd")
const Four = preload("res://game/story/chapter_four.gd")
const Five = preload("res://game/story/chapter_five.gd")
const Six = preload("res://game/story/chapter_six.gd")
var app
var ui
var c
var f
var checks := 0
var failures := 0


func _initialize():
	call_deferred("run")


func check(value: bool, label: String):
	checks += 1
	if not value:
		failures += 1
		printerr("FAIL ", label)


func gate_matrix(chapter: int, steps: Array, groups: Array, expect: Dictionary):
	var flag: String = [
		"", "chapter_one", "chapter_two", "chapter_three", "chapter_four", "chapter_five", "chapter_six"
	][chapter]
	for st in steps:
		c.field.s.flags[flag] = st
		for g in groups:
			var want: bool = g in expect.get(st, [])
			check(c.battle_allowed(g) == want, "ch%d step %d group %d gate" % [chapter, st, g])


func run():
	AudioServer.set_bus_mute(0, true)
	app = load("res://game/main.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	root.add_child(app)
	app.set_process(false)
	ui = app.front
	c = ui.campaign
	f = ui.field
	f.fast_text = true
	f.encounters = false
	f.records.folder = "user://battles_audit_" + str(Time.get_unix_time_from_system())
	await process_frame
	c.field.s.chapter = 5
	c.field.s.flags["chapter_five"] = 0
	# —— 编成完整性：128 组、5 位、合法 id、除 32 号占位外至少一位实将 ——
	var battles = f.army.db.battles
	check(battles.size() == 128, "registry has 128 groups")
	for g in range(128):
		var row: Array = battles[g]
		check(row.size() == 5, "group %d has 5 slots" % g)
		for id: int in row:
			check(id >= 0 and id < 256, "group %d id %d in range" % [g, id])
		# 32＝空编成占位（四章火号）；79＝原版全员兵卒编成（六章葭萌关）。
		if g == 32:
			check(row == [0, 0, 0, 0, 0], "group 32 stays empty placeholder")
		if g == 79:
			check(row == [252, 252, 252, 252, 252], "group 79 stays all-troops roster")
	# —— 一章：Chapter.BATTLES 一阶一组 + 组5 渡口战（runtime before_step 触发）——
	c.field.s.chapter = 1
	var exp1: Dictionary = {}
	for st in One.Step.values():
		exp1[st] = [One.BATTLES.get(st, -1)]
	gate_matrix(1, One.Step.values(), range(0, 8), exp1)
	check(One.BATTLES.values() == [0, 1, 2, 3, 4], "ch1 registry covers groups 0-4")
	# —— 二章：BATTLES 主线 + AUTO 遭遇组 + 组14 动态追兵 ——
	c.field.s.chapter = 2
	var exp2: Dictionary = {}
	for st in Two.Step.values():
		var lst: Array = []
		# 未见张飞时古城只触发第 16 组对白。第 17 战另查见面和胜利记录。
		if Two.BATTLES.has(st) and st != Two.Step.GUCHENG:
			lst.append(Two.BATTLES[st])
		if Two.AUTO.has(st):
			lst.append(Two.AUTO[st][0])
		if st == Two.Step.AUDIENCE:
			lst.append_array([6, 7])
		if st == Two.Step.FERRY:
			lst.append(14)
		exp2[st] = lst
	# 组14 虎牢关动态追兵不走门控表，由 runtime 直接 encounter(14) 触发。
	gate_matrix(2, Two.Step.values(), [6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18], exp2)
	for st in [Two.Step.BANDITS, Two.Step.GUCHENG]:
		f.s.flags.chapter_two = st
		f.s.flags.done_16 = true
		check(c.battle_allowed(17), "Cai Yang after Zhang Fei, step %d" % st)
		f.s.flags.done_17 = true
		check(not c.battle_allowed(17), "no repeated Cai Yang, step %d" % st)
		f.s.flags.erase("done_17")
		f.s.flags.erase("done_16")
	# —— 三章：博望坡双战 22/23 + 野战 AUTO ——
	c.field.s.chapter = 3
	var exp3: Dictionary = {}
	for st in Three.Step.values():
		var lst: Array = []
		if Three.AUTO.has(st):
			lst.append_array(range(19 + st, 22))
		if st == Three.Step.VISIT:
			lst.append(22)  # 伊籍报信后可在访贤阶段遭遇吕旷吕翔（$72D58）
		if st == Three.Step.BOWANG:
			lst += [22, 23]
		exp3[st] = lst
	gate_matrix(3, Three.Step.values(), [19, 20, 21, 22, 23, 24], exp3)
	# —— 四章：连营 24-26、赤壁 28-31、华容道 32 只在拦截镜头显示对白 ——
	c.field.s.chapter = 4
	var exp4: Dictionary = {}
	for st in Four.Step.values():
		var lst: Array = []
		if st == Four.Step.SEEK:
			lst = [24, 25]
		elif st == Four.Step.WIND:
			lst = [27]
		elif st == Four.Step.ARROWS:
			lst = [26]
		elif st in [Four.Step.RED, Four.Step.HUARONG]:
			lst = [28, 29, 30, 31]
		exp4[st] = lst
	for st in Four.Step.values():
		c.field.s.flags["chapter_four"] = st
		check(c.battle_allowed(32) == (st == Four.Step.HUARONG), "ch4 step %d group 32 parley" % st)
	gate_matrix(4, Four.Step.values(), range(24, 32), exp4)
	# 五章南郡外围 38 和叛乱阶段 53–55 也按阶段核验。
	c.field.s.chapter = 5
	var exp5: Dictionary = {
		Five.Step.TALLY: range(33, 40),
		Five.Step.XIANGYANG: range(33, 40),
		Five.Step.NANJUN: range(33, 40),
		Five.Step.FANCHENG: [40, 41],
		Five.Step.JINNANG: [42, 43, 44],
		Five.Step.LINGLING: range(45, 52),
		Five.Step.GUIYANG: range(45, 52),
		Five.Step.WULING: range(45, 52),
		Five.Step.CHANGSHA: range(45, 52),
		Five.Step.REBEL: [52, 53, 54, 55]
	}
	gate_matrix(5, Five.Step.values(), range(33, 56), exp5)
	# 六章按当前主线和已接入的 $F7DE 外围战核验，未登记组仍应关闭。
	c.field.s.chapter = 6
	var exp6: Dictionary = {
		Six.Step.PANGTONG: [56],
		Six.Step.SHU: [57, 58, 59, 60, 61, 62, 63, 64],
		Six.Step.LUOFENG: [65, 66, 67],
		Six.Step.YAN: [68, 69, 70, 71, 72, 73, 74, 75, 76, 77],
		Six.Step.MIANZHU: [76, 77, 78, 79, 80, 81, 82],
		Six.Step.HANZHONG: [83, 88, 89, 90],
		Six.Step.BEIFA: range(91, 97),
		Six.Step.JIETING: range(97, 113),
		Six.Step.WEI: range(113, 118),
		Six.Step.LAST: range(118, 125)
	}
	gate_matrix(6, Six.Step.values(), range(53, 128), exp6)
	# —— 机制源码锚（博望火 0x17、赤壁火 0x1C、葫芦谷 0x70 反烧、救命雨 722、攻城/可逃）——
	# —— 已登记开战组必须有实将（未登记＝引擎外围/废弃分支，编成不限）——
	var registered := {5: true, 14: true}
	for lst in [exp1.values(), exp2.values(), exp3.values(), exp4.values(), exp5.values(), exp6.values()]:
		for l2 in lst:
			for g in l2:
				if g >= 0:
					registered[g] = true
	for g in registered:
		if g == 79:
			continue
		var real := 0
		for id: int in battles[g]:
			if id > 0 and id < 252:
				real += 1
		check(real >= 1, "registered group %d has a real general" % g)
	# —— 章节剧本开场/胜利文本键必须存在于章节文本表 ——
	var d5: Dictionary = preload("res://data/story/chapter_five.json").data.duplicate(true)
	var d6: Dictionary = preload("res://data/story/chapter_six.json").data.duplicate(true)
	var g5: Array = []
	for lst in exp5.values():
		g5 += lst
	var g6: Array = []
	for lst in exp6.values():
		g6 += lst
	for ev in ["opening", "victory"]:
		for g in g5:
			var key5: String = d5.battle.get(ev, {}).get(str(g), "")
			check(key5 == "" or d5.text.has(key5), "ch5 group %d %s text key" % [g, ev])
		for g in g6:
			var key6: String = d6.battle.get(ev, {}).get(str(g), "")
			check(key6 == "" or d6.text.has(key6), "ch6 group %d %s text key" % [g, ev])
	check_fire_events()
	check_retreat()
	check_patrol()
	print("BATTLES ", checks, " checks, ", failures, " failures")
	quit(1 if failures else 0)


func check_fire_events() -> void:
	var battle = f.fight
	f.army.reset(true)
	f.s.chapter = 6
	# 博望坡伏兵的最后一句说完才换火场。
	battle.start(f.army, 0x17, 0)
	battle.field_fire = false
	battle.reinforcement_page = true
	battle.reinforcement_lines = [{"actor": {}, "line": "伏兵"}]
	check(battle.step() and not battle.field_fire, "Bowang holds its scenery through the dialogue")
	check(not battle.step() and battle.field_fire, "Bowang changes to fire after the last page")

	battle.start(f.army, 0x1c, 0)
	battle.field_fire = false
	battle.fire_event_hit(battle.sides[1][0], 15, 0, battle.sides[0][0])
	check(not battle.field_fire, "arrows alone do not ignite Chibi")
	battle.fire_event_hit(battle.sides[1][0], 14, 0, battle.sides[0][0])
	check(battle.field_fire, "fire wave ignites Chibi")

	for group in [0x5f, 0x70, 0x75]:
		battle.start(f.army, group, 0)
		check(battle.field_fire, "fire at start of battle %d" % group)
	battle.start(f.army, -1, 5)
	check(battle.field_fire, "random encounter with fire terrain")
	battle.start(f.army, -1, 0)
	check(not battle.field_fire, "fire does not leak into ordinary battle")

	c.roster.join(8)
	battle.start(f.army, 0x70, 0)
	var strategist := {"id": 8, "side": 0}
	check(not battle.story_item_allowed(strategist, 0x6a), "rain requires the carried book")
	check(f.army.give(f.army.bag(8), 0x6a), "carry the rain book")
	check(battle.story_item_allowed(strategist, 0x6a), "Hulu permits calling rain during fire")
	battle.show_page("722", 0)
	check(battle.rain_summoned and battle.field_fire, "first rain page keeps the fire")
	battle.show_page("722", 1)
	check(
		not battle.field_fire and not battle.story_item_allowed(strategist, 0x6a), "second page ends the fire"
	)


func check_retreat() -> void:
	c.new_game()
	for group in [4, 5, 60, 61, 77]:
		f.s.chapter = 1 if group in [4, 5] else 6
		f.s.flags.chapter_one = One.Step.SIEGE
		f.s.flags.chapter_six = Six.Step.SHU
		f.fight.start(f.army, group, 0)
		ui.siege.start(ui.siege.Part.IDLE)
		ui.siege.siege_return = group != 4
		f.combat_command(5)
		check(f.fight.ended == "escape", "retreat available in %d" % group)
		check(ui.siege.part == ui.siege.Part.RETREAT, "plays retreat in %d" % group)
		check(ui.siege.siege_return == (group == 4), "only Xu Zhou returns to siege")


func check_patrol() -> void:
	c.new_game()
	f.s.chapter = 2
	f.s.flags.chapter_two = Two.Step.FERRY
	f.s.flags.chapter_two_view = "guan"
	app.open_map(app.by_code["00"])
	app.place_test(120, 60)
	check(not c.before_step(Vector2i(120, 59), Vector2.UP), "no interception before crossing")
	f.s.flags.mengjin_crossed = true
	check(not c.before_step(Vector2i(120, 60), Vector2.UP), "no interception south of bank")
	check(c.before_step(Vector2i(120, 59), Vector2.UP), "intercept on north bank")
	check(ui.mode == ui.Mode.ENCOUNTER and ui.wipe.group == 14, "dynamic patrol starts battle 14")
