extends "res://tools/check_chapter_four.gd"
## 对照日版 $F572 逐格验证 15 条航线，以及途中烟遁和杀毒到期。
const Five = preload("res://game/story/chapter_five.gd")
const Six = preload("res://game/story/chapter_six.gd")
const JP := "res://build/fc2-run/jp/ships/"
var report := {}


func cross(n: int, timed := false):
	if failures:
		return
	var ferry = c.ferry
	var start: Vector2i = ferry.source(n)
	var dest: Vector2i = ferry.destination(n)
	var name := str(n) + ("-timers" if timed else "")
	var sample: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(JP + name + ".json"))
	var origin: int = sample.events[0][1]
	var duration: int = int(sample.events[2][1]) - origin
	var steps: Array = sample.steps
	var expected := 0
	f.s.smoke = 7 if timed else 0
	f.s.smoke_source = 50
	f.s.antidote = 10 if timed else 0
	warp("00", start.x, start.y)
	f.s.steps = 0
	check(n == 1 or c.ferry_route() == n, "route " + str(n))
	check(not c.board_if_ready(-ferry.outward[start]), "only towards ship")
	var d: Vector2 = ferry.outward[start]
	# 真实纵队上船，第一位进船后队尾还要依次走到水面。
	for i in range(1, 3):
		app.spots[i] = app.pos - d * 16 * i
	walk(Vector2i(d))
	check(ferry.sailing and ui.mode == ui.Mode.SAIL and ferry.number == n, "sail " + name)
	if failures:
		return
	var record := {steps = [], notices = [], fade = [], land = []}
	var elapsed := 0
	var jumps := 0
	for frame in duration + 1:
		if ferry.waiting:
			break
		var before: Vector2 = app.pos
		c.advance_ferry(1. / 60.)
		elapsed += 1
		var delta: Vector2 = app.pos - before
		if frame < 48:
			check(app.pos == ferry.dock - d * maxi(0, 15 - frame), "approach " + str(frame))
			for i in 3:
				check(
					app.spots[i] == ferry.dock - d * maxi(0, 16 * (i + 1) - frame - 1),
					"follow " + str([i, frame])
				)
				check(app.party_member_visible(i) == (frame < 16 * (i + 1) - 1), "gather " + str([i, frame]))
			check((app.bgm.current_track == 0x12) == (frame == 47), "track " + str(frame))
		elif delta.length() > 1000.:
			check(
				n in [12, 13] and cell() == (Vector2i(58, 336) if n == 12 else Vector2i(425, 148)),
				"FC sea door"
			)
			check(ui.shade.color.a == 1., "move only on black")
			app.refresh()
			check(app.island_view == (n == 12), "sea door display " + str(n))
			check(
				(
					app.visual_grid.get_pixelv(cell()).r8 == 0x64
					and app.visual_grid.get_pixelv(cell()) == app.grid.get_pixelv(cell())
				),
				"original sea door on arrival"
			)
			check((app.visual_grid.get_pixel(214, 23).r8 == 0x50) == (n == 12), "no mainland on island")
			check(app.paper.city.grid.get_data() == app.visual_grid.get_data(), "projected terrain")
			jumps += 1
		elif not delta.is_zero_approx():
			check(delta.length() == 2. and delta.x * delta.y == 0., "8 frames per tile " + str(n))
		else:
			check(n in [12, 13, 14, 15], "unexpected stop " + name)
		if ui.shade.color.a == 1.:
			record.fade.append(elapsed)
		if failures:
			return
		if (
			(not timed and elapsed == int(steps[expected][0]) - origin)
			or (timed and (elapsed == 16 or (elapsed > 48 and elapsed % 8 == 0)))
		):
			var row: Array = steps[expected]
			check(
				cell() == Vector2i(row[1], row[2]) and app.grid.get_pixelv(cell()).g8 in [9, 10],
				"JP step " + str(expected)
			)
			check(
				(
					f.s.steps == int(row[3])
					and f.s.smoke == int(row[4])
					and f.s.antidote == maxi(0, int(row[5]) - 1)
				),
				"march counters " + str([n, expected, f.s.steps, row])
			)
			record.steps.append([elapsed, cell().x, cell().y, f.s.steps, f.s.smoke, f.s.antidote])
			expected += 1
		if ui.mode == ui.Mode.TALK:
			check(timed and c.actions.front()[0] == "sail", "notice in transit")
			record.notices.append(expected)
			for t in 10:
				if ui.mode != ui.Mode.TALK:
					break
				key(KEY_Z)
			check(ui.mode == ui.Mode.SAIL, "resume same ship")
		if failures:
			return
	check(expected == steps.size() - 1 and record.notices == ([7, 10] if timed else []), "all steps " + name)
	check(timed or elapsed == duration, "duration " + str([n, elapsed, duration]))
	check(jumps == int(n in [12, 13]), "sea switch count")
	check(ferry.waiting and app.pos == ferry.berth and ferry.visible, "berth " + name)
	check(not app.get_node("Overlay/Caption").visible, "no hint")
	key(KEY_Z)
	key(KEY_X)
	for wrong in DIRS:
		if Vector2(wrong) != ferry.ashore:
			c.advance_ferry(1. / 60., Vector2(wrong))
	check(ferry.waiting and not ferry.walking_off and app.pos == ferry.berth, "stay onboard")
	var restore := int(sample.events[4][1]) - int(sample.events[3][1])
	var walking := int(steps.back()[0]) - int(sample.events[4][1])
	for i in restore + walking:
		c.advance_ferry(1. / 60., ferry.ashore if i == 0 or not timed else Vector2.ZERO)
		check(
			app.pos == ferry.berth + ferry.ashore * maxi(0, i + 1 - restore) and app.party_member_visible(0),
			"disembark " + name
		)
		record.land.append([i + 1, roundi(app.pos.distance_to(ferry.berth))])
	check(not ferry.sailing and cell() == dest and ui.mode == ui.Mode.FIELD, "land " + name)
	check(app.grid.get_pixelv(dest).g8 < 9 and app.bgm.current_track != 0x12, "walkable")
	check(f.s.steps == int(steps.back()[3]) and f.s.steps == 1, "disembark step")
	record.ticks = elapsed
	report[name] = record
	print("SAIL ", name, " ", start, " -> ", dest, " ", elapsed, "f")


func run():
	app = load("res://game/main.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	root.add_child(app)
	app.set_process(false)
	ui = app.front
	ui.field.records.folder = "user://qa_ferries"
	c = ui.campaign
	f = ui.field
	army = f.army
	f.fast_text = true
	f.encounters = false
	await process_frame
	ui.xuzhou()
	ui.change(ui.Mode.FIELD)
	inject([2, 3, 8, 11], 20)
	f.update_walk()
	var fl: Dictionary = f.s.flags
	f.s.chapter = 1
	fl.chapter_one = ChapterOne.Step.FERRY
	cross(1)
	f.s.chapter = 2
	fl.chapter_two = Two.Step.AUDIENCE
	c.roster.join(32)
	cross(2)
	fl.chapter_two_view = "guan"
	fl.chapter_two = Two.Step.FERRY
	cross(5)
	f.s.chapter = 4
	fl.chapter_four = Step.TASKS
	cross(10)
	fl.chapter_four = Step.WIND
	check(not c.board_if_ready(Vector2.UP), "no island before 24A")
	fl.heard_island = true
	cross(12)
	check(not c.board_if_ready(Vector2.DOWN), "no return without book")
	fl.witch_done = true
	cross(13)
	fl.chapter_four = Step.ARROWS
	fl.powder_done = true
	cross(11)
	f.s.chapter = 5
	fl.chapter_five = Five.Step.XIANGYANG
	cross(14)
	cross(15)
	f.s.chapter = 6
	fl.chapter_six = Six.Step.SHU
	check(c.ferry_route() != 16, "no ship before Fa Zheng")
	fl.sent_done = true
	cross(16)
	fl.rein_done = true
	fl.chapter_six = Six.Step.YAN
	cross(17)
	fl.chapter_six = Six.Step.JIETING
	fl.done_99 = true
	cross(29)
	cross(30)
	cross(29, true)
	fl.chapter_six = Six.Step.LAST
	fl.bagua_done = true
	check(c.ferry_route() != 32, "stone maze clue does not move Zhang Liao's ferry")
	fl.halberd = true
	cross(32)
	cross(33)
	if not failures:
		var file := FileAccess.open("res://build/fc2-run/ships.json", FileAccess.WRITE)
		file.store_string(JSON.stringify(report))
		file.close()
	print("FERRIES ", checks, " checks, ", failures, " failures")
	app.queue_free()
	await process_frame
	quit(int(failures > 0))
