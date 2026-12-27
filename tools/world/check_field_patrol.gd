extends "res://tools/world/check_field_magic.gd"
## 相同的随机字节下，逐项核对巡逻、计策和遇敌判定。
const Patrol = preload("res://game/battle/field_patrol.gd")
const Progress = preload("res://game/story/story_progress.gd")
const CASES = "res://tools/fixtures/field-rng.json"


func compare_original(data: Dictionary):
	var db: Dictionary = party.db
	for row in data.chance:
		var limit := 0
		if not (row[4] & 128 or row[5] & 8):
			limit = Patrol.threshold(db.rules, row[0], row[1], row[2])
		if limit != row[6] or int(Patrol.hit(limit, row[3])) != row[7]:
			check(false, "threshold or draw " + str(row) + " got " + str(limit))
			return
		checks += 1
	var multi := 0
	for v in data.patrols:
		var land := Patrol.landscape(v[4])
		var actual := Patrol.choose(db, v[0], v[1], Vector2i(v[2], v[3]), land, v[4][4], v[5], v[8])
		var forced: int = db.rules.terrain[v[1]] & 31
		if actual != v[6] or (forced if forced else land) != v[7]:
			check(false, "lineup " + str(v) + " got " + str(actual) + " landscape " + str(land))
			return
		if actual[1] < 251:
			multi += 1
		checks += 1
	for v in data.spells:
		check(party.spell(v[0]).cost == v[2], "listed cost")
		if v[0] == 51:
			check(Formation.allows_exit(v[1]) == bool(v[7]), "retreat location " + str(v[1]))
		else:
			party.March.countdown(field.s, v[0])
			check(
				(field.s.smoke if v[0] == 50 else field.s.antidote) == (v[4] if v[0] == 50 else v[3]), "timer"
			)
	check(multi > 0, "multiple officers seen")
	print(
		"ROM rates=",
		data.chance.size(),
		" teams=",
		data.patrols.size(),
		" multi=",
		multi,
		" spells=",
		data.spells.size()
	)


func regions():
	prepare()
	var battle = field.fight
	for row in [
		[1, 0, 1],
		[2, 3, 1],
		[3, 0, 2],
		[3, Progress.Three.Step.BOWANG, 3],
		[4, 0, 3],
		[5, 0, 4],
		[6, 0, 5],
		[6, Progress.Six.Step.BEIFA, 6]
	]:
		field.s.chapter = row[0]
		field.s.flags = {Progress.stage_key(row[0]): row[1]}
		check(Progress.cartridge_chapter(field.s) == row[2], "cartridge phase " + str(row))
		battle.start(party, -1, 0)
		check(battle.combat_chapter() == row[2], "wild battle phase " + str(row))
		for u in battle.sides[1]:
			if u.id >= 251:
				check(u.max_hp in party.db.troops[row[2]].hp, "soldier level " + str(row))
			else:
				check(u.id in party.db.patrols[row[2]], "general region " + str(row))
	field.s.flags.chapter_six = Progress.Six.Step.HANZHONG
	field.s.flags.cao_done = true
	check(Progress.cartridge_chapter(field.s) == 6, "phase flips at Chengdu")
	party.reset()
	field.update_walk()


func crossings():
	prepare()
	field.encounters = false
	var c = ui.campaign
	for v in [
		["00", 347, 89, Vector2.RIGHT, "03"],
		["00", 356, 94, Vector2.UP, "04"],
		["54", 14, 54, Vector2.DOWN, "55"],
		["00", 212, 84, Vector2.DOWN, "67"],
		["00", 321, 119, Vector2.UP, "02"]
	]:
		app.open_map(app.by_code[v[0]])
		app.place_test(v[1], v[2])
		field.s.steps = 50
		field.s.antidote = 32
		app.route_step(v[3], v[4])
		check(c.code == v[4] and field.s.steps == 0 and field.s.antidote == 31, "transfer " + str(v))
		app.open_map(app.by_code[v[0]])
		app.place_test(v[1], v[2])
		field.s.smoke = 2
		field.s.smoke_source = 50
		app.route_step(v[3], v[4])
		check(c.code == v[4] and field.s.steps == 0 and field.s.smoke == 1, "smoke during transfer " + str(v))
		field.s.smoke = 0
		field.s.erase("smoke_source")
	field.s.chapter = 6
	field.s.flags.chapter_six = Progress.Six.Step.XISHU
	field.s.flags.meng_pass = true
	app.open_map(app.by_code["P125-18"])
	app.place_test(23, 8)
	field.s.steps = 50
	app.walk(Vector2.UP, app.step_seconds(), 1)
	check(field.s.steps == 0 and Vector2i(app.pos / 16) == Vector2i(23, 7), "Meng Da room")
	app.walk(Vector2.DOWN, app.step_seconds(), 1)
	check(field.s.steps == 1 and Vector2i(app.pos / 16) == Vector2i(23, 8), "outside room")
	field.s.steps = 39
	app.open_map(app.index, false, -1, true, true)
	check(field.s.steps == 39, "no reset on redraw")
	app.open_map(app.by_code["00"])
	app.place_test(347, 89)
	field.s.steps = 64
	field.s.flags.luoyang_rest = true
	var state: int = party.rng.state
	check(not field.fight.encounter(party, app) and state == party.rng.state, "end scene bypass")
	field.s.flags.erase("luoyang_rest")
	field.s.smoke = 1
	check(not field.fight.encounter(party, app) and state == party.rng.state, "smoke bypass")
	field.s.smoke = 0
	field.s.steps = 7
	check(not field.fight.encounter(party, app) and state == party.rng.state, "first seven steps")
	field.s.steps = 8
	field.fight.encounter(party, app)
	check(state != party.rng.state, "first possible roll on eighth step")


func saved_counters():
	prepare()
	app.open_map(app.by_code["00"])
	app.place_test(347, 89)
	for n in [0, 1, 7, 8, 39, 63, 64]:
		field.s.steps = n
		field.s.smoke = 17
		field.s.smoke_source = 50
		field.s.antidote = 46
		check(field.records.write(14), "write counters " + str(n))
		for attempt in 2:
			field.s.steps = 0
			field.s.smoke = 0
			field.s.antidote = 0
			field.s.erase("smoke_source")
			check(field.records.restore(14), "restore counters " + str(n))
			check(
				(
					field.s.steps == n
					and field.s.smoke == 17
					and field.s.get("smoke_source") == 50
					and field.s.antidote == 46
				),
				"preserve counters " + str(n)
			)
	field.records.erase(14)


func walk_timers():
	prepare()
	app.open_map(app.by_code["00"])
	app.place_test(347, 89)
	cast(49)
	field.close()
	cast(50)
	field.close()
	field.encounters = true
	for i in range(1, 130):
		if app.gate_delay > 0:
			app.walk(Vector2.ZERO, app.gate_delay + 1. / 60., 1)
		var before: int = party.rng.state
		if i == 72:
			field.encounters = false
		app.walk(Vector2.UP if i % 2 else Vector2.DOWN, app.step_seconds(), 1)
		if i in [1, 2, 63, 64, 65, 66, 71, 128, 129]:
			print(
				"WALK ",
				i,
				" pos=",
				app.pos / 16,
				" steps=",
				field.s.steps,
				" smoke=",
				field.s.smoke,
				" guard=",
				field.s.antidote,
				" ui=",
				ui.mode
			)
		check(Vector2i(app.pos / 16) == Vector2i(347, 89 - (i % 2)), "step " + str(i))
		if i in [64, 128]:
			check(ui.mode == ui.Mode.TALK, "expiry " + str(i))
			finish_text()
		check(
			not ui.busy() and field.s.smoke == maxi(64 - i, 0) and field.s.antidote == maxi(128 - i, 0),
			"timers " + str(i)
		)
		check(field.s.steps == clampi(i - 64, 0, 64), "accumulator " + str(i))
		if i < 72:
			check(party.rng.state == before, "protected rolls " + str(i))
	app.place_test(347, 89)
	field.s.steps = 63
	field.s.smoke = 1
	field.s.smoke_source = 50
	field.s.antidote = 1
	app.walk(Vector2.RIGHT, app.step_seconds(), 1)
	check(ui.mode == ui.Mode.TALK and app.index == 0, "expired on entrance")
	finish_text()
	check(
		not ui.busy() and app.maps[app.index].code == "03" and field.s.steps == 0,
		"one transfer after both expiries"
	)
	check(not field.s.smoke and not field.s.antidote, "no timers after door")


func retreat_maps():
	for e in app.maps:
		prepare()
		var enabled: bool = Formation.allows_exit(int(e.source))
		app.open_map(app.by_code[e.code])
		app.history = [[0, Vector2(137.5, 125.5) * 16, Vector2.DOWN]]
		field.s.steps = 36
		field.s.smoke = 17
		field.s.antidote = 65
		cast(51)
		if enabled:
			check(
				app.index == 0 and app.history.is_empty() and party.state.spent == 8 and field.s.steps == 0,
				"successful exit " + e.code
			)
		else:
			check(
				(
					app.maps[app.index].code == e.code
					and app.history.size() == 1
					and party.state.spent == 0
					and field.s.steps == 36
				),
				"blocked exit " + e.code
			)
		check(field.s.smoke == 17 and field.s.antidote == 65, "timers preserved " + e.code)
		field.close()
	print("CAST maps=", app.maps.size())


func run():
	AudioServer.set_bus_mute(0, true)
	load_game()
	await process_frame
	ui.xuzhou()
	ui.change(ui.Mode.FIELD)
	field.encounters = false
	var reference := CASES
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--reference="):
			reference = arg.trim_prefix("--reference=")
	if not FileAccess.file_exists(reference):
		printerr("FAIL 缺少野外巡逻样本")
		quit(1)
		return
	var original: Dictionary = party.integers(JSON.parse_string(FileAccess.get_file_as_string(reference)))
	compare_original(original)
	regions()
	crossings()
	saved_counters()
	walk_timers()
	retreat_maps()
	print("FIELD PATROL checks=", checks, " failures=", failed)
	app.queue_free()
	await process_frame
	quit(int(failed > 0))
