extends "res://tools/world/check_resident_dialogue.gd"
## 先给同一份 6502 输入，再换成游戏记录里的任务、队伍和道具。
var loader := preload("res://game/story/resident_placement.gd").new()


func entries():
	var path := SOURCE + "entry-tests.json"
	if not FileAccess.file_exists(path):
		check(false, "缺少进图分支样本")
		return
	var tests: Array = JSON.parse_string(FileAccess.get_file_as_string(path))
	var seen := {}
	for v in tests:
		var state := {
			"ram": v[2].duplicate(), "items": v[3].map(func(k): return int(k)), "active": {}, "page": {}
		}
		for key in state.ram:
			state.ram[key] = int(state.ram[key])
		var expected: Dictionary = state.ram.duplicate()
		for x in range(3, 16):
			expected[str(0x500 + x)] = 128
			expected[str(0x590 + x)] = 6 + x
			state.active[x] = 128
			state.page[x] = 6 + x
		for row in v[4]:
			expected[str(int(row[0]))] = int(row[1])
		loader.apply_entry(script_rules, v[0], int(v[1]), state, {})
		for x in range(3, 16):
			state.ram[str(0x500 + x)] = int(state.active[x])
			state.ram[str(0x590 + x)] = int(state.page[x])
		seen[v[0]] = true
		check(state.ram == expected, "PRG " + v[0] + " branch " + v[5] + " entry effects")
	check(seen.size() == loader.data.rules.size(), "all placement callbacks")
	print("ENTRY ", seen.size(), " routines ", tests.size(), " branches")


func returns():
	var tests: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SOURCE + "access-tests.json"))
	check(tests.returns.size() == 54, "all return states")
	for v in tests.returns:
		var start: Array = v.start
		var ram: Dictionary = loader.data.initial[int(v.preset)].duplicate()
		ram.merge(v.ram, true)
		var written := {}
		loader.load_room(script_rules, int(v.site), ram, [], {}, written)
		var x := int(start[0])
		var y := int(start[1])
		var back_x := int(written.get(0x601e, x % 16)) + 16 * int(written.get(0x601f, x / 16))
		var back_y := int(written.get(0x601c, y % 15)) + 15 * int(written.get(0x601d, y / 15))
		check(back_x == int(v.end[0]) and back_y == int(v.end[1]), "JP $601C " + v.code + " " + v.condition)


func travel():
	# 同时覆盖 $634C 的胜利位与 $64 的后续开关；进入天水再走去鲁城。
	for won in [false, true]:
		for reached in [false, true]:
			stage(6, c.Six.Step.JIETING, "", [8, 11, 18])
			var fl: Dictionary = f.s.flags
			fl.done_99 = won
			fl.done_100 = reached
			fl.ferry_jie = true
			fl.ferry_east = true
			fl.halberd = true
			fl.recovery = 24
			var original := fl.duplicate(true)
			loader.room(c, 0x8e)
			check(fl == original, "preview has no travel effects")
			c.recovery.visit(c, "8E")
			check(fl.recovery == 26 and fl.ferry_jie != won, "$B9D3 Tianshui group 99")
			check(fl.get("ferry_east_off", false) == reached, "Tianshui event 64")
			if won and reached:
				check(c.ferry_route() == 29 and c.moored_port() == 11, "Jieting south")
			c.recovery.visit(c, "90")
			check(fl.recovery == 27 and fl.ferry_jie, "Lu city return boat")
			fl.tea1 = true
			fl.recovery = 28
			c.recovery.visit(c, "90")
			check(fl.recovery == 27, "Lu city before tea")
			fl.tea3 = true
			fl.recovery = 28
			c.recovery.visit(c, "90")
			check(fl.recovery == 28, "Lu city after event 6F")
			c.recovery.visit(c, "80")
			check(
				fl.recovery == 29 and c.ferry_route() == 32 and c.moored_port() == 13,
				"Changan berth after reset"
			)
	for code in ["39", "41", "38", "42", "1C"]:
		stage(5, c.Five.Step.LINGLING, "done_40", [8, 2, 3, 11, 9, 12])
		f.s.flags.ferry_fan = code not in ["41", "42"]
		c.recovery.visit(c, code)
		check(c.moored_port() == (8 if code in ["41", "42"] else 7), "Fan port " + code)
	for code in ["1D", "3B", "3C"]:
		stage(3, c.Three.Step.XINYE, "xinye_given", [1, 2, 3, 7, 9, 11, 12])
		c.recovery.visit(c, code)
		check(f.s.flags.recovery == {"1D": 7, "3B": 8, "3C": 19}[code], "Xinye entry " + code)


func evaluate():
	var tests: Array = JSON.parse_string(FileAccess.get_file_as_string(SOURCE + "placement.json"))
	var gaps := []
	var matched := 0
	var count := 0
	var steps := [{}, c.Step, c.Two.Step, c.Three.Step, c.Four.Step, c.Five.Step, c.Six.Step]
	var original: int = app.index
	for sample in tests:
		var ch := int(sample.ch)
		stage(ch, steps[ch][sample.stage], " ".join(sample.flags), sample.party.map(func(i): return int(i)))
		if ch == 2:
			f.s.flags.chapter_two_view = sample.view
		for id in sample.items:
			c.roster.give(int(id))
		app.index = app.by_code[sample.code]
		app.people.cue = sample.get("cue", "")
		app.facing[0] = Vector2.UP
		var site := int(app.maps[app.index].source)
		var expected := {}
		for id in sample.expected:
			expected[int(id)] = sample.expected[id].map(func(k): return int(k))
		var raw: Dictionary = loader.load_room(
			script_rules, site, sample.ram, sample.inputs.map(func(k): return int(k))
		)
		check(raw == expected, "6502 %s %s %s %s" % [sample.label, sample.code, raw, expected])
		var snap := loader.project(c)
		var actual: Dictionary = loader.load_room(script_rules, site, snap.ram, snap.items)
		for row in loader.data.sites.get(str(site), []):
			var i := int(row[0])
			if i < 0:
				continue
			count += 1
			var ref = expected.get(i)
			var got = actual.get(i)
			if ref == got:
				matched += 1
			else:
				var mismatch := {}
				for key in sample.ram.keys() + snap.ram.keys():
					if int(sample.ram.get(key, 0)) != int(snap.ram.get(key, 0)):
						mismatch["%x" % int(key)] = [int(sample.ram.get(key, 0)), int(snap.ram.get(key, 0))]
				gaps.append(
					[sample.label, sample.code, i, ref, got, mismatch, sample.stage, row[3], sample.ch]
				)
	app.index = original
	print(
		"PLACEMENT ",
		tests.size(),
		" rooms raw errors ",
		failures,
		", projected ",
		matched,
		"/",
		count,
		" gaps ",
		gaps.size()
	)
	var file := FileAccess.open(SOURCE + "placement-gaps.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(gaps))
	file.close()
	check(gaps.is_empty() and count > 0, "projected mismatches " + str(gaps.size()))


func run():
	app = load("res://game/main.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	root.add_child(app)
	app.set_process(false)
	ui = app.front
	c = ui.campaign
	f = ui.field
	script_rules = c.resident_dialogue
	f.fast_text = true
	f.encounters = false
	f.records.folder = "user://room_test"
	await process_frame
	for k in [KEY_ENTER, KEY_ENTER]:
		key(k)
		await process_frame
	preload("res://tools/support/dialogue_steps.gd").opening(ui, true)
	entries()
	returns()
	evaluate()
	travel()
	print("VISITS checks=", checks, " failures=", failures)
	app.queue_free()
	await process_frame
	await process_frame
	quit(1 if failures else 0)
