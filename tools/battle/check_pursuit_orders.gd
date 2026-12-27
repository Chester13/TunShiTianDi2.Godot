extends "res://tools/battle/check_special_results.gd"
## 从两张卡的撤退按键结果取出全部追击战。给定一支测试队，从已经能下令的回合
## 按撤退，走到下一次指令或战斗结束。开场偷袭和剧情实走分别见另两组检查。
var pursuit_count := 0
var blocked_count := 0
var followed := 0
var returned := 0
var finishes := {}
var fire_cases := []
var compared := 0


func fc_round(g: int) -> Dictionary:
	var records := []
	for prefix in ["jp/", ""]:
		var path: String = LOGS + prefix + "pursuit-orders/%d.json" % g
		if not FileAccess.file_exists(path):
			check(false, "未找到追击开场记录 " + path)
			return {}
		var row: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		check(row.g == g and row.acted and row.why == "pursuit", "原卡实际追击 %d" % g)
		var targets := []
		for event in row.events:
			if event[0] == "fire":
				var side := int(event[3]) / 5
				if side not in targets:
					targets.append(side)
		records.append({"turn": int(row.turn), "fire": targets, "after": row.afterPursuit})
	check(records[0] == records[1], "两卡追击后的出口和受火方 %d" % g)
	return records[0]


func setup_group(g: int, completed: int):
	party.reset()
	var s = party.state
	s.chapter = [5, 18, 23, 32, 55, 127].find_custom(func(n): return g <= n) + 1
	s.level = 90
	s.advisor = 0
	s.order = [8, 2, 15, 3, 11]
	for id in s.order + [9, 12, 67, 57, 58, 59, 61]:
		s.members[str(id)] = {"hp": 7200, "bag": [], "wear": []}
	if g == 17:
		s.flags.chapter_two_view = "guan"
		s.flags.done_16 = true
	var flag := Progress.stage_key(s.chapter)
	s.flags[flag] = STAGES.get(g, 0)
	# 依据工程现有分支为每个战号选取有效的剧情阶段，尤其是轮末由对白接管的战斗。
	for stage in 24:
		if ui.campaign.battle_allowed(g):
			break
		s.flags[flag] = stage
	check(ui.campaign.battle_allowed(g), "有效剧情阶段 %d" % g)
	ui.siege.start(ui.siege.Part.IDLE)
	field.start(false, true)
	b.start(party, g, 0)
	ui.battlefield.present(app, ui.battlefield.scene_for(app.maps[app.index], b))
	# 敌军偷袭和吕布强制总攻后，从原卡首次出现指令的轮次测。开局过程另测。
	b.round_no = completed + 1
	field.battle_root()
	check(field.current.id == "battle" and b.ended == "", "指令就绪 %d" % g)


func check_blocked(g: int):
	var before = [party.rng.state, b.round_no, party.state.spent, b.live(0)[0].hp]
	for n in 3:
		choose(5)
		check(field.current.id == "battle" and b.queue.is_empty() and not b.ended, "单挑反复按撤退 %d" % g)
	check(before == [party.rng.state, b.round_no, party.state.spent, b.live(0)[0].hp], "禁退不走回合 %d" % g)
	choose(0)
	check(field.current.id == "target", "禁退后仍可攻击 %d" % g)
	choose(0)
	check(field.current.id == "play" and b.queue.any(func(e): return e.unit.side == 0), "攻击已下达 %d" % g)
	blocked_count += 1
	print("BLOCKED ", g, " attempts=3 attack=", field.current.id)


func continue_round(g: int, reference: Dictionary) -> bool:
	var label := "第%d战 第%d轮 " % [g, b.round_no]
	var before: int = b.round_no
	var stats := [party.state.xp, party.state.gold, party.state.spent]
	choose(5)
	check(field.current.id == "play" and b.message == "撤退失败" and not b.ended, label + "失败")
	check(not b.queue.is_empty() and b.queue.all(func(e): return e.unit.side == 1), label + "仅敌方行动")
	var fire := 0
	var targets := []
	var acting_slots := []
	var dialogue := []
	for i in 240:
		if b.ended or field.current.id == "battle":
			break
		if field.current.id == "battle_text":
			if field.current.extra.event not in dialogue:
				dialogue.append(field.current.extra.event)
			key(KEY_Z)
		elif field.current.id == "play":
			if b.story_page:
				key(KEY_Z)
			elif not b.actor.is_empty():
				check(b.actor.side == 1, label + "我军不执行已取消的行动")
				if b.actor.slot not in acting_slots:
					acting_slots.append(b.actor.slot)
			if b.cue == 0x30 and b.actor.is_empty() and not b.victim.is_empty():
				fire += 1
				if b.victim.side not in targets:
					targets.append(b.victim.side)
			field.advance(3.)
		else:
			break
	if b.cue == 0x30 and b.actor.is_empty() and not b.victim.is_empty() and b.ended:
		fire += 1
		if b.victim.side not in targets:
			targets.append(b.victim.side)
	if reference:
		var result := (
			"again"
			if not b.ended
			else ("scene" if b.timed_exit else ("wipe" if b.ended == "lose" else "won"))
		)
		check(result == reference.after, label + "追击出口 %s / %s" % [result, reference.after])
		check(targets == reference.fire, label + "火攻方位 %s / %s" % [targets, reference.fire])
		compared += 1
	if fire > 0 and g not in fire_cases:
		fire_cases.append(g)
	check(stats == [party.state.xp, party.state.gold, party.state.spent], label + "没有战果或我方施法扣费")
	check(not acting_slots.is_empty(), label + "实际执行追击")
	check(b.ended != "escape" and field.current.id != "retreat", label + "没有误退场")
	followed += 1
	print(
		"PURSUIT ",
		g,
		" round=",
		before,
		" enemy_slots=",
		acting_slots,
		" fire=",
		fire,
		" dialogue=",
		dialogue,
		" ui=",
		field.current.id,
		" outcome=",
		b.ended,
		" timed=",
		b.timed_exit
	)
	if b.ended:
		finishes[g] = b.timed_exit if b.timed_exit else b.ended
		check(b.ended in ["win", "lose", "passage", "petition", "baima"], label + "合法结局")
		return false
	check(b.round_no == before + 1 and field.current.id == "battle", label + "下一轮")
	check(b.plans.is_empty() and b.queue.is_empty() and not field.chosen.is_empty(), label + "可重新下令")
	returned += 1
	return field.current.id == "battle"


func run():
	AudioServer.set_bus_mute(0, true)
	load_game()
	await process_frame
	ui.xuzhou()
	ui.change(ui.Mode.FIELD)
	b = field.fight
	field.begin_combat(7)
	for g in 128:
		if not party.db.battles[g][0] or g in [16, 29, 32, 43, 115, 116]:
			continue
		var jp := sample("jp", "retreat", str(g))
		var zh := sample("zh", "retreat", str(g))
		if not jp or not zh:
			break
		check(jp.why == zh.why, "两卡撤退一致 %d" % g)
		if jp.why not in ["pursuit", "blocked"]:
			continue
		if jp.why == "blocked":
			setup_group(g, 0)
			check_blocked(g)
			continue
		var reference := fc_round(g)
		if not reference:
			break
		setup_group(g, reference.turn)
		pursuit_count += 1
		for n in 2:
			if not continue_round(g, reference if n == 0 else {}):
				break
	check(pursuit_count == 102 and blocked_count == 2 and compared == 102, "全部撤退必败与禁退战")
	var fan := fc_round(41)
	if fan:
		setup_group(41, fan.turn)
		if continue_round(41, fan):
			choose(5)
			check(b.ended == "escape" and field.current.id == "retreat", "樊城失败后下一轮允许撤退")
	check(compared == 103, "樊城与全部追击战")
	check(fire_cases == [12, 23, 67, 71, 80, 95, 112, 117], "追击后结算双方火攻")
	for g in [14, 15, 30, 31, 66, 69]:
		check(
			(
				finishes.get(g)
				== {14: "passage", 15: "petition", 30: "pursuit", 31: "pursuit", 66: "round", 69: "round"}[g]
			),
			"限时收兵 %d" % g
		)
	print(
		"PURSUIT END jp=",
		b.jp_orders,
		" groups=",
		pursuit_count,
		" duels=",
		blocked_count,
		" compared=",
		compared,
		" attempts=",
		followed,
		" returned=",
		returned,
		" ends=",
		finishes,
		" fires=",
		fire_cases,
		" checks=",
		checks,
		" failures=",
		failed
	)
	app.queue_free()
	await process_frame
	quit(int(failed > 0))
