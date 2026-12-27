extends "res://tools/check_chapter_two.gd"
## 按日版 $9D76 的命中边界与 $AAAD 的两个出口分开核对。
const OUT := "res://build/fc2-run/baima/"
const REF := "res://build/fc2-run/jp/baima/"
const PROBES := ["yan", "wen", "alone", "fallen", "wen-alone", "wen-fallen", "dodge", "wen-dodge"]
var shots := false
var rows := {}


func snap(tag: String):
	if not shots:
		return
	f.queue_redraw()
	for i in 3:
		await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(OUT + tag + ".png") == OK, "capture " + tag)


func one(label: String):
	var jp: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(REF + label + ".json"))
	var id := int(jp.role)
	var lost := bool(jp.loss)
	var dodge := label.ends_with("dodge")
	ui.change(ui.Mode.FIELD)
	army.reset(true)
	f.s.level = 10
	f.s.chapter = 2
	f.s.flags = {
		"chapter_one": ChapterOne.Step.COMPLETE,
		"chapter_two": Step.AUDIENCE,
		"chapter_two_view": "liu",
		"yan_joined": true,
		"recovery": 2,
		"baima_south": true,
		"done_6": true,
		"done_7": true
	}
	if id == 33:
		f.s.flags.yan_fallen = true
		f.s.flags.wen_joined = true
	c.roster.join(7)
	c.roster.join(id)
	var team: Array = f.s.order.duplicate()
	check(team == [1, 7, id], "lineup " + label)
	for i in 3:
		army.member(team[i]).hp = mini(army.maximum(team[i]), int(jp.initial[i]))
	f.update_walk()
	warp("00", 304, 113)
	army.rng.seed = 1
	walk(Vector2i.DOWN)
	check(ui.mode == ui.Mode.ENCOUNTER and ui.wipe.group == 8, "walk into encounter " + label)
	if failures:
		return
	ui.advance(66. / 60.)
	var b = f.fight
	var front: Array = b.sides[0].map(func(u): return u.id)
	check(
		PackedInt32Array(front) == PackedInt32Array(jp.front) and b.sides[1][0].id == 14,
		"active lineup " + label
	)
	check(
		b.sides[1][0].battle_label == "" and b.sides[1][0].title == "神秘将军",
		"empty battleground name only " + label
	)
	check(
		b.sides[0].all(func(u): return u.battle_label == u.title and not u.title.is_empty()),
		"ordinary names " + label
	)
	var intro := 0
	for i in 600:
		if f.current.id == "battle_text":
			intro += 1
			if label == "wen":
				await snap(label + "-134-" + str(intro))
			key(KEY_Z)
		elif f.current.id == "siege":
			ui.advance(1. / 60.)
		else:
			break
	check(intro == (2 if jp.text[0][0] == "134" else 0), "preceding pages " + label)
	check(f.current.id == "battle", "open orders " + label + " " + str(f.current.id))
	if failures:
		return
	var rolls := []
	var enemy_turns := 0
	var allies := 0
	for turn in 4:
		if b.ended:
			break
		f.play_round()
		for step_no in 12:
			if not b.queue.size():
				break
			var actor = b.queue.front().unit
			if actor.side == 1:
				# 只控制命中随机数，保留双方行动、目标、伤害、阵亡判断和收尾。
				var miss := dodge and enemy_turns == 0
				army.rng.seed = 32 if miss else 343
				var rng_state = army.rng.state
				rolls.append(b.rand(256))
				army.rng.state = rng_state
			if not b.step():
				break
			if actor.side == 0:
				allies += 1
				continue
			if id in front:
				check(b.victim.id == id, "target " + label)
			if dodge and enemy_turns == 0:
				check(
					b.cue == 0x3d and b.ended.is_empty() and army.member(id).hp > 0,
					"miss does not remove " + label
				)
			else:
				check(b.cue == 0x22 and b.actor.crit == 5, "fifth tier critical " + label)
			enemy_turns += 1
			if b.ended:
				break
		if b.ended:
			break
		check(not b.step(), "end of turn " + label)
	check(b.ended == ("lose" if lost else "baima"), "outcome " + label + " " + str(b.ended))
	if dodge:
		var boundary: Array = jp.rolls.filter(func(r): return r[1] == 5).map(func(r): return int(r[3]))
		check(rolls == boundary and allies >= 3, "two rolls " + label + " " + str(rolls))
	if failures:
		return
	f.settle()
	var ending := 0
	if lost:
		check(f.current.id == "result" and jp.text[-1][0] == "3c", "standard defeat")
		key(KEY_Z)
	else:
		for i in 6:
			if f.current.get("id") != "battle_text":
				break
			ending += 1
			if not dodge:
				await snap(label + "-" + jp.text[-1][0] + "-" + str(ending))
			key(KEY_Z)
		check(ending == (3 if jp.text[-1][0] == "12b" else 2), "retreat speech " + label)
	check(not f.combat and not ui.busy(), "released " + label)
	check(not f.s.flags.get("baima_south", false), "fleet reset")
	if lost:
		check(c.code == "16" and cell() == Vector2i(7, 6) and app.history.size() == 2, "Jizhou audience")
		check(
			(
				f.s.order == team
				and army.member(1).hp == army.maximum(1)
				and army.member(7).hp == 0
				and army.member(id).hp == 0
			),
			"revive only Liu Bei"
		)
		check(
			(
				not f.s.flags.get("yan_fallen" if id == 32 else "wen_fallen", false)
				and not f.s.flags.get("done_8", false)
			),
			"can retry"
		)
	else:
		check(
			(
				c.code == "00"
				and cell() == Vector2i(319, 21)
				and f.s.order == [1, 7]
				and not f.s.members.has(str(id))
			),
			"guest left"
		)
		check(f.s.flags.get("yan_fallen" if id == 32 else "wen_fallen", false), "report death")
	rows[label] = {
		"role": id,
		"front": front,
		"rolls": rolls,
		"ally_actions": allies,
		"result": b.ended,
		"intro": intro,
		"speech": ending,
		"where": [c.code, cell().x, cell().y],
		"party": f.s.order.duplicate()
	}
	print("BAIMA ", label, " ", rows[label])


func run():
	AudioServer.set_bus_mute(0, true)
	app = load("res://game/main.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	root.add_child(app)
	app.front.field.records.folder = "user://qa_jp_baima"
	app.set_process(false)
	ui = app.front
	c = ui.campaign
	f = ui.field
	army = f.army
	f.fast_text = true
	f.encounters = false
	shots = "--shots" in OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	await process_frame
	for tag in PROBES:
		await one(tag)
		if failures:
			break
	if not failures:
		var file := FileAccess.open(OUT + "game.json", FileAccess.WRITE)
		file.store_string(JSON.stringify(rows))
		file.close()
	print("JP BAIMA ", checks, " checks, ", rows.size(), " cases, ", failures, " failures")
	app.queue_free()
	await process_frame
	await process_frame
	quit(int(failures > 0))
