extends "res://tools/support/play_story.gd"
## 对照日版现场记录。测试设置位于第一格之前，后续直接走地图和翻页。
const HAZARD_PATH := "res://build/fc2-run/jp/hazard/steps.json"
var results := []
var commands := 0


func position(code: String, tile: Vector2i, d: Vector2):
	app.open_map(app.by_code[code])
	app.history.clear()
	app.pos = Vector2(tile) * 16. + Vector2(8, 8)
	app.form_up(d, true)
	app.facing.fill(d)
	app.gate_delay = 0.
	f.update_walk()
	app.refresh()


func move(d: Vector2, frames := 8):
	app.gate_delay = 0.
	for i in frames:
		if not ui.busy():
			app.walk(d if i == 0 else Vector2.ZERO, TICK, 1)


func configure(row: Dictionary):
	army.reset(true)
	f.s.chapter = 6
	f.s.level = 99
	f.s.flags.chapter_six = c.Six.Step.SHU
	f.s.flags.recovery = 20
	if row.tag == "loss_visited":
		f.s.flags.visited_fu = true
	f.s.order = []
	f.s.members.clear()
	f.s.march_slots = [0, 0, 0, 0, 0, 0, 0]
	for v in row.team:
		var id: int = v[1]
		f.s.order.append(id)
		f.s.march_slots[v[0]] = id
		f.s.members[str(id)] = {"hp": v[3], "bag": [], "wear": []}
		if v[2] == 192:
			f.s.advisor = id
	f.s.antidote = row.initial[5]
	f.s.smoke = row.initial[6]
	if row.tag == "both":
		f.s.smoke_source = 94
	var fire: bool = row.tag == "fire"
	position("32" if fire else "00", Vector2i(5, 16) if fire else Vector2i(165, 120), Vector2.RIGHT)


func state_at_slots() -> Array:
	var res := []
	for id in f.s.order:
		var status := 0
		if army.standing(id):
			status = 192 if id == f.s.advisor else 128
		res.append([f.s.march_slots.find(id), id, status, army.member(id).hp])
	return res


func compare_steps(row: Dictionary):
	configure(row)
	var actual := []
	check(state_at_slots() == row.team, "initial party " + row.tag)
	for step in row.steps:
		if stop:
			return
		var before: Array = step.before
		var expect: Array = step.get("after", row.get("loss", []))
		var lines := []
		var sound := false
		var until: int = expect[0]
		for e in row.events:
			if e[1] < before[0] or e[1] >= until:
				continue
			if e[0] == "audio" and e[2] == 0x35:
				sound = true
			if e[0] != "text":
				continue
			var text: String = c.FieldDialogue.system["%x" % e[2]]
			if e[2] == 0x24:
				text = text.replace("{actor}", army.who(f.s.march_slots[e[3]]))
			elif e[2] == 0xa1:
				text = text.replace("{spell}", army.spell(e[4]).name)
			elif e[2] == 0x29:
				text = text.replace("{item}", army.item(e[4]).name)
			lines.append(text)
		var voice: int = app.sfx._turn
		move(Vector2.RIGHT)
		var entry: Dictionary = app.maps[app.index]
		check(
			(
				Vector2i(before[1] - int(entry.origin[0]), before[2] - int(entry.origin[1])) == cell()
				and app.dest == app.pos
			),
			"arrival " + row.tag
		)
		var played: bool = voice != app.sfx._turn and app.sfx.players[voice].stream == app.sfx.clip(0x35)
		check(played == sound, "sound 35 " + row.tag)
		check(
			state_at_slots() == expect[9],
			"HP or status " + row.tag + " " + str(state_at_slots()) + " expected " + str(expect[9])
		)
		check([f.s.antidote, f.s.smoke, f.s.steps] == [expect[5], expect[6], expect[8]], "timers " + row.tag)
		var shown: Array = Array(ui.pages) if ui.mode == ui.Mode.TALK else []
		check(shown == lines, "dialogue " + row.tag + " " + str(shown) + " expected " + str(lines))
		actual.append({"line": shown.duplicate(), "status": state_at_slots(), "sound": played})
		pages()
		if not step.has("after"):
			var point: Dictionary = c.recovery.db.points[step.recovery]
			check(
				c.code == point.room and int(app.maps[app.index].source) == row.recovery[3],
				"recovery " + c.code
			)
			check(
				cell() == Vector2i(7, 6) and app.history.size() == 2 and army.standing(8) and not f.s.advisor,
				"revival, position and adviser"
			)
		check_field()
	results.append({"tag": row.tag, "steps": actual})
	print("STEP ", row.tag, " ", actual.size(), " ", c.code)


func persistence():
	army.reset(true)
	f.s.flags.chapter_one = c.Step.AUDIENCE
	f.s.advisor = 1
	army.set_troops(1, 1)
	position("00", Vector2i(165, 120), Vector2.RIGHT)
	move(Vector2.RIGHT)
	check(army.member(1).hp == 0 and army.active() == [1] and f.s.advisor == 1, "exactly zero")
	check(f.records.write(1) and f.records.restore(1), "save on zero")
	check(army.active() == [1] and army.available() > 0 and f.s.advisor == 1, "load still active")
	f.fight.start(army, 0, 0)
	check(f.fight.live(0).size() == 1, "active on battlefield")
	check(army.heal(1, 50, true) == 0 and army.heal(1, 50) == 50, "ordinary heal, not revival")
	f.fight.start(army, 0, 0)
	f.fight.set_hp(f.fight.sides[0][0], 0)
	check(not army.standing(1) and f.s.advisor == 0, "regular KO clears adviser")
	check(army.heal(1, 100, true) == 100 and f.s.advisor == 0, "revived without automatic appointment")
	army.March.countdown(f.s, 94)
	army.March.countdown(f.s, 49)
	check(f.s.antidote == 128 and f.s.smoke == 64 and f.s.smoke_source == 94, "item and spell durations")
	check(f.records.write(1) and f.records.restore(1) and f.s.smoke_source == 94, "incense source saved")
	f.s.smoke = 1
	f.s.antidote = 1
	position("00", Vector2i(321, 119), Vector2.UP)
	move(Vector2.UP)
	check(ui.mode == ui.Mode.TALK and ui.pages.size() == 2, "expiry before travel")
	if stop:
		return
	pages()
	check(c.code == "02" and app.history.size() == 1, "resume travel once")


func run():
	launch()
	# 新游戏会自动开始皇帝对白。结束对话后才可测试第一步的地形伤害。
	pages()
	check_field()
	f.records.folder = "user://march_hazard"
	var rows: Array = army.integers(JSON.parse_string(FileAccess.get_file_as_string(HAZARD_PATH)))
	for item in rows:
		if not stop:
			compare_steps(item)
	if not stop:
		persistence()
	var out := FileAccess.open("res://build/fc2-run/hazard.json", FileAccess.WRITE)
	out.store_string(JSON.stringify(results))
	out.close()
	print("HAZARD ", checks, " checks, ", results.size(), " cases ", "FAIL" if stop else "PASS")
	app.queue_free()
	await process_frame
	quit(int(stop))
