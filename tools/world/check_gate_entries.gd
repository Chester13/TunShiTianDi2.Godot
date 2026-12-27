extends "res://tools/check_chapter_six.gd"


## 用同一份北伐队伍走关卡两面。败北注入全零兵力，复归、关卡、传送和读档沿用正式代码。
func north(step: int, point: int, extra: Dictionary):
	inject([4, 6, 8, 11, 18], 60)
	f.s.chapter = 6
	var fl: Dictionary = f.s.flags
	fl.recovery = point
	fl.king_done = true
	fl.north_done = true
	fl.mother_done = true
	fl.jiangwei_done = true
	fl.pass_hint = true
	fl.tianshui_entered = true
	fl.done_97 = true
	fl.done_98 = true
	fl.done_99 = true
	fl.done_100 = true
	fl.bo_done = step > Step.JIETING
	fl.lu_reached = step > Step.JIETING
	fl.lu_report = step > Step.JIETING
	fl.lu_audience = step > Step.JIETING
	fl.merge(extra, true)
	c.set_stage(step)
	topup()


func party_down(group: int):
	for id in f.s.order:
		army.member(id).hp = 0
	c.after_battle(group, "lose")
	check(not f.army.active().is_empty() and app.history.size() == 2, "restored party " + str(group))


func through(code: String, d: Vector2i):
	var rule: Dictionary = app.gate_entries[code]
	var entry: Array = rule.north if d == Vector2i.DOWN else rule.south
	var dest: Array = rule.south if d == Vector2i.DOWN else rule.north
	var gate := Vector2i(rule.gate[0], rule.gate[1])
	warp("01" if gate.y >= 180 else "00", gate.x, gate.y - d.y)
	walk(d)
	check(c.code == code and cell() == Vector2i(entry[0], entry[1]), "gate " + code + " enter " + str(d))
	check(app.valid(app.pos) and not app.people.occupied(app.pos), "landing clear " + code)
	if failures:
		return
	if code == "31":
		go(7, 35)
		check(c.code == "R56-12", "enter Ba guard post")
		go(31, 29)
		check(c.code == "31" and cell() == Vector2i(7, 35), "leave Ba guard post")
	go(dest[0], dest[1] + d.y)
	check(
		c.code in ["00", "01"] and cell() == gate and app.history.is_empty(),
		"gate " + code + " leave " + str(d)
	)
	walk(d)
	check(cell() == gate + d, "walk on after " + code)


func legacy_maze():
	var old: Dictionary = f.records.snapshot()
	old.at[1] -= 48 * 16
	old.erase("maze_origin")
	store_legacy(old)
	check(f.records.restore(10) and cell() == Vector2i(53, 15), "legacy stone maze coordinates")


func store_legacy(old: Dictionary):
	var body := JSON.stringify(old)
	var file := FileAccess.open(f.records.path(10), FileAccess.WRITE)
	file.store_line(body.sha256_text())
	file.store_string(body)
	file.close()


func halls():
	for row in [["8F", 22, 8, "95"], ["91", 22, 8, "96"], ["80", 22, 7, "96"], ["48", 6, 12, "95"]]:
		warp(row[0], row[1], row[2] + 1)
		walk(Vector2i.UP)
		check(c.code == row[3] and cell() == Vector2i(7, 29), "Japan hall from " + row[0])
		if failures:
			return
		record(9)
		if row[0] == "8F":
			var old: Dictionary = f.records.snapshot()
			old.at[0] = "96"
			store_legacy(old)
			check(
				f.records.restore(10) and c.code == "95" and cell() == Vector2i(7, 29), "legacy Chencang hall"
			)
			if failures:
				return
		walk(Vector2i.DOWN)
		check(c.code == row[0] and cell() == Vector2i(row[1], row[2]), "hall return " + row[0])
		if failures:
			return


func steel_bow():
	var buyer: int = f.s.order[0]
	var before: int = army.bag(buyer).size()
	f.s.gold = 2999
	army.buy(buyer, 26)
	check(f.s.gold == 2999, "steel bow below Japanese price")
	f.s.gold = 3000
	army.buy(buyer, 26)
	check(f.s.gold == 0, "steel bow at Japanese price")
	check(army.bag(buyer).size() == before + 1 and army.bag(buyer)[before][0] == 26, "bow received")
	if army.bag(buyer).size() > before:
		army.sell(buyer, before)
		check(f.s.gold == 2250, "steel bow trade-in")


func flow():
	north(
		Step.LAST,
		29,
		{
			"bagua_done": true,
			"halberd": true,
			"done_119": true,
			"done_80": true,
			"done_117": true,
			"pass_clear": true
		}
	)
	steel_bow()
	halls()
	if failures:
		return
	for code in app.gate_entries:
		for dir in [Vector2i.DOWN, Vector2i.UP]:
			through(code, dir)
			if failures:
				return
	check(app.gate_entries.size() == 8, "eight two-sided gates")
	warp("00", 212, 84)
	walk(Vector2i.DOWN)
	check(c.code == "67" and cell() == Vector2i(53, 15), "maze entry")
	record(9)
	legacy_maze()
	if failures:
		return
	for i in 3:
		walk(Vector2i.DOWN)
	for dir in [Vector2i.LEFT, Vector2i.RIGHT]:
		for i in 96:
			walk(dir)
			check(
				c.code == "67" and cell() == Vector2i(16 + posmod(37 + dir.x * (i + 1), 96), 18),
				"loop " + str(i)
			)
			if failures:
				return
			if cell().x == 111:
				record(9)
	go(73, 34)
	f.s.flags.erase("bagua_done")
	walk(Vector2i.DOWN)
	check(cell() == Vector2i(73, 34), "exit sealed without clue")
	f.s.flags.bagua_done = true
	walk(Vector2i.DOWN)
	walk(Vector2i.DOWN)
	check(c.code == "00" and cell() == Vector2i(215, 88), "clue unlocks exit")
	walk(Vector2i.DOWN)
	walk(Vector2i.UP)
	check(c.code == "67" and cell() == Vector2i(73, 35), "from Changan")
	walk(Vector2i.UP)
	go(53, 14)
	check(c.code == "00" and cell() == Vector2i(212, 85), "from exit back to Wuzhang")


func defeat_flow():
	if failures:
		return
	for group in range(101, 106):
		north(Step.JIETING, 26, {"ferry_jie": true})
		var at: Vector2i = c.FieldEvents.LOCATIONS[group]
		warp("00", at.x, at.y - 1)
		party_down(group)
		check(
			c.code == "98" and cell() == Vector2i(7, 6) and c.ferry_route() == 29,
			"ambush returns to Tianshui " + str(group)
		)
		check(
			18 in f.s.order and 8 in f.s.reserve and app.people.by_role(8) != null, "handover before report"
		)
		record(9)
		approach(8, 5)
		check(
			not f.s.advisor and 18 in f.s.reserve and f.s.flags.get("bo_done", false), "handover after loss"
		)
		check(
			c.FieldEvents.encounter(6, c.step, "00", Vector2i(153, 93), f.s.flags) == 106,
			"recapture without victory 105"
		)
		if failures:
			return
	north(Step.WEI, 27, {"done_113": true, "suo_done": true})
	warp("00", 199, 60)
	party_down(114)
	check(c.code == "99" and cell() == Vector2i(7, 6), "Weishui loss to Lu")
	go(7, 30)
	go(15, 29)
	check(cell() == Vector2i(173, 63) and not ui.busy(), "no replay leaving Lu")
	north(
		Step.LAST,
		29,
		{
			"done_117": true,
			"done_118": true,
			"done_119": true,
			"done_120": true,
			"done_121": true,
			"done_122": true,
			"done_124": true,
			"ferry_east": true,
			"bagua_done": true,
			"halberd": true
		}
	)
	warp("00", 286, 121)
	party_down(123)
	check(
		c.code == "96" and cell() == Vector2i(7, 6) and c.ferry_route() == 32,
		"Luoyang loss to Changan with west ferry"
	)
	check(not f.s.flags.has("done_124") and f.s.flags.done_122, "repeat brothers but no defeated gates")
	record(11)
	go(7, 30)
	go(23, 40)
	go(237, 102)
	go(128, 34)
	go(242, 76)
	sail(32)
	go(274, 123)
	go(23, 29)
	go(287, 121)
	check(ui.mode == ui.Mode.ENCOUNTER and ui.wipe.group == 124, "actual return after losing final battle")
	if failures:
		return
	battle(124)
	battle(123)
	check(c.step == Step.EPILOG, "retry ends at Luoyang")
