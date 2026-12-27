extends "res://tools/check_system.gd"
## 按两版特殊战斗与撤退记录核对战果。
## 战役内按战号选中对白后的回调，并核对实发战果。对白后的行军和地图进度由剧情回放检查。
const LOGS := "res://build/fc2-run/"
const Dialogue = preload("res://game/battle/battle_dialogue.gd")
const Progress = preload("res://game/story/story_progress.gd")
const Five = preload("res://game/story/chapter_five.gd")
const Six = preload("res://game/story/chapter_six.gd")
const STAGES := {
	34: Five.Step.NANJUN,
	38: Five.Step.NANJUN,
	40: Five.Step.FANCHENG,
	41: Five.Step.FANCHENG,
	42: Five.Step.JINNANG,
	44: Five.Step.JINNANG,
	48: Five.Step.GUIYANG,
	49: Five.Step.WULING,
	50: Five.Step.CHANGSHA,
	66: Six.Step.LUOFENG,
	67: Six.Step.LUOFENG,
	69: Six.Step.YAN,
	72: Six.Step.YAN,
	124: Six.Step.LAST,
	123: Six.Step.LAST
}
var paid := 0
var direct := 0
var totals := {}
var b


func sample(card: String, category: String, tag: String) -> Dictionary:
	var path := LOGS + ("jp/" if card == "jp" else "") + category + "/" + card + "-" + tag + ".json"
	if not FileAccess.file_exists(path):
		check(false, "缺少原卡记录 " + path)
		return {}
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func check_logs(g: int, expected: bool):
	var keys: Array = Dialogue.event_keys(field, g, "victory")
	var why := ""
	for card in ["jp", "zh"]:
		var label := "%s %d " % [card, g]
		var data := sample(card, "verdict", str(g))
		if not data:
			continue
		check(data.g == g and data.ended and data.bit, label + "已胜并写入战号")
		var lines: Array = data.events.filter(func(e): return e[0] == "text").map(func(e): return e[2])
		check(keys == lines, label + "胜利对白")
		check((data.why == "callback") == expected, label + "对白直接退场")
		var order: Array = (
			data.events.map(func(e): return e[0]).filter(func(k): return k not in ["text", "hp", "order"])
		)
		check(
			(
				order
				== (["victory", "script"] if expected else ["victory", "summary", "credit", "credit", "drop"])
			),
			label + "原卡战果"
		)
		check((data.before == data.after) == expected, label + "原卡结算写回")
		if g == 29:
			continue
		var retreat := sample(card, "retreat", str(g))
		if not retreat:
			continue
		check(retreat.g == g and retreat.events[0][0] == "select", label + "原卡撤退分派")
		if card == "zh":
			check(retreat.why == why, label + "两卡撤退一致")
		else:
			why = retreat.why
			totals[why] = totals.get(why, 0) + 1
		var first_try: bool = retreat.attempts == 1 and why in ["escape", "map"]
		check((why == "blocked") == b.duel(), label + "单挑指令")
		if not b.duel():
			# 对比两卡回放实际使用的抽值。成功返回的坐标由 check_retreat_paths 实走。
			if g >= 101 and g <= 105:
				var state: int
				for n in 1024:
					state = party.rng.state
					if party.rng.randi() % 32 == retreat.roll:
						party.rng.state = state
						break
			check(b.escape(retreat.startRow) == first_try, label + "第一轮撤退")
			check(b.jieting_steps == int(why == "map"), label + "返回行变化")
			b.ended = ""
			b.jieting_steps = 0
			b.queue.clear()


func result(group: int):
	party.reset()
	for id in [8, 11, 7, 67]:
		ui.campaign.roster.join(id)
	var s = party.state
	s.chapter = [5, 18, 23, 32, 55, 127].find_custom(func(n): return group <= n) + 1
	s.flags[Progress.stage_key(s.chapter)] = STAGES.get(group, 0)
	s.level = 50
	party.rest()
	field.start(false, true)
	b.start(party, group, 0)
	var scripted: bool = field._story_victory_without_rewards()
	check_logs(group, scripted)
	b.start(party, group, 0)
	ui.battlefield.present(app, ui.battlefield.scene_for(app.maps[app.index], b))
	b.xp_mult = 1
	b.gold_mult = 1
	for u in b.live(1):
		b.set_hp(u, 0)
	b._check_defeat()
	check(b.ended == "win", "全歼 %d" % group)
	var prize: Array = b.rewards()
	var xp: int = s.xp
	var gold: int = s.gold
	var before: int = party.rng.state
	s.form = 9
	field.settle()
	if scripted:
		direct += 1
		check(
			field.current.id == "battle_text" and field.current.ok == field.finish_story_victory,
			"剧情回调 %d" % group
		)
		# 不把这支测试队带进剧情地图。单独检查真实回调执行的战果处理部分。
		b.finish(true)
		check(before == party.rng.state, "不抽掉落 %d" % group)
		check(s.xp == xp and s.gold == gold, "经验金钱不变 %d" % group)
	else:
		paid += 1
		if field.current.id == "battle_text":
			check(field.current.ok == field.show_result, "对白后发奖 %d" % group)
			field.current.ok.call()
		check(field.current.id == "result" and b.done, "出现战果 %d" % group)
		check(s.xp == xp + prize[0] and s.gold == gold + prize[1], "正常发奖 %d" % group)
	check(s.form == 0, "临时阵形清除 %d" % group)
	var tally := [s.xp, s.gold, party.rng.state]
	b.finish()
	check(tally == [s.xp, s.gold, party.rng.state], "不重复发放 %d" % group)


func run():
	AudioServer.set_bus_mute(0, true)
	load_game()
	await process_frame
	ui.xuzhou()
	ui.change(ui.Mode.FIELD)
	b = field.fight
	for g in 128:
		if not party.db.battles[g][0] or g in [16, 43, 115, 116]:
			continue
		result(g)
	check(paid == 103 and direct == 13, "116 组全歼")
	check(totals == {"pursuit": 102, "escape": 6, "map": 5, "blocked": 2}, "115 组指令")
	print(
		"SPECIAL RESULTS paid=",
		paid,
		" direct=",
		direct,
		" retreat=",
		totals,
		" checks=",
		checks,
		" failures=",
		failed
	)
	app.queue_free()
	await process_frame
	quit(int(failed > 0))
