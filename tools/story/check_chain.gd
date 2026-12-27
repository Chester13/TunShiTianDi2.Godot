extends SceneTree
## 章节连续回归：单会话从真实新游戏开局，经五道开章门递进到六章终幕。
## 各章玩法细节由 check_chapter_one..six 覆盖；本脚本验证跨章状态交接、
## 结局触发、以及通关后存读档与败北归位在连续 flag 下仍然成立。
const ChapterOne = preload("res://game/story/chapter_one.gd")
const Two = preload("res://game/story/chapter_two.gd")
const Three = preload("res://game/story/chapter_three.gd")
const Four = preload("res://game/story/chapter_four.gd")
const Five = preload("res://game/story/chapter_five.gd")
const Six = preload("res://game/story/chapter_six.gd")
const DIRS = [Vector2i.DOWN, Vector2i.UP, Vector2i.RIGHT, Vector2i.LEFT]
var app
var ui
var c
var f
var army
var failures := 0
var checks := 0


func check(value: bool, label: String):
	checks += 1
	if not value:
		failures += 1
		printerr(
			"FAIL ",
			label,
			" ",
			c.code,
			" ",
			cell(),
			" chapter=",
			f.s.chapter,
			" step=",
			c.step,
			" mode=",
			ui.mode
		)


func cell() -> Vector2i:
	return Vector2i(app.pos / 16)


func key(code: Key):
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	app._input(ev)


func warp(map_code: String, x: int, y: int):
	app.open_map(app.by_code[map_code])
	app.pos = Vector2(x, y) * 16 + Vector2(8, 8)
	app.form_up(Vector2.UP)
	c.arrived("", false)
	drain()


func walk(d: Vector2i):
	app.gate_delay = 0.
	app.walk(Vector2(d), app.step_seconds(), 1)


func route(to: Vector2i, beside := false) -> Array:
	var start := cell()
	var queue := [start]
	var prev := {start: start}
	var head := 0
	var origin := Vector2i(app.people.origin)
	while head < queue.size():
		var p: Vector2i = queue[head]
		head += 1
		if (p == to and not beside) or (beside and p.distance_squared_to(to) == 1):
			var out := []
			while p != start:
				out.push_front(p - prev[p])
				p = prev[p]
			return out
		for d: Vector2i in DIRS:
			var q := p + d
			if prev.has(q):
				continue
			if q != to or beside:
				var point := Vector2(q) * 16 + Vector2(8, 8)
				if not app.valid(point) or app.people.occupied(point):
					continue
				if app.grid.get_pixelv(q).g8 >= 8 or app.doors.has(q + origin):
					continue
			prev[q] = p
			queue.append(q)
	if not prev.has(to):
		var reasons := []
		for d: Vector2i in DIRS:
			var q: Vector2i = to + d
			var point := Vector2(q) * 16 + Vector2(8, 8)
			reasons.append(
				[
					q,
					"v=",
					app.valid(point),
					"o=",
					app.people.occupied(point),
					"g=",
					app.grid.get_pixelv(q).g8,
					"d=",
					app.doors.has(q + origin),
					"seen=",
					prev.has(q)
				]
			)
		print("DBG route ", str(start), "->", str(to), " visited=", queue.size(), " reasons=", reasons)
	check(false, "no route " + str(to))
	return []


func go(x: int, y: int, beside := false):
	if failures:
		return
	var dest := Vector2i(x, y)
	var code: String = c.code
	for d in route(dest, beside):
		if ui.busy():
			break
		var before := cell()
		walk(d)
		if code != c.code or ui.busy():
			break
		if before == cell():
			check(false, "blocked " + str(d) + " toward " + str(dest))
			break
	drain()


func drain():
	for tick in 900:
		if ui.mode == ui.Mode.APPROACH:
			approach()
		if ui.mode != ui.Mode.TALK and not ui.busy():
			return
		if ui.mode == ui.Mode.TALK:
			key(KEY_Z)
		ui.advance(1. / 60.)
		if f.combat:
			f.advance(3.)


func approach():
	for tick in 480:
		if ui.mode != ui.Mode.APPROACH:
			return
		ui.advance(1. / 60.)


func pages():
	for i in 80:
		if ui.mode == ui.Mode.APPROACH:
			approach()
		if ui.mode != ui.Mode.TALK:
			return
		key(KEY_Z)
	if ui.mode == ui.Mode.TALK:
		check(false, "dialogue loop")


func roster(ids: Array):
	f.s.level = 99
	for id in ids:
		if id in f.s.order or id in f.s.reserve:
			continue
		f.s.order.append(id)
		f.s.members[str(id)] = {"hp": f.army.maximum(id), "bag": []}
	topup()


func topup():
	for id in f.s.order + f.s.reserve:
		f.army.member(id).hp = f.army.maximum(id)


func flow():
	# —— 真实新游戏（标题和主页各确认一次，再读完开场）——
	AudioServer.set_bus_mute(0, true)
	app = load("res://game/main.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	root.add_child(app)
	app.set_process(false)
	ui = app.front
	c = ui.campaign
	f = ui.field
	army = f.army
	f.fast_text = true
	f.encounters = false
	f.records.folder = "user://chain_test_" + str(OS.get_process_id())
	army.rng.seed = 20261224
	key(KEY_ENTER)
	key(KEY_ENTER)
	preload("res://tools/support/dialogue_steps.gd").opening(ui)
	check(c.code == "0D" and f.s.chapter == 1 and c.step == ChapterOne.Step.AUDIENCE, "new game begins")
	check(ui.mode == ui.Mode.TALK and ui.portrait.accessibility_name == "皇帝", "imperial audience")
	pages()
	# —— 一章完结：州城辞行后入冀州大殿开二章（真实走门）——
	f.s.flags.chapter_one = ChapterOne.Step.COMPLETE
	roster([2, 3, 7])
	f.s.flags.chapter_two_liu = {"order": [1], "reserve": [], "members": {}}
	app.open_map(app.by_code["10"])
	app.pos = Vector2(16, 16) * 16 + Vector2(8, 8)
	app.form_up(Vector2.UP)
	c.arrived("", false)
	drain()
	check(not f.s.flags.has("chapter_two"), "chapter two not armed on the street")
	check(c.code == "10", "on Jizhou street")
	# 步行到街内门格 (16,8)：真实行军穿门 → arrived 触发开章。
	go(16, 8)
	check(c.code == "16", "walked into Jizhou hall")
	check(f.s.chapter == 2 and c.step == Two.Step.AUDIENCE, "chapter two begins")
	check(f.s.order == [1, 7] and c.view == "liu", "Liu Bei and Chen Deng enter Jizhou")
	check(f.s.flags.has("left_gear"), "parting gear stored")
	check(c.goal() != "", "chapter two goal shown")
	# —— 二章完结：进荆州城开三章 ——
	f.s.flags.chapter_two = Two.Step.COMPLETE
	f.s.flags.chapter_two_view = "liu"
	roster([2, 3, 7, 9, 11, 12])
	warp("1C", 31, 28)
	check(f.s.chapter == 3 and c.step == Three.Step.REBELS, "chapter three begins")
	check(c.view == "liu", "view stays liu")
	# —— 三章博望大捷：入殿急报开四章 ——
	f.s.flags.chapter_three = Three.Step.COMPLETE
	roster([2, 3, 7, 9, 11, 12])
	warp("05", 5, 59)
	check(f.s.chapter == 4 and c.step == Four.Step.DEATH, "chapter four begins")
	# —— 四章赤壁军法：入房借荆州开五章 ——
	f.s.flags.chapter_four = Four.Step.COMPLETE
	warp("05", 5, 59)
	check(f.s.chapter == 5 and c.step == Five.Step.TALLY, "chapter five begins")
	# —— 五章新野会盟：入殿水镜荐凤雏开六章 ——
	f.s.chapter = 5
	f.s.flags.chapter_five = Five.Step.COMPLETE
	warp("05", 5, 59)
	check(f.s.chapter == 6 and c.step == Six.Step.PANGTONG, "chapter six begins")
	# —— 六章终幕：洛阳大殿拜见刘备 ——
	f.s.flags.chapter_six = Six.Step.EPILOG
	f.s.flags.luoyang_rest = true
	roster([2, 3, 7, 9, 11, 12, 15])
	warp("8C", 24, 43)
	check(int(f.s.flags.recovery) == 4, "$ABD6 registers Luoyang before the audience")
	warp("9A", 7, 6)
	check(not ui.busy(), "no auto ending on entry")
	app.facing[0] = Vector2.UP
	key(KEY_Z)
	pages()
	check(f.s.flags.get("end_done", false) and c.step == Six.Step.COMPLETE, "grand reunion")
	check(ui.mode == ui.Mode.ENDING, "ending follows final speech")
	if ui.mode == ui.Mode.ENDING:
		ui.advance(170.)
	check(Six.valid_party(f.s), "final party valid")
	# —— 通关后 Debug 位：再入各殿不得重放开章。——
	warp("05", 5, 59)
	check(f.s.chapter == 6 and c.step == Six.Step.COMPLETE, "no chapter re-trigger")
	check(not ui.busy(), "idle after ending")
	# 指令菜单可用，行军恢复正常。
	key(KEY_X)
	check(ui.mode == ui.Mode.COMMAND, "field menu opens")
	key(KEY_X)
	check(ui.mode == ui.Mode.FIELD, "field menu closes")
	# 通关存档 → 读回：结局标记与六章水位完整保留。
	check(f.records.write(7), "record saved")
	check(f.records.restore(7), "record restored")
	check(
		f.s.flags.get("end_done", false) and f.s.chapter == 6 and c.step == Six.Step.COMPLETE,
		"ending persists"
	)
	check(Six.valid_party(f.s), "restored party valid")
	# 终幕后的记录保留洛阳复归点。直接跳进大殿会漏掉 $ABD6 的入城登记。
	f.army.member(1).hp = 1
	c.return_after_defeat()
	drain()
	check(f.s.chapter == 6 and c.step == Six.Step.COMPLETE, "defeat keeps ending state")
	check(
		c.code == "9A" and cell() == Vector2i(7, 6) and f.s.flags.recovery == 4, "defeat respawn at Luoyang"
	)
	print("CHAIN ", checks, " checks, ", failures, " failures")
	if failures:
		quit(1)
	else:
		quit(0)


func _initialize():
	call_deferred("run")


func run():
	flow()
