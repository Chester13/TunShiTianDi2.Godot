extends "res://tools/story/check_story_forks.gd"
## 从主线的普通记录回到樊城和街亭，走地图判定、原指令、转身、返回行军及再次接敌。
## 只在按撤退前选择指定抽值。追击后取胜的完整战斗见 check_jieting_victory。
var draw := 0
var attempts := 0
var after_failure := "escape"
var crossings := 0
var fan_attempts := 0


func choose_draw(value: int):
	for i in 1024:
		var before: int = army.rng.state
		if army.rng.randi() % 32 == value:
			army.rng.state = before
			return
	check(false, "没有找到撤退抽值")


func combat_turn(group: int):
	if stop:
		return
	var b = f.fight
	if group == 41 and f.current.id == "battle":
		fan_attempts += 1
		var first: bool = b.round_no == 1
		select(5)
		check(b.ended == ("" if first else "escape"), "樊城首轮失败，次轮才放行")
		if first:
			check(f.current.id == "play" and b.message == "撤退失败", "樊城失败提示")
			check(b.queue.all(func(p): return p.unit.side == 1), "樊城只受敌军追击")
		return
	if group == 101 and attempts == 1 and after_failure == "lose":
		if f.current.id == "battle":
			select(1)
			return
		if f.current.id == "result":
			check(b.ended == after_failure, "撤退失败后正常决出胜负 " + b.ended)
			key()
			return
	if group >= 101 and group <= 105 and f.current.id == "battle":
		choose_draw(draw if attempts == 0 else 31)
		attempts += 1
		select(5)
		var fails := group == 101 and attempts == 1 and draw >= 10
		check(b.jieting_steps == attempts, "撤退次数")
		if fails:
			check(f.current.id == "play" and b.message == "撤退失败" and b.ended == "", "街亭十点边界")
			check(
				b.queue.size() == b.live(1).size() and b.queue.all(func(p): return p.unit.side == 1), "仅敌军追击"
			)
		else:
			check(b.ended == "escape" and f.current.id == "retreat", "街亭退场")
		return
	super.combat_turn(group)


func cross_group(group: int, roll: int, steps_expected: int, expected := "escape"):
	if stop:
		return
	var target: Vector2i = c.FieldEvents.LOCATIONS[group]
	var approach := target + Vector2i.UP
	go(approach.x, approach.y)
	check(cell() == approach, "北侧入场 %d" % group)
	draw = roll
	attempts = 0
	after_failure = expected
	var xp: int = f.s.xp
	var gold: int = f.s.gold
	walk(D)
	fight(group)
	if stop:
		return
	check_field()
	print(
		"RETURN ",
		group,
		" y=",
		approach.y,
		" roll=",
		roll,
		" count=",
		attempts,
		" end=",
		f.fight.ended,
		" rounds=",
		f.fight.round_no,
		" map=",
		c.code,
		" at=",
		cell()
	)
	check(attempts == steps_expected, "撤退指令次数")
	if expected == "lose":
		check(
			c.code == "98" and cell() == Vector2i(7, 6) and not f.s.flags.get("bo_done", false), "撤退失败团灭回天水"
		)
	else:
		check(c.code == "00" and cell() == approach + D * steps_expected, "街亭返回行")
	check(app.pos == app.dest, "行军结束后落在格心")
	check(f.s.flags.get("done_%d" % group, false) == (expected == "win"), "只有取胜才击破守军")
	check(f.fight.ended == expected, "实际终局")
	if expected != "win":
		check(xp == f.s.xp and gold == f.s.gold, "撤退或全灭无奖励")
	else:
		var prize: Array = f.fight.rewards()
		check(f.s.xp == mini(army.GOLD_MAX, xp + prize[0] * f.fight.xp_mult), "胜利经验与上限")
		check(f.s.gold == mini(army.GOLD_MAX, gold + prize[1] * f.fight.gold_mult), "胜利金钱")
	crossings += 1


func run():
	launch()
	load_game(6)
	f.records.folder = "user://retreat_fan"
	to_fan()
	check(
		fan_attempts in [1, 2] and f.s.flags.get("done_41", false) and c.step == c.Five.Step.JINNANG, "樊城可取锦囊"
	)
	fetch_stratagem()
	check(c.roster.carries(0x77), "樊城撤退后实际拿到锦囊")
	load_game(16)
	f.records.folder = "user://retreat_jieting"
	ambush_outward()
	go(153, 86)
	savepoint(1)
	for group in range(101, 106):
		var roll := 9 if group == 101 else 31
		cross_group(group, roll, 1)
		# 回到北侧，再次踏入同一格，不能被误写为已击破。
		cross_group(group, roll, 1)
		revive()
		recover(.93)
	resume_point(1)
	cross_group(101, 10, 2)
	cross_group(102, 31, 1)
	resume_point(1)
	cross_group(101, 10, 1, "lose")
	check(crossings == 13, "街亭路线数")
	print(
		"RETREAT PATHS fan=",
		fan_attempts,
		" crossings=",
		crossings,
		" checks=",
		checks,
		" status=",
		"FAIL" if stop else "PASS"
	)
	quit(int(stop))
