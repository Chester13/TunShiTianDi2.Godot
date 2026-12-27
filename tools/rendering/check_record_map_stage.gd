extends "res://tools/check_chapter_six.gd"
## 分镜和实机都从地图装载入口检查。原卡槽位 13 是报信兵，角色号为 285。
const Capture = preload("res://tools/support/record_map_stage.gd")


func present(role: int) -> int:
	var n := 0
	for actor in app.people.active:
		if int(actor.data.id) == role:
			n += 1
	return n


func check_shots():
	for code in ["00", "01", "02", "03", "0D", "05", "0F", "28", "0C", "68", "8C", "09", "39", "67"]:
		army.reset()
		Capture.field(c, code)
		check(c.step >= 0, "capture has a story stage")
		app.open_map(app.by_code[code])
		for refresh in 2:
			check(present(285) == 0, "no waiting courier")
			if code == "02":
				check(present(3) == 0 and present(7) == 0 and present(241) == 0, "Xu city guest timing")
				check(present(257) == 1 and present(326) == 2, "Xu city residents retained")
			if code in ["00", "01"]:
				check(present(258) == 0 and present(259) == 0, "escorts wait off stage")
				check(present(25) == 1 and present(23) == 0, "first target only")
			if code == "05":
				check(present(182) == 0 and present(183) == 0, "no defeated brothers")
				check(present(138) == 1 and present(145) == 1 and present(167) == 1, "Cao Ren awaits")
			app.people.sync_story(app, code)
	for shot in ["charge", "march"]:
		army.reset(true)
		f.s.chapter = 6
		Capture.field(c, "00", shot)
		check(c.step == Step.WEI and f.s.flags.get("lu_report", false), "after dispatch")
		app.open_map(app.by_code["00"])
		check(
			present(285) == 0 and present(289) == 0 and present(290) == 0, "late army has no waiting actors"
		)
		check(not app.people.occupied(Vector2(200.5, 38.5) * 16), "no invisible obstruction")
	# 旧录制可把同地图的四段素材连着拍，也可只重拍任意一段。
	for take in [["march", 6], ["baima", 2], ["saileast", 4], ["map", 1], ["march", 6]]:
		Capture.standalone(c, "00", take[0])
		check(c.chapter == take[1] and c.step >= 0, "each take has its own chapter")
		check(f.s.flags.get("lu_report", false) == (take[0] == "march"), "report flag belongs to this take")
		app.open_map(app.by_code["00"])
		check(present(285) == 0, "no courier on another take")


func check_valley():
	inject([8, 11, 123, 4, 6], 99)
	f.s.chapter = 6
	f.s.flags.merge(
		{
			"chapter_six": Step.JIETING,
			"cao_done": true,
			"lu_reached": true,
			"done_111": true,
			"north_done": true,
			"bo_done": true,
			"jiangwei_done": true,
			"hanzhong_returned": true
		},
		true
	)
	c.roster.sync_story()
	f.s.advisor = 8
	f.update_walk()
	var prior: Dictionary = f.s.duplicate(true)
	Capture.field(c, "00", "charge")
	check(f.s == prior, "a real campaign always takes priority")
	warp("00", 200, 44)
	check(not ui.busy() and present(285) == 0, "empty valley before battle")
	record(1)
	check(present(285) == 0, "empty valley after reload")
	if failures:
		return
	walk(Vector2i.DOWN)
	check(ui.mode == ui.Mode.ENCOUNTER and ui.wipe.group == 112, "Cao Cao trigger")
	check(present(285) == 0, "no soldier at battle transition")
	if failures:
		return
	# 只检查这一战的地图交接。胜负与求雨另由 check_story_forks 的 valley 路线覆盖。
	ui.change(ui.Mode.FIELD)
	c.after_battle(112, "win")
	check(c.step == Step.WEI and app.people.cue == "report", "victory dispatches a messenger")
	check(present(285) == 1, "exactly one messenger enters")
	var messenger = app.people.by_role(285)
	if not messenger:
		return
	var first := Vector2i(messenger.at / 16.)
	var spoke := false
	var left := false
	for tick in 600:
		check(present(285) <= 1, "unique courier during entry and exit")
		if ui.mode == ui.Mode.TALK:
			if not spoke:
				spoke = true
				check(
					present(285) == 1 and Vector2i(messenger.at / 16.) == cell() + Vector2i.UP * 3,
					"report stop"
				)
				check("鲁城" in "".join(ui.pages), "destination in report")
			key(KEY_Z)
		elif not ui.busy():
			break
		if spoke and present(285) == 1 and Vector2i(messenger.at / 16.).y < cell().y - 3:
			left = true
		ui.advance(1. / 60.)
	check(first.y < cell().y - 3 and spoke and left, "messenger walked in, spoke and walked away")
	check(
		not ui.busy() and present(285) == 0 and f.s.flags.get("lu_report", false),
		"free control and empty valley"
	)
	if failures:
		return
	record(2)
	check(present(285) == 0, "no courier after reloading report")
	for code in ["01", "00"]:
		warp(code, 200, 45)
		app.people.sync_story(app, code)
		check(not ui.busy() and present(285) == 0, "no second visit")
	print("HULU REPORT ", first, " -> ", Vector2i(200, 42), " -> off screen")


func run():
	app = load("res://game/main.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	root.add_child(app)
	app.set_process(false)
	ui = app.front
	c = ui.campaign
	f = ui.field
	army = f.army
	f.records.folder = "user://capture_actor_test_" + str(OS.get_process_id())
	f.fast_text = true
	f.encounters = false
	await process_frame
	ui.change(ui.Mode.FIELD)
	check_shots()
	if not failures:
		check_valley()
	print("CAPTURE CAST ", checks, " checks, ", failures, " failures")
	app.queue_free()
	await process_frame
	await process_frame
	quit(int(failures > 0))
