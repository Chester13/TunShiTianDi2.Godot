extends "res://tools/story/check_story_forks.gd"
## 连续按撤退仍应执行火攻、援军、限时对白和追击。全程走普通记录与菜单。
var requested := {}
var fire_hits := {}
var events := {}
var ambushed := {}


func combat_turn(group: int):
	if stop:
		return
	var b = f.fight
	# $9749 对这两组仍抽取先手。只在实际遇到偷袭时才应跳过首轮指令。
	if group in [66, 67] and f.current.id in ["battle", "play"] and not ambushed.has(group):
		ambushed[group] = ui.siege.first_move == b.Opening.ENEMIES
	if f.current.id == "battle_text":
		var event: String = f.current.extra.event
		events[str(group) + "/" + event] = true
	if f.current.id == "play" and b.cue == 0x30 and b.actor.is_empty() and not b.victim.is_empty():
		fire_hits[group] = fire_hits.get(group, 0) + 1
	if f.current.id == "battle" and group == 29:
		check(false, "东吴追击误开指令")
		return
	if f.current.id == "battle" and group in [12, 14, 15, 30, 31, 66, 67, 69]:
		if group != 67 or b.round_no == 1:
			requested[group] = requested.get(group, 0) + 1
			select(5)
			check(b.ended == "" and b.message == "撤退失败" and f.current.id == "play", "撤退未脱离 " + str(group))
			check(
				not b.queue.is_empty() and b.queue.all(func(q): return q.unit.side == 1), "追击指令 " + str(group)
			)
			return
	super.combat_turn(group)


func fight(expected: int):
	if stop:
		return
	var prior := [f.s.xp, f.s.gold]
	super.fight(expected)
	if stop or expected not in [12, 14, 15, 29, 30, 31, 66, 67, 69]:
		return
	var b = f.fight
	print(
		"EVENT ",
		expected,
		" attempts=",
		requested.get(expected, 0),
		" fire=",
		fire_hits.get(expected, 0),
		" outcome=",
		b.ended,
		" timed=",
		b.timed_exit
	)
	check(f.s.xp == prior[0] and f.s.gold == prior[1], "收兵不发奖 " + str(expected))
	match expected:
		12:
			check(fire_hits.has(12) and b.ended == "lose", "撤退失败后仍受馆驿火伤并正常复归")
		14:
			check(b.ended == "passage" and events.has("14/dispatch"), "送信后再放行")
		15:
			check(b.timed_exit == "petition" and events.has("15/petition"), "周仓请降")
		29, 30, 31:
			check(b.timed_exit == "pursuit", "到期收兵 " + str(expected))
		66, 69:
			check(b.timed_exit == "round" and events.has(str(expected) + "/round"), "首轮剧情 " + str(expected))
		67:
			check(events.has("67/relief") and fire_hits.has(67), "撤退失败后孔明到场并火攻")


func run():
	launch()
	branch_name = "hu"
	load_game(1)
	f.records.folder = "user://retreat_events"
	baima()
	hu_hua()
	passes()
	select(1)
	leave_temple()
	savepoint(1)
	defeat = 12
	fire_inn(true)
	check(c.code == "R45-20" and c.roster.carries(0x70) and not c.Two.won(f.s.flags, 12), "馆驿战败保留家书和重试入口")
	resume_point(1)
	meet(6, 5)
	through_qin()
	recover()
	go(296, 48)
	fight(14)
	recover()
	go(296, 48)
	fight(15)
	branch_name = ""
	load_game(5)
	part6()
	load_game(11)
	luofeng()
	fight(67)
	city("93")
	load_game(12)
	to_ba()
	check(f.s.flags.get("pass_fire", false), "巴关等待剧情接续")
	for group in [12, 14, 15, 30, 31, 69]:
		check(requested.has(group), "实际下达撤退 " + str(group))
	for group in [66, 67]:
		check(
			ambushed.has(group) and requested.get(group, 0) == (0 if ambushed[group] else 1),
			"敌先攻时直接接剧情，正常开局时实际下令撤退 " + str(group)
		)
	check(not requested.has(29), "追击没有菜单")
	print(
		"RETREAT EVENTS attempts=",
		requested,
		" fire=",
		fire_hits,
		" checks=",
		checks,
		" status=",
		"FAIL" if stop else "PASS"
	)
	quit(int(stop))
