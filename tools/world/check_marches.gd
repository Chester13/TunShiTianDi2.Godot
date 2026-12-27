extends "res://tools/support/play_story.gd"
## 单镜头回归。用本地 ROM 探针相同的进度、领队格和交谈方向走实际对话与演出。
## 此处只记录逐帧结果。另行对照原机，避免把预期路径写死在游戏测试中。
const TARGET := {
	"cai": 136,
	"escape": 139,
	"yiji": 259,
	"tally": 220,
	"pang": 130,
	"li": 506,
	"wang": 507,
	"hua": 125,
	"med": 406,
	"courier": 472,
	"king": 463,
	"fa": 452,
	"gong": 251,
	"pangyi": 508,
	"meng": 372,
	"bow": 207
}
const KEYS := [
	"", "chapter_one", "chapter_two", "chapter_three", "chapter_four", "chapter_five", "chapter_six"
]
const OUT := "res://build/fc2-run/scenes/"
var label := ""


func prepare(data: Dictionary):
	var sample: Dictionary = data.sample
	f.army.reset(true)
	f.s.chapter = int(sample.ch)
	f.s.flags = {}
	for name in sample.flags:
		f.s.flags[name] = true
	var stages := [{}, c.Step, c.Two.Step, c.Three.Step, c.Four.Step, c.Five.Step, c.Six.Step]
	f.s.flags[KEYS[f.s.chapter]] = stages[f.s.chapter][sample.stage]
	for id in sample.party:
		c.roster.join(int(id))
	if 1.0 not in sample.party:
		c.roster.leave([1])
	for item in sample.items:
		check(c.roster.give(int(item)), "give " + str(item))
	f.s.gold = 10000
	var kind: String = data.kind
	match kind:
		"bow":
			check(c.roster.give(0x78), "bow")
			f.s.flags.done_51 = true
			f.s.flags.bow_requested = true
		"meng":
			check(c.roster.give(0x7a), "invitation")
		"li":
			check(c.roster.give(0x7b), "blood letter")
			f.s.flags.tomb_mark = true
		"hua":
			check(c.roster.give(0x7e), "doctor letter")
		"fa":
			f.s.flags.meng_done = true
			f.s.flags.map_done = true
		"escape":
			f.s.flags.death_done = true
			f.s.flags.chapter_four = c.Four.Step.YIELD
	f.update_walk()
	check(c.step >= 0, "unexpected preview mode")
	app.open_map(app.by_code[data.code])
	var here_from_rom := Vector2(data.local[0], data.local[1]) * 16 + Vector2(8, 8)
	app.pos = here_from_rom
	app.form_up(app.DOOR_FACING[int(data.face)])
	# 有些卡带分支可由代码进入，正常行走时此格有固定 NPC 或家具。单列受控测试。
	if not app.valid(here_from_rom) or app.pos != here_from_rom:
		print("SCRIPT ONLY ", label)
		app.pos = here_from_rom
		for i in 3:
			app.spots[i] = app.pos
			app.goals[i] = app.pos
			app.facing[i] = app.DOOR_FACING[int(data.face)]
	if label.ends_with("_left_behind"):
		app.spots[2].x = 104.
	if kind == "escape":
		app.people.cue = "cai_right" if label == "escape_next" else "cai"
	app.people.sync_story(app, c.code)
	app.refresh()


func revisit(cue: String, slot: int):
	if stop:
		return
	# 原机站位样本只列出在野队员。正式存档还要包含留守新野的刘备。
	if c.chapter == 6 and 1 not in f.s.order + f.s.reserve:
		c.roster.join(1)
		if 1 in f.s.order:
			f.s.order.erase(1)
			f.s.reserve.append(1)
	var matches = app.people.active.filter(func(a): return a.id == slot)
	var actor = matches.front() if matches else null
	check(actor != null and app.people.cue == cue, "visitor present " + label)
	if stop:
		return
	var square: Vector2 = actor.cell
	var facing: Vector2 = actor.face
	var hero := cell()
	for n in 2:
		check(f.records.write(8) and f.records.restore(8), "save visit " + label)
		if stop:
			return
		actor = app.people.at_cell(square)
		check(
			(
				actor
				and actor.id == slot
				and actor.face == facing
				and actor.at == square
				and actor.goal == square
			),
			"restored actor " + label
		)
		check(
			app.people.cue == cue and not ui.busy() and cell() == hero and not app.people.occupied(app.pos),
			"restored visit " + label
		)
		if stop:
			return


func attempt(data: Dictionary):
	prepare(data)
	if stop:
		return
	pathlog = FileAccess.open(OUT + "test-" + label + ".jsonl", FileAccess.WRITE)
	var slot: int = TARGET[data.kind]
	var target = app.people.at_cell(app.pos + app.facing[0] * 16)
	check(target != null and target.id == slot, "talking to " + str(slot) + " in " + label)
	if not stop:
		trace("start", label, true)
		var start_id := seq
		if label == "faright":
			# 该格正是孔明站位，输入会被同格对话拦截。这里只测指定刘备脚本的右侧分支。
			check(c.talk(slot), "start Liu Bei on right")
		else:
			action()
			if data.kind in ["meng", "hua"]:
				check_field()
				action()
		respond()
		check(seq > start_id, "missing motion in " + label)
		check(not busy(), "did not yield control " + label)
		trace("finish", label, true)
		if data.kind == "cai":
			revisit("cai_right" if label == "cai_right" else "cai", 139)
		if label == "meng_west":
			revisit("meng_west", 371)
		if data.kind == "pangyi" and not stop:
			revisit("pang_yi", 508)
			var after = app.people.by_role(95)
			var destination := Vector2i(
				6 if label == "pangyi_east" else (8 if label == "pangyi_west" else 9), 3
			)
			check(
				after != null and Vector2i(after.cell / 16) == destination and app.people.cue == "pang_yi",
				"JP $B417 final cell"
			)
			check(after != null and after.face == -app.DOOR_FACING[int(data.face)], "JP $B41E final facing")
			check(c.talk(508) and ui.pages[0] == c.text_for("468"), "JP $B425 repeat")
			respond()
	pathlog.close()
	pathlog = null
	print("CASE ", label, " scenes=", seq)


func run():
	launch()
	# 新游戏现在会主动开场。清掉献帝的对白，再把测试队伍放到各自场景。
	pages()
	detail = true
	var cases = JSON.parse_string(FileAccess.get_file_as_string(OUT + "variants.json"))
	check(cases is Dictionary and cases.size() >= 35, "generate the FC cases first")
	if stop:
		quit(1)
		return
	for name in cases:
		if stop:
			break
		if opts.size() and name not in opts:
			continue
		label = name
		attempt(cases[name])
	print("MARCHES checks=", checks, " scenes=", seq, " status=", "FAIL" if stop else "PASS")
	quit(int(stop))
