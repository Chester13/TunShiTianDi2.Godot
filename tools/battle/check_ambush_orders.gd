extends "res://tools/battle/check_special_results.gd"
## 从两卡第 63 号开场抽值的运行结果检查我方首次能操作的时机。
## 指定队伍只作分支测试。第 95 战另给超常兵力，只隔离火攻幸存后的指令。
const Two = preload("res://game/story/chapter_two.gd")
const Three = preload("res://game/story/chapter_three.gd")
const Four = preload("res://game/story/chapter_four.gd")
const GROUPS := [
	4,
	5,
	12,
	14,
	15,
	23,
	28,
	30,
	31,
	41,
	50,
	60,
	61,
	66,
	67,
	69,
	71,
	77,
	80,
	82,
	95,
	101,
	102,
	103,
	104,
	105,
	112,
	117
]


func expected(group: int, high: bool) -> Dictionary:
	var tag := str(group) + ("-survive" if high else "") + ".json"
	var rows := []
	for prefix in ["jp/", ""]:
		var path: String = LOGS + prefix + "ambush-orders/" + tag
		if not FileAccess.file_exists(path):
			check(false, "未找到伏击开场记录 " + path)
			return {}
		rows.append(JSON.parse_string(FileAccess.get_file_as_string(path)))
	check(rows[0].why == rows[1].why and rows[0].get("turn") == rows[1].get("turn"), "两卡一致 " + tag)
	return rows[0]


func exercise(group: int, high := false):
	var trace := expected(group, high)
	if trace.is_empty():
		return
	var label := str(group) + (" 高兵力 " if high else " ")
	party.reset()
	var s = party.state
	s.chapter = [5, 18, 23, 32, 55, 127].find_custom(func(n): return group <= n) + 1
	var stages := {14: Two.Step.FERRY, 23: Three.Step.BOWANG, 30: Four.Step.RED, 31: Four.Step.RED}
	s.flags[Progress.stage_key(s.chapter)] = STAGES.get(group, stages.get(group, 0))
	s.level = 90
	s.advisor = 0
	s.order = [8, 2, 15, 3, 11]
	for id in s.order:
		s.members[str(id)] = {"hp": 7200, "bag": [], "wear": []}
	ui.siege.start(ui.siege.Part.IDLE)
	field.start(false, true)
	b.start(party, group, 0)
	ui.battlefield.present(app, ui.battlefield.scene_for(app.maps[app.index], b))
	if high:
		for u in b.sides[0]:
			u.hp = 60000
			u.max_hp = 60000
	field.opening_turn(b.opening(63))
	var has_ambush: bool = trace.events.any(func(e): return e[0] == "orders")
	check((field.current.id == "play") == has_ambush, label + "敌先攻")
	if has_ambush:
		check(b.queue.all(func(e): return e.unit.side == 1), label + "偷袭行动方")
	var fire := 0
	for i in 240:
		if b.ended or field.current.id == "battle":
			break
		if field.current.id == "battle_text":
			key(KEY_Z)
		elif field.current.id == "play":
			if b.story_page:
				key(KEY_Z)
			if b.cue == 0x30 and b.actor.is_empty() and not b.victim.is_empty():
				fire += 1
			field.advance(3.)
		else:
			break
	var before: int = b.round_no
	if trace.why == "scene":
		check(b.ended == "win" and b.timed_exit == ("pursuit" if group == 30 else "round"), label + "偷袭直接接续")
	elif trace.why == "wipe":
		check(b.ended == "lose" and b.live(0).is_empty() and fire > 0, label + "天水轮末全灭")
	else:
		check(field.current.id == "battle" and b.ended == "", label + "指令开放")
		if field.current.id != "battle":
			return
		check(before == 1 + int(has_ambush), label + "首个可选回合")
		if group in [23, 67]:
			check(b.field_fire and fire > 0, label + "火伤和援军结束再下令")
		if group in [12, 71, 80, 95, 117]:
			check(fire > 0, label + "开场偷袭也结算火攻")
		if group in [101, 102, 103, 104, 105]:
			app.pos.y = (86.5 + 2 * (group - 101)) * 16
			for n in 2048:
				var state: int = party.rng.state
				if party.rng.randi() % 32 == 9:
					party.rng.state = state
					break
		choose(5)
		match trace.why:
			"escape":
				check(field.current.id == "retreat" and b.ended == "escape", label + "可撤退")
			"blocked":
				check(
					field.current.id == "battle" and b.queue.is_empty() and b.round_no == before,
					label + "无效指令"
				)
			"pursuit":
				check(field.current.id == "play" and b.message == "撤退失败" and b.ended == "", label + "失败继续")
				check(
					not b.queue.is_empty() and b.queue.all(func(e): return e.unit.side == 1), label + "敌军追击"
				)
			_:
				check(false, label + "未知结果")
	print(
		"OPEN ",
		label,
		trace.why,
		" UI=",
		field.current.id,
		" round=",
		before,
		" fire=",
		fire,
		" end=",
		b.ended
	)


func run():
	AudioServer.set_bus_mute(0, true)
	load_game()
	await process_frame
	ui.xuzhou()
	ui.change(ui.Mode.FIELD)
	b = field.fight
	field.begin_combat(7)
	for group in GROUPS:
		exercise(group)
	exercise(95, true)
	print("AMBUSH ORDERS cases=", GROUPS.size() + 1, " checks=", checks, " failures=", failed)
	app.queue_free()
	await process_frame
	quit(int(failed > 0))
