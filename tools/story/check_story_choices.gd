extends "res://tools/support/play_story.gd"
## 在实际对话框上改答一次，检查未消耗物品/金钱、未提前入队，重新交谈或接受重问。
## 起点是 play_story 的逐段存档，不写入通关存档。
var OUT := flow_root.path_join("choices/")
var trials := []
var edge := {}
var step_ops := ["扳动把手吗", "应战吗"]
var stages := [1, 2, 3, 4, 5, 7, 8, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20]


func asked() -> String:
	if f.current.get("id") != "confirm":
		return ""
	return f.current.title


func possessions() -> Array:
	return [
		f.s.gold,
		f.s.order.duplicate(),
		f.s.reserve.duplicate(),
		f.s.key_items.duplicate(),
		f.s.order.map(func(id): return army.bag(id).duplicate(true))
	]


func prompt(label: String):
	if stop:
		return
	match label:
		"收周仓为步卒？":
			check(f.s.flags.get("beat_zhou_cang", false) and 12 not in f.s.order, "bandit waits at camp")
			go(296, 48)
			city("06")
			talk(22, 24)
			check(asked() == label, "petition at camp")
			super.select(1)
			check(
				ui.mode == ui.Mode.TALK and "\f".join(ui.pages) == c.text_for("169"), "decline again in camp"
			)
			pages()
			check(12 not in f.s.order + f.s.reserve, "refused twice")
			action()
		"去解救被抢走的人吗":
			action()
			check(asked() == "是否使用酒？", "retry wine")
			super.select(0)
			pages()
		_:
			if label in step_ops:
				walk(Vector2i(app.facing[0]))
			else:
				action()
			pages()


func select(i: int):
	if stop:
		return
	var title := asked()
	if not title or f.pages[0].id == "market" or title in ["饮酒？", c.Three.Xu.HORSE_QUESTION]:
		super.select(i)
		return
	var tag: String = c.code + " " + title
	if edge.has(tag):
		super.select(i)
		return
	var before := possessions()
	# 拒绝后的绕路会多走几格。单独重试选项时仍使用正常路线的后续战斗序列。
	var before_rng: int = army.rng.state
	var stage_id: int = c.step
	var face: Vector2 = app.facing[0]
	var tile := cell()
	var start_code: String = c.code
	var label := tag + " @" + str(tile)
	print("TRY ", segment, " ", label, " ", 1 - i)
	edge[tag] = true
	trace("attempt", [title, 1 - i], true)
	super.select(1 - i)
	if title == "收周仓为步卒？" and f.combat:
		check(
			f.current.id == "battle_text" and f.current.extra.event == "zhou" and f.fight.actor.id == 12,
			"declined at the gate"
		)
		combat_turn(15)
		check(not f.combat and f.fight.ended == "petition", "left combat after refusal")
	pages()
	if stop:
		return
	check(possessions() == before, "decline changed inventory/party " + title)
	check(c.step == stage_id and c.code == start_code, "unexpected stage change " + label)
	if stop:
		return
	var follow := "repeated"
	if title == "应允庞统？":
		check(
			asked() == "当真要作罢吗？" and ui.words.text.ends_with(f.chinese.display(asked())),
			"Pang Tong follow-up"
		)
		super.select(0)
		pages()
		check(
			(
				asked() == "当真要作罢吗？"
				and ui.words.text.ends_with(f.chinese.display(asked()))
				and not f.s.flags.get("chain_done", false)
			),
			"repeated refusal to introduce Pang Tong"
		)
		super.select(1)
		follow = "follow-up both"
	else:
		if asked() == "":
			follow = "talk again"
			check_field()
			check(cell() == tile, "declined on same tile " + title)
			facing(Vector2i(face))
			prompt(title)
		check(asked() == title, "retry missing " + label)
		if stop:
			return
		army.rng.state = before_rng
		super.select(i)
	trace("resolved", [title, follow, i], true)
	trials.append(label)
	print("RETRY ", label, " ", follow)


func combat_turn(group: int):
	# 两拒周仓会绕进山寨，队伍到达古城时改为逐将下令。
	if group == 17 and f.current.id in ["battle", "action"]:
		order_tactics()
		return
	super.combat_turn(group)


func run():
	launch()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var first := opt_number("--from=", 1)
	var last := opt_number("--to=", 20)
	for part in stages:
		if part < first or part > last:
			continue
		if stop:
			break
		segment = part
		if part > 1:
			load_game(part - 1)
		if stop:
			break
		f.records.folder = "user://choice_test"
		pathlog = FileAccess.open(OUT + str(part) + ".jsonl", FileAccess.WRITE)
		call("part%d" % part)
		check_field()
		if not stop:
			trace("complete", part, true)
		pathlog.close()
		pathlog = null
		if not stop:
			sections += 1
	print(
		"CHOICES ",
		first,
		"-",
		last,
		" routes=",
		sections,
		" decisions=",
		trials.size(),
		" checks=",
		checks,
		" steps=",
		steps,
		" ",
		"FAIL" if stop else "PASS"
	)
	quit(int(stop))
