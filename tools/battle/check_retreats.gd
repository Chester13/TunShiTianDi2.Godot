extends "res://tools/check_system.gd"
## 读取两版原卡的 $988E、$9B0C、$B7F6 结果。逐战通过键盘的确认入口测撤退。
## 开场被对白接管的战号、自动追击均不伪造菜单。街亭的落点另见 check_retreat_paths。
const SAMPLES := "res://tools/fixtures/special-battles.json"
const SCRIPTED := [16, 32, 43, 115, 116]
var b
var groups := 0
var disabled := 0
var denied := 0
var allowed := 0
var casts := 0
var wild_checks := 0


func prepare(group: int):
	ui.siege.start(ui.siege.Part.IDLE)
	field.start(false, true)
	party.state.level = 55
	party.state.advisor = 8
	party.state.tp = 240
	party.state.form = 0
	party.rest()
	b.start(party, group, 0)
	field.battle_root()
	check(field.current.id == "battle" and b.ended.is_empty(), "打开指令 %d" % group)


func test_button(group: int, enabled: bool, odds: int, turn: int):
	var label := "%d 第%d轮 " % [group, turn]
	b.round_no = turn
	var before: int = party.rng.state
	var xp: int = party.state.xp
	var gold: int = party.state.gold
	choose(5)
	if not enabled:
		disabled += 1
		check(b.duel() and b.ended == "" and field.current.id == "battle", label + "单挑禁退")
		check(party.rng.state == before and b.round_no == turn and b.queue.is_empty(), label + "不消耗回合")
		check(field.current.pos == 5 and b.plans.is_empty(), label + "保持指令")
	elif odds == 32:
		allowed += 1
		check(b.ended == "escape" and field.current.id == "retreat", label + "成功")
		check(ui.siege.part == ui.siege.Part.RETREAT and b.queue.is_empty(), label + "转身无追击")
	else:
		denied += 1
		check(odds == 0 and b.ended == "" and field.current.id == "play", label + "失败")
		check(b.message == "撤退失败" and b.round_no == turn, label + "失败提示")
		check(
			b.queue.size() == b.live(1).size() and b.queue.all(func(p): return p.unit.side == 1),
			label + "仅敌军行动"
		)
	check(party.state.xp == xp and party.state.gold == gold, label + "无战利品")


func test_spell(group: int, rate: int):
	# 禁用谋略的单挑不执行施法。其余逐战检查真实扣费、免疫及战果。
	if b.duel():
		return
	var caster: Dictionary = b.live(0)[0]
	var before: int = party.state.spent
	caster.iq = 255
	for u in b.live(1):
		u.iq = 1
	casts += 1
	var msg: String = b.magic(caster, {}, 43)
	check(party.state.spent == before + party.spell(43).cost, "血路计扣费 %d %s" % [group, msg])
	check(rate == 0 and not b.spell_success and b.ended == "", "固定战血路计 %d %s" % [group, msg])


# 普通撤退查 32 档。血路计先经过 $FF93，再从 $B840 的智力差判定取 16 档。
func choose_roll(draw: int, blood_road := false):
	for i in 2048:
		var state: int = party.rng.state
		var word: int = party.rng.randi()
		var value: int = b.FCRandom.strategy(word, false).y if blood_road else word % 32
		if value == draw:
			party.rng.state = state
			return
	check(false, "未找到指定抽值")


func test_patrol(sample: Array):
	# 敌军首位决定逃跑阈值，只有先攻才能跳过这一判定。
	var threshold := int(sample[3][0][0])
	for value in [threshold - 1, threshold, 31]:
		prepare(-1)
		b.sides[1][0].id = int(sample[1])
		b.initiative_bonus = value == 31
		choose_roll(value)
		var success: bool = value < threshold or value == 31
		choose(5)
		wild_checks += 1
		check(b.ended == ("escape" if success else ""), "野战队首 %d 抽值 %d" % [sample[1], value])
		check(field.current.id == ("retreat" if success else "play"), "野战菜单跳转")
		if not success:
			check(
				b.queue.size() == b.live(1).size() and b.queue.all(func(p): return p.unit.side == 1), "野战追击"
			)


func test_blood_road(rate: int):
	for draw in 16:
		prepare(-1)
		b.sides[0][0].iq = 1
		var caster: Dictionary = b.sides[0][1]
		caster.iq = 255
		choose_roll(draw, true)
		var msg: String = b.magic(caster, {}, 43)
		check((b.ended == "escape") == (draw < rate), "野战血路计抽值 %d %s" % [draw, msg])
		check(party.state.spent == party.spell(43).cost, "野战血路计扣费")


func test_auto_rush():
	prepare(40)
	# 只测取消时序。吕布军攻击力强制为 255，控制兵力让两边都能存活到第二轮。
	for unit in b.sides[0]:
		unit.hp = 150
	for unit in b.sides[1]:
		unit.hp = 60000
		unit.max_hp = 60000
		unit.ap = 1
	field.opening_turn()
	check(field.rush and field.current.id == "play", "吕布夺城自动总攻")
	key(KEY_X)
	check(field.stopping_rush and not field.rush, "取消只停止总攻")
	for n in 20:
		if field.current.id != "play":
			break
		field.advance(3.)
	print(
		"RUSH 40 ",
		field.current.id,
		" round=",
		b.round_no,
		" result=",
		b.ended,
		" message=",
		b.message,
		" hp=",
		b.sides[1].map(func(u): return u.hp)
	)
	check(field.current.id == "battle" and b.round_no == 2 and b.ended == "", "回合后恢复指令")
	choose(5)
	check(field.current.id == "play" and b.message == "撤退失败" and not b.ended, "吕布取消总攻后仍不能退")


func run():
	AudioServer.set_bus_mute(0, true)
	load_game()
	await process_frame
	ui.xuzhou()
	ui.change(ui.Mode.FIELD)
	party.reset()
	for id in [8, 7]:
		ui.campaign.roster.join(id)
	b = field.fight
	field.begin_combat(7)
	var cpu: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SAMPLES))
	for sample in cpu.jp.samples:
		var group := int(sample[0])
		if group < 0:
			test_patrol(sample)
			continue
		if not sample[1] or group in SCRIPTED:
			continue
		var menu: Array = cpu.jp.retreats[str(group)]
		check(menu == cpu.zh.retreats[str(group)], "两卡指令一致 %d" % group)
		if group == 29:
			ui.siege.start(ui.siege.Part.IDLE)
			field.start(false, true)
			b.start(party, group, 0)
			field.opening_turn()
			check(field.rush and field.current.id == "play", "追击无撤退菜单")
			check(b.queue.all(func(p): return p.unit.side == 0), "东吴单方出手")
			continue
		groups += 1
		prepare(group)
		test_spell(group, menu[1])
		prepare(group)
		if group in [101, 102, 103, 104, 105]:
			# 取原版可必退的返回行。首次进入及概率边界另从街亭实走。
			app.pos.y = (88 + .5) * 16
			test_button(group, menu[0], cpu.jp.street[88 % 15][0], 1)
			continue
		test_button(group, menu[0], sample[3][0][0], 1)
		prepare(group)
		test_button(group, menu[0], sample[3][1][0], 2)
	test_blood_road(cpu.jp.retreats["-1"][1])
	test_auto_rush()
	check(groups == 115 and disabled == 4 and casts == 113 and wild_checks == 18, "战斗指令覆盖")
	print(
		"RETREAT groups=",
		groups,
		" disabled=",
		disabled,
		" failed_attempts=",
		denied,
		" escapes=",
		allowed,
		" casts=",
		casts,
		" patrol=",
		wild_checks,
		" checks=",
		checks,
		" failures=",
		failed
	)
	app.queue_free()
	await process_frame
	quit(int(failed > 0))
