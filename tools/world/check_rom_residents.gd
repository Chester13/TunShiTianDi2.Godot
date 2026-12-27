extends SceneTree
## 对给定剧情快照分别执行显隐条件、读图和原地刷新。预期名单只在外部 ROM 探针中计算。
const AUDIT = "res://build/npc-rom-audit/"
const KEYS = [
	"", "chapter_one", "chapter_two", "chapter_three", "chapter_four", "chapter_five", "chapter_six"
]
var app
var c
var f
var p
var errors := 0
var changes := 0
var scans := 0


func _initialize():
	call_deferred("run")


func check(ok: bool, info: String):
	if not ok:
		errors += 1
		if errors <= 12:
			push_error(info)


func snapshot(sample: Dictionary):
	# 每个样本是一次新的报捷。保留同一事件中的站位，不能跨独立剧情复用上一名使者的落点。
	p.summons_stop = Vector2i(-1, -1)
	f.army.reset(true)
	f.s.chapter = int(sample.ch)
	f.s.flags = {}
	for name in sample.flags:
		f.s.flags[name] = true
	if f.s.chapter == 2:
		f.s.flags.chapter_two_view = sample.view
	var steps := [{}, c.Step, c.Two.Step, c.Three.Step, c.Four.Step, c.Five.Step, c.Six.Step]
	f.s.flags[KEYS[f.s.chapter]] = steps[f.s.chapter][sample.stage]
	for id in sample.party:
		c.roster.join(int(id))
	if 1.0 not in sample.party:
		c.roster.leave([1])
	for item in sample.items:
		check(c.roster.give(int(item)), "give " + str(item))
	check(c.step >= 0, "unexpected preview mode")


func prepare_cue(sample: Dictionary):
	p.cue = sample.get("cue", "")
	var hero: Array = sample.get("hero", [7, 6])
	app.pos = Vector2(hero[0], hero[1]) * 16 + Vector2(8, 8)
	app.form_up(Vector2.UP, true)
	app.spots[2].x = float(sample.get("third_column", hero[0])) * 16. + 8.


func enact(e: Dictionary, sample: Dictionary):
	# 开场和辞行走现有运动控制器。记录刚调入的首帧，轨迹另由 check_chapter_one 验证。
	var cue: String = sample.get("cue", "")
	if cue == "gate":
		p.meet_at_gate(app)
	if cue in ["zhu", "lu_zhao"]:
		check(c.motion.depart(app, 258 if cue == "zhu" else 259), "start departure")
		check((p.by_role(258) == null) != (p.by_role(259) == null), "two envoys on one cell")


func active(e: Dictionary) -> Dictionary:
	var list := {}
	for a in p.active:
		var cell := Vector2i(a.home / 16) + Vector2i(e.origin[0], e.origin[1])
		list[str(a.id)] = [cell.x, cell.y]
	return list


func scan(e: Dictionary) -> Dictionary:
	var result := {}
	var used := {}
	var loaded: Dictionary = p.layout(app, e.code)
	var staged: Dictionary = p.Cues.actors(p.cue, e.code, Vector2i(app.pos / 16), int(app.spots[2].x / 16))
	for key in staged:
		var target: Vector2i = staged[key] + Vector2i(e.origin[0], e.origin[1])
		check(not used.has(target), "cue overlaps " + e.code)
		used[target] = key
		result[str(key)] = [target.x, target.y]
	for idx in p.book.rooms.get(e.code, []):
		var row: Dictionary = p.cast[int(idx)]
		if result.has(str(int(idx))) or not p.eligible(app, e.code, row, int(idx), loaded):
			continue
		var coord := Vector2i(row.get("field_x", row.x), row.get("field_y", row.y))
		check(not used.has(coord), "double booking %s %s %s %s" % [c.chapter, c.step, e.code, coord])
		used[coord] = idx
		result[str(int(idx))] = [coord.x, coord.y]
	return result


func run():
	var base := AUDIT
	if OS.get_cmdline_user_args().size():
		base = OS.get_cmdline_user_args()[0].trim_suffix("/") + "/"
	var input = JSON.parse_string(FileAccess.get_file_as_string(base + "cases.json"))
	if not input is Array or input.is_empty():
		push_error("Generate ROM cases first")
		quit(1)
		return
	app = load("res://game/main.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	root.add_child(app)
	await process_frame
	app.set_process(false)
	c = app.front.campaign
	f = c.field
	# 取样会反复重建队伍，不能把图鉴写入只读资源包。
	f.records.folder = "user://qa_rom_residents"
	p = app.people
	app.history.clear()
	app.open_map(app.by_code["00"])
	var output := []
	var members := {}
	for e in app.maps:
		p.reset(app, e)
		var previous := {}
		for i in input.size():
			var sample: Dictionary = input[i]
			if not e.code in sample.rooms:
				continue
			snapshot(sample)
			prepare_cue(sample)
			var expected := scan(e)
			p.sync_story(app, e.code)
			check(
				active(e) == expected, "refresh %s %s %s vs %s" % [e.code, sample.label, active(e), expected]
			)
			enact(e, sample)
			var actual := active(e)
			if sample.get("cue", "") == "summons":
				var origin: Vector2 = app.pos
				app.pos.x += 16 if int(origin.x / 16) < 8 else -16
				p.sync_story(app, e.code)
				check(active(e) == actual, "messenger followed leader " + sample.label)
				app.pos = origin
			if previous != actual:
				changes += 1
			previous = actual
			p.reset(app, e)
			if sample.get("cue", "") != "":
				prepare_cue(sample)
				p.sync_story(app, e.code)
				enact(e, sample)
			check(active(e) == actual, "reload differs %s %s" % [e.code, sample.label])
			if c.motion.departing:
				c.motion.advance_departure(app, 2.)
			output.append([i, e.code, actual])
			scans += 1
			for key in actual:
				members[key] = true
	var file = FileAccess.open(base + "observed.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(output))
	file.close()
	print(
		"ROM CAST maps=",
		app.maps.size(),
		" views/states=",
		scans,
		" changes=",
		changes,
		" distinct=",
		members.size(),
		" errors=",
		errors
	)
	app.queue_free()
	await process_frame
	await process_frame
	quit(int(errors > 0))
