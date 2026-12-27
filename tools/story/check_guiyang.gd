extends "res://tools/support/play_story.gd"
## 用到樊城的正式流程记录打过桂阳守门战。只在门口切换对照组的队列与阵亡状态。
## 对照原版第 48 战。两边都不写入战果。
const OUT := "res://build/fc2-run/scenes/"
const EVENTS := [
	"feast", "invite_first", "invite_second", "invite_empty", "invite_strategist", "invite_leader"
]
const CAST := {296: 3, 500: 3, 501: 4, 502: 5, 503: 6, 504: 7}
var shots := false
var film := {}
var label := ""
var photos := {}
var timeline := 0
var reunion := 0
var expected := []
var speech := []
var runs := []
var joined := []
var watch_guests := []
var guard_pos := Vector2.ZERO


func snap(tag: String):
	if not shots or stop:
		return
	var file := label + "-" + tag
	if photos.has(file):
		return
	photos[file] = true
	app.refresh()
	for i in 3:
		await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(OUT + "game/" + file + ".png") == OK, file)


func find_actor(slot: int):
	for a in app.people.active:
		if a.id == slot:
			return a
	return null


func pose(slot: int, data: Array, turn := false):
	var a = find_actor(slot)
	check(a != null, "missing " + str(slot))
	if a == null or stop:
		return
	var at: Vector2 = app.people.display_point(app, a) - app.pos + Vector2(128, 107)
	check(at == Vector2(data[4], data[5]), "position %d @%d got %s vs %s" % [slot, timeline, at, data])
	if turn:
		check(dir(a.face) == int(data[6]), "facing " + str(slot))
	check(a.body.visible or a.flat.visible, "actor hidden " + str(slot))


func crowd():
	var n := 0
	for a in app.people.active:
		if int(a.data.id) in [8, 277]:
			n += 1
	if app.party_member_visible(0) and app.paper.frames[0] == army.sheet(8):
		n += 1
	check(n == 1, "Kongming count " + str(n) + " " + app.people.cue)


func watch_frame(cue: String, guide):
	if timeline >= film.watch.size():
		check(false, "extra scroll")
		return
	var ref: Array = film.watch[timeline]
	var units: Array = ref[4]
	var names: Array = []
	match cue:
		"invitation":
			names = [296, 501]
			if timeline == 79:
				# 最后一帧赵范走到门口。同一帧的下一条命令立刻隐藏四号位。
				names = [296]
				check(guide.at - app.pos == Vector2.UP * 16 and not find_actor(501), "Zhao reached door")
			var guard: bool = units[0][1] >= 128 and units[0][5] < 248
			check(app.party_member_visible(0) == guard, "gate team @" + str(timeline))
			if guard:
				check(
					app.spots[0] == guard_pos and app.spots[0].y - app.pos.y + 107 == units[0][5],
					"gate team stayed"
				)
				var stationed: Array = army.active()
				stationed.erase(8)
				check(app.paper.frames[0] == army.sheet(stationed[0]), "actual guardian")
		"departing":
			names = [296]
			check(find_actor(501) == null, "Zhao inside")
		"feast":
			names = [500, 501]
		"ambush":
			names = [500, 501, 502, 503]
		"rescue":
			names = [500, 501, 502, 503, 504]
	for slot in names:
		# 转向和下一条对白在同一帧发生，以移动的坐标及对话时的朝向分别核对。
		if not stop:
			pose(slot, units[CAST[slot]])
	timeline += 1


func watch_reunion():
	var visible := []
	for i in watch_guests.size():
		var r: Dictionary = watch_guests[i]
		var k := int(r.actor[9])
		var frame := reunion - int(r.start) + int(watch_guests[0].start) - 6
		var a = find_actor(501 + i)
		if frame < 0 or k == 8:
			check(a == null, "slot " + str(i) + " premature or duplicate")
			continue
		check(a != null and int(a.data.id) == k, "member " + str(k))
		if stop:
			return
		visible.append(k)
		check(a.sheet.plain == army.sheet(k).plain, "member art " + str(k))
		var at: Vector2 = app.people.display_point(app, a) - app.pos + Vector2(128, 107)
		var target := Vector2(r.actor[4], int(r.actor[5]) - 2 * mini(frame, r.frames))
		check(at == target, "seat " + str(k) + " " + str(at) + " vs " + str(target))
		var face: int = 0 if frame < int(r.frames) else [3, 0, 2][i]
		check(dir(a.face) == face, "turn " + str(k))
		check(a.body.visible or a.flat.visible, "arrival hidden " + str(k))
	joined = visible
	check(find_actor(500).face == Vector2.DOWN and find_actor(504).face == Vector2.UP, "host and guest turn")


func line():
	if ui.page == 0:
		check(not expected.is_empty(), "unexpected dialogue")
		if stop:
			return
		var ref: Dictionary = expected.pop_front()
		var key_name: String = ref.name
		var combined: String = "\f".join(ui.pages)
		check(combined == c.text_for(key_name), "FC " + key_name + " " + combined)
		if key_name == "34f":
			print("WITNESS ", JSON.stringify([key_name, ui.pages]))
		speech.append(key_name)
		var actors := {}
		for a in ref.active:
			actors[int(a[0])] = a
		if key_name == "332":
			pose(501, actors[4], true)
		if key_name in ["336", "337", "338"]:
			for slot in range(500, {"336": 502, "337": 504, "338": 505}[key_name]):
				pose(slot, actors[CAST[slot]], true)
		if key_name in ["33a", "34f"]:
			pose(500, actors[0], true)
			pose(504, actors[1], true)
			for i in watch_guests.size():
				if watch_guests[i].actor[9] != 8:
					pose(501 + i, actors[i + 4], true)
			var last: Dictionary = watch_guests.back()
			check(
				reunion == int(last.start + last.frames - watch_guests[0].start) + 6,
				"arrival duration " + str(reunion)
			)
		if label == "feast" or key_name in ["33a", "34f"]:
			await snap(key_name)
	check(ui.words.get_line_count() <= 3 and not ui.words.text.contains("{"), "readable")
	key()


func attend(name: String, at_gate):
	label = name
	film = JSON.parse_string(
		FileAccess.get_file_as_string("res://build/fc2-run/jp/scenes/victory_" + label + ".json")
	)
	check(film.done and film.foes == [48.0] and film.roster.back()[0] == "aa0a", "missing FC trace " + name)
	expected = film.talk.filter(func(page): return page.name.length() == 3)
	watch_guests = film.moves.slice(1)
	timeline = 0
	reunion = 0
	speech = []
	joined = []
	check(f.records.restore(1), "return to gate")
	army.rng.state = at_gate
	var original: Array = f.s.order + f.s.reserve
	var entry: Array = film.roster[0][1]
	var ids: Array = entry.map(func(u): return int(u[1]))
	check(ids.all(func(id): return id in original), "company " + str(ids))
	if stop:
		return
	f.s.order = ids
	f.s.reserve = original.filter(func(id): return id not in ids)
	f.s.advisor = 11 if name == "feast" else (0 if name == "invite_strategist" else 8)
	f.s.form = 3 if name in ["feast", "invite_leader"] else 0
	var retained := 11 if f.s.advisor == 11 else 0
	var equipment := [army.loadout(8).duplicate(true), army.bag(8).duplicate(true)]
	for row in entry:
		var id := int(row[1])
		if row[2] == 0:
			army.member(id).hp = 0
		elif id == 8:
			army.member(id).hp = 1
	f.update_walk()
	go(297, 283)
	guard_pos = app.pos
	var fought := false
	if stop:
		return
	for t in 24000:
		if stop or not busy():
			break
		var cue: String = app.people.cue
		if cue in ["invitation", "departing", "feast", "ambush", "rescue", "reunion"]:
			crowd()
		if ui.mode == ui.Mode.ENCOUNTER:
			check(ui.wipe.group == 48, "rescue group")
			ui.advance(66 * TICK)
		elif f.combat:
			if not fought:
				check(
					not f.s.advisor and not f.s.form, "Guiyang relief has neither an adviser nor a formation"
				)
				check(
					f.fight.fixed == 48 and f.s.order == [8, 67] and army.member(8).hp == army.maximum(8),
					"fresh rescue pair"
				)
				fought = true
			combat_turn(48)
		elif ui.mode == ui.Mode.APPROACH:
			var w = c.walk_scene
			var moving: bool = not w.paths.is_empty()
			if cue == "reunion" and not w.transition:
				watch_reunion()
				if label == "feast" and reunion in [25, 55, 82, 129]:
					await snap("join" + str(reunion))
				reunion += 1
			if label in ["feast", "invite_first"] and cue == "invitation" and w.ticks == 32:
				await snap("road")
			var guide = find_actor(501)
			ui.advance(TICK)
			if moving and cue in ["invitation", "departing", "feast", "ambush", "rescue"]:
				watch_frame(cue, guide)
		elif ui.mode == ui.Mode.TALK:
			await line()
		else:
			check(false, "unknown scene " + str(ui.mode))
	if stop:
		return
	var restored: Array = film.roster.back()[1]
	var order: Array = restored.map(func(a): return int(a[1]))
	var active: Array = restored.filter(func(u): return u[2] != 0).map(func(u): return int(u[1]))
	check(timeline == 248 and expected.is_empty(), "all stages")
	check(
		fought and c.code == "9E" and cell() == Vector2i(7, 6) and f.s.flags.get("banquet_done", false),
		"finished"
	)
	check(
		f.s.order == order and army.active() == active and not f.s.members.has("67"),
		"FC order " + str(order) + " " + str(army.active())
	)
	check(f.s.advisor == retained and not f.s.form, "Guiyang removes the departing adviser only")
	# $82DD/$8314 仅备份队列、状态及兵力。胜利所得仍在孔明行囊中。
	var prize: String = f.fight.result.get_slice("　获得", 1) if f.fight.result.contains("　获得") else ""
	if prize:
		var matches := []
		for k in range(1, 128):
			if army.item(k).name == prize:
				matches.append(k)
		check(not matches.is_empty(), "unknown spoils " + prize)
		if matches.size() == 1 and army.slot(matches[0]) < 0:
			army.give(equipment[1], matches[0])
	check(
		army.member(8).hp == army.maximum(8) and equipment == [army.loadout(8), army.bag(8)],
		(
			"Kongming strength and inventory "
			+ str([army.member(8).hp, army.maximum(8), equipment, army.loadout(8), army.bag(8)])
		)
	)
	check(
		f.records.write(2) and f.records.restore(2) and f.s.order == order and army.active() == active,
		"after reload"
	)
	check(f.s.advisor == retained and not f.s.form, "Guiyang adviser and formation after reload")
	runs.append(
		{
			test = name,
			order = order,
			active = active,
			arrivals = joined,
			dialog = speech,
			frames = timeline,
			reunion = reunion
		}
	)
	print("CASE ", name, " speeches ", speech, " guests ", joined, " team ", order, " alive ", active)


func run():
	launch()
	shots = "--shots" in opts
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT + "game"))
	await process_frame
	load_game(7)
	if not stop:
		arrive_south()
	guard(297, 283, 47)
	check(f.s.flags.get("done_47", false), "Bao Long")
	f.records.folder = "user://guiyang"
	check(f.records.write(1), "save after gate battle")
	var seed_at_gate = army.rng.state
	for name in EVENTS:
		if stop:
			break
		await attend(name, seed_at_gate)
	if not stop:
		FileAccess.open(OUT + "guiyang.json", FileAccess.WRITE).store_string(JSON.stringify(runs, " "))
	print(
		"GUIYANG checks=",
		checks,
		" groups=",
		runs.size(),
		" captures=",
		photos.size(),
		" status=",
		"FAIL" if stop else "PASS"
	)
	quit(int(stop))
