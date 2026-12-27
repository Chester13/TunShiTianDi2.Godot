extends "res://tools/check_chapter_two.gd"
## 独立验证 $9535 → $AC6C → $E2C4 → $9742。所有时点从原卡的原始轨迹读取。
const OUT := "res://build/fc2-run/muster/"
const JP := "res://build/fc2-run/jp/muster/"
const TICK := 1. / 60.
var shots := "--shots" in OS.get_cmdline_user_args()
var traces := {}
var scene
var steps := 0


func snap(tag: String):
	if not shots:
		return
	f.queue_redraw()
	for i in 3:
		await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(OUT + tag + ".png") == OK, "write " + tag)


func fixture(g: int) -> Array:
	# 从正式章节的可接战表定位测试阶段，不绕过 battle_keys。第 5 组是反攻徐州。
	if g == 5:
		return [1, c.Step.LETTER]
	var acts := [{}, c.Step, Step, c.Three.Step, c.Four.Step, c.Five.Step, c.Six.Step]
	var chapter := 1 if g < 6 else 2 if g < 19 else 3 if g < 24 else 4 if g < 33 else 5 if g < 56 else 6
	f.s.chapter = chapter
	var key: String = [
		"", "chapter_one", "chapter_two", "chapter_three", "chapter_four", "chapter_five", "chapter_six"
	][chapter]
	f.s.flags.clear()
	for stage in acts[chapter].values():
		f.s.flags[key] = stage
		if c.battle_allowed(g):
			return [chapter, stage]
	check(false, "missing stage " + str(g))
	return [chapter, 0]


func initiative_seed(g: int, enemy_first: bool) -> int:
	# 武将不消耗开战随机数，每名兵士取三次。只固定这次先攻判定，不碰战斗方法。
	var rng = RandomNumberGenerator.new()
	var draws: int = 3 * army.db.battles[g].filter(func(id): return id >= 251).size()
	for test_seed in range(1, 600):
		rng.seed = test_seed
		for i in draws:
			rng.randi()
		if (rng.randi() % 64 >= 58) == enemy_first:
			return test_seed
	check(false, "initiative seed")
	return 1


func prepare(g: int, ch: int, stage: int, fallen := false, tag := "", seed_value := 0x901):
	scene.start(scene.Part.IDLE)
	f.combat = false
	f.close()
	army.reset(true)
	f.s.chapter = ch
	f.s.flags[["", "chapter_one", "chapter_two", "chapter_three", "chapter_four", "chapter_five", "chapter_six"][ch]] = stage
	var ids: Array = [1, 2, 3, 7] if g == 4 else [2, 1, 3]
	if tag:
		var sample: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(JP + tag + ".json"))
		ids = Array(PackedInt32Array(sample.party))
	if g == 8:
		ids = [1, 7, 33 if tag.contains("wen") else 32]
	if g == 29:
		f.s.flags.pursuit = {"enemy_hp": [260, 0, 40, 0, 650] if tag.contains("chase") else [0, 0, 0, 0, 0]}
	if g == 23:
		ids = army.Deployment.BOWANG.duplicate()
	if g == 40:
		ids = army.Deployment.LU.duplicate()
	if fallen:
		ids = [3]
		f.s.flags.done_66 = true
	for id in ids:
		c.roster.join(id)
	f.s.order = ids
	f.s.reserve = []
	army.rng.seed = seed_value
	for id in ids:
		army.member(id).hp = 0 if fallen else army.maximum(id)
	f.update_walk()
	app.place_test(255, 102)
	app.form_up(Vector2.DOWN)
	c.actions.clear()
	c.dialogue = false
	ui.encounter(g)
	ui.advance(ui.wipe.CLOSE_TICKS * TICK)
	check(f.combat and f.fight.fixed == g and scene.empty_field and not app.bgm.playing, "$9535 " + str(g))


func test(tag: String):
	var g := int(tag.get_slice("-", 0))
	var setting := fixture(g)
	if failures:
		return
	var ref: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(JP + tag + ".json"))
	var opening: bool = ref.text[0][1] != "30"
	var base: int = ref.ack if opening else ref.begin
	# 缩短的只有战场亮起之前的空等，所有后续原卡事件相对选曲时间核对。
	var music: int = 13 if opening else 9
	base = int(ref.song) - music
	var finished: int = ref.finished - base
	var auto := g in [29, 40]
	var enemy_first: bool = not auto and not ref.has("orders")
	var series := {}
	var goal := 0
	var reveal_at := -1
	var visible_until := -1
	var lead_tick := -1
	var surge_start := -1
	if enemy_first or auto:
		series = JSON.parse_string(FileAccess.get_file_as_string(JP + "sequences/" + tag + ".json"))
		var call := "67" if enemy_first else "32"
		for record in series.text:
			if record[1] == call:
				goal = int(record[0]) - base
				break
		for row in series.state:
			if row[1] == "f315" and surge_start < 0:
				surge_start = finished + int(row[0]) + 1
		check(goal > finished and surge_start > finished, "first event " + tag)
	else:
		goal = int(ref.orders) - base
	for pose in ref.get("motion", series.get("motion", [])):
		if int(pose[1]) == 0 and visible_until < 0:
			visible_until = finished + int(pose[0])
		if not auto and int(pose[1]) > 850 and lead_tick < 0:
			lead_tick = finished + int(pose[0])
	var ids := []
	var times := []
	for row in ref.text:
		if row[1] == "30":
			ids.append(int(row[3]))
			times.append(int(row[0]) - base)
	prepare(g, setting[0], setting[1], false, tag, initiative_seed(g, enemy_first))
	if failures:
		return
	var expected = Array(PackedInt32Array(ref.ranks))
	expected = expected.filter(func(id): return id and not (g == 44 and id == 2))
	check(
		f.fight.sides[0].map(func(u): return u.id) == expected,
		"front ranks " + tag + " " + str(expected) + " " + str(f.s.order)
	)
	var capture := tag in ["0", "2", "4", "9", "18", "67", "95", "123", "29", "40", "8-wen", "29-chase"]
	var start := 0
	var n := 0
	if opening:
		check(ref.text[0][0] - ref.begin == 69, "first text " + tag)
		check(scene.visible and scene.color.a == 1., "switch on black")
		ui.advance(TICK)
		check(
			scene.visible and scene.color.a > 0. and scene.color.a < 1. and scene.empty_field,
			"backdrop visible on the next frame"
		)
		ui.advance((scene.REVEAL - 1) * TICK)
		check(not scene.visible and scene.empty_field, "clear backdrop before first line")
		key(KEY_Z)
		check(f.current.id == "siege" and not app.bgm.playing, "cannot skip entry")
		ui.advance(TICK)
		check(f.current.id == "battle_text", "dialogue starts " + tag)
		if failures:
			return
		for i in 48:
			if f.current.id != "battle_text":
				break
			n += 1
			check(scene.empty_field and not app.bgm.playing and f.fight.story_page, "prologue " + tag)
			if capture and not i:
				await snap(tag + "-opening")
				if shots:
					check(
						ui.battlefield.units.all(func(card): return not card.visible), "empty backdrop " + tag
					)
			key(KEY_Z)
		check(n == c.battle_lines(g, "opening").size(), "opening pages " + tag)
		if g == 95:
			check(n == 4, "Tianshui has no #69B")
		if failures:
			return
	var measured := []
	var notices := []
	var prior := []
	for i in range(1, goal + 1):
		if failures:
			return
		if i % 19 == 0:
			key(KEY_Z if i % 2 else KEY_X)
		ui.advance(TICK)
		steps += 1
		if i < goal:
			check(f.current.id == "siege" and f.fight.plans.is_empty(), "no input " + tag + " " + str(i))
			check(app.bgm.playing == (i >= music), "music cue " + tag + " " + str(i))
		if i < music:
			var cut := 4 if opening else 0
			var alpha := .5 - .5 * cos(PI * i / 4.) if i < cut else .5 + .5 * cos(PI * (i - cut) / 9.)
			check(
				scene.empty_field == (i <= cut) and is_equal_approx(scene.color.a, alpha),
				"short reveal " + tag + " " + str(i)
			)
		if i == music:
			check(not scene.visible, "clear before battle music")
		if i == music:
			start = i
			check(app.bgm.current_track == int(ref.track), "track " + tag)
		var rows := Array(scene.lines())
		if rows != prior and not rows.is_empty():
			measured.append(i)
			notices.append(rows.back())
			if capture and rows.size() == 1:
				await snap(tag + "-line" + str(measured.size()))
				if shots:
					check(ui.battlefield.units.any(func(card): return card.visible), "mustered " + tag)
		if i in times:
			var index := times.find(i)
			check(
				rows.size() == index % 3 + 1 and rows[-1] == f.chinese.display(army.who(ids[index]) + "出现"),
				"name " + str(rows) + " " + tag
			)
		if i < goal:
			if visible_until >= 0 and i >= finished:
				check(rows.is_empty() == (i >= visible_until), "box close " + tag)
			if scene.show_leader and reveal_at < 0:
				reveal_at = i
			check(scene.show_leader == (lead_tick >= 0 and i >= lead_tick), "portrait " + tag + " " + str(i))
			var advance: int = clampi(2 * (i - lead_tick), 0, 16) if lead_tick >= 0 else 0
			check(scene.leader_offset() == advance, "first officer " + tag)
			if auto:
				var front: float = clampf((i - surge_start) / 12., 0., 1.)
				check(is_equal_approx(scene.charge_progress(false), front), "allied charge " + tag)
				check(
					is_equal_approx(scene.charge_progress(true), front if g == 40 else 0.),
					"enemy charge " + tag
				)
				for side in 2:
					var visible: bool = (
						int(series.pixels[i - finished - 1][7 + side]) > 850 if i > finished else false
					)
					check(
						scene.rush_face(side) == visible,
						"rush portrait " + tag + " side " + str(side) + " frame " + str(i)
					)
				if capture and i - finished in [30, 42, 60]:
					await snap(tag + "-t" + str(i - finished))
		prior = rows
	check(
		f.fight.live(0).size() > 0 and f.current.id != "result" and app.bgm.current_track == int(ref.track),
		"alive at handoff " + tag
	)
	check(measured == times, "onsets " + str(measured) + " vs " + str(times))
	check(f.current.id != "siege" and scene.part == scene.Part.IDLE, "release " + tag)
	var first_attack := 0
	if enemy_first:
		check(
			f.current.id == "play" and f.fight.actor.is_empty() and f.current.extra.has("ambush"),
			"enemy opening " + tag
		)
		if failures:
			return
		var fade := 0
		for call in series.state:
			if call[1] == "97d0":
				fade = finished + int(call[0])
			if call[1] == "9c12":
				first_attack = finished + int(call[0])
				break
		if g == 18:
			check(f.fight.message.contains("郭图"), "enemy surprise")
		for t in range(goal, first_attack):
			check(f.ambush_tick() == t - finished, "ambush clock " + tag + " " + str(t))
			check(
				(
					f.current.extra.ambush[2] == fade - finished
					and f.current.extra.ambush[1] == surge_start - finished
				),
				"march " + tag
			)
			if capture and t - finished in [48, 90, 120, 135]:
				await snap(tag + "-t" + str(t - finished))
			if t % 13 == 0:
				key(KEY_Z)
			f.advance(TICK)
			steps += 1
			if failures:
				return
		check(
			f.fight.actor.get("side") == 1 and f.current.id == "play",
			"first attack " + tag + " " + str(f.timer)
		)
	elif auto:
		check(f.current.id == "play" and f.rush and reveal_at < 0, "forced charge " + tag)
	else:
		check(f.current.id == "battle" and reveal_at == lead_tick, "command menu " + tag)
	if capture:
		await snap(tag + "-ready")
	traces[tag] = {
		"music": start,
		"track": app.bgm.current_track,
		"notices": notices,
		"ids": ids,
		"starts": measured,
		"until": goal,
		"pages": n,
		"portrait": reveal_at,
		"attack": first_attack,
		"front": expected
	}
	print("DEPLOY ", tag, " ", start, " ", measured, " ", notices)


func pursuit():
	# 日版 $661C 为出场标志。夹空槽、全军零兵以及下一场曹操带零兵入场。
	# 按 $9D76 的行动/目标重放；末次改投给相邻目标由战斗本身完成。
	for tag in ["29", "29-chase", "31"]:
		var ref: Dictionary = JSON.parse_string(
			FileAccess.get_file_as_string(JP + "pursuit/" + tag + ".json")
		)
		var g := int(ref.group)
		prepare(g, 4, c.Four.Step.HUARONG, false, tag)
		var b = f.fight
		if g == 31:
			f.s.flags.pursuit = {"enemy_hp": [0]}
			b.start(army, 31, 0)
		var size: int = b.sides[1].size()
		check(size == b.live(1).size() and not b.defeated(1), "zero HP ranks " + tag)
		var first: Dictionary = b.sides[0][0]
		var empty: Dictionary = {}
		for j in size:
			var enemy: Dictionary = b.sides[1][j]
			check(
				enemy.id == ref.enemies[j][0] and enemy.hp == ref.enemies[j][2] and b.fielded(enemy),
				"initial HP " + tag
			)
			if not enemy.hp:
				empty = enemy
		check(not empty.is_empty(), "contains zero " + tag)
		if failures:
			return
		var targets := []
		for trial in 64:
			var picked = b.automatic_target(1)
			if not picked.id in targets:
				targets.append(picked.id)
		check(targets.size() == size, "all targets " + tag)
		army.rng.seed = 1
		for trial in 200:
			var state = army.rng.state
			var roll: int = b.rand(256)
			if roll < 12:
				army.rng.state = state
				b.strike(first, empty)
				check(b.cue == 0x3d and b.fielded(empty), "dodge while standing " + tag)
				break
		var order: Array = ref.round.filter(func(r): return r[1] == "9d76")
		var down: Array = ref.round.filter(func(r): return r[1] == "#39")
		for i in 5 if tag == "29" else 1:
			var u = b.sides[0][int(order[i][2])]
			var target = b.sides[1][int(order[i][3]) - 5]
			b.queue = [{"unit": u, "cmd": b.choice("hit", target)}]
			army.rng.seed = 343
			check(b.step(), "hit " + tag)
			check(
				b.victim.slot == int(down[i][3]) - 5 and not b.fielded(b.victim),
				"retire " + tag + " " + str(i)
			)
			for j in size:
				check(
					b.fielded(b.sides[1][j]) == (down[i][6][j][0] == 128),
					"working slot " + str(j) + " on " + tag
				)
			check((b.ended == "win") == (tag == "29" and i == 4), "only end after last soldier " + tag)
		if failures:
			return
	print("PURSUIT 3 JP slot traces OK")


func defeated_round():
	for trial in 32:
		prepare(67, 6, c.Six.Step.LUOFENG, true)
		army.rng.seed = trial + 100
		ui.advance(scene.INTRO * TICK)
		for tick in 20:
			if f.current.id != "battle_text":
				break
			key(KEY_Z)
		check(f.current.id == "siege" and scene.messages.size() == 5, "five pursuits")
		ui.advance(scene.order_frame * TICK)
		check(
			f.current.id == "play" and f.fight.live(0).is_empty() and f.fight.ended == "",
			"no orders for fallen"
		)
		if failures:
			return
		ui.advance(TICK)
		check(f.fight.actor.get("side") == 1 and not f.fight.message.is_empty(), "one pursuer " + str(trial))
		check(f.fight.ended == "lose" and f.fight.queue.is_empty() and f.fight.round_no == 1, "$A216")
		ui.advance(3.)
		check(f.current.id == "result" and army.member(3).hp == 0, "no revival before loss")
		if failures:
			return


func flow():
	pass


func defeat_flow():
	pass


func run():
	AudioServer.set_bus_mute(0, true)
	app = load("res://game/main.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	root.add_child(app)
	app.front.field.records.folder = "user://qa_muster"
	app.set_process(false)
	ui = app.front
	c = ui.campaign
	f = ui.field
	army = f.army
	scene = ui.siege
	ui.xuzhou()
	f.encounters = false
	f.fast_text = true
	app.open_map(app.by_code["00"])
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var fixtures := []
	for g in 128:
		if not army.db.battles[g][0] or g in [16, 43, 115, 116]:
			continue
		fixtures.append(str(g))
		if g not in [4, 18, 24, 28, 29, 40, 112, 113]:
			fixtures.append(str(g) + "-other")
	fixtures.append_array(["8-wen", "8-wen-other", "29-chase"])
	for key_name in fixtures:
		await test(key_name)
		if failures:
			break
	if not failures:
		pursuit()
	if not failures:
		defeated_round()
	if not failures:
		var file := FileAccess.open(OUT + "game.json", FileAccess.WRITE)
		file.store_string(JSON.stringify({"samples": traces, "frames": steps, "fallen": 32}))
		file.close()
	print(
		"JP MUSTER ", traces.size(), " battles ", steps, " frames ", checks, " checks ", failures, " failures"
	)
	app.queue_free()
	await process_frame
	await process_frame
	quit(int(failures > 0))
