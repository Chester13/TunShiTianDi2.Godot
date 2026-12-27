extends "res://tools/support/play_story.gd"
## 固定进度只用于定位每个入口。整段进出与血书交付另由 play_story 及分支测试执行。
const OUT := "res://build/fc2-run/tomb/"
var shots := false
var report := {"turns": [], "walls": []}
var trips := []


func snap(label: String):
	if not shots or stop:
		return
	app.refresh()
	for frame in 3:
		await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(OUT + label + ".png") == OK, "capture " + label)


func position_at(tile: Vector2i, d: Vector2i):
	app.pos = Vector2(tile) * 16. + Vector2(8, 8)
	app.form_up(Vector2(d), true)
	app.facing.fill(Vector2(d))
	app.gate_delay = 0.
	check(app.valid(app.pos), "passable start " + str(tile))


func floor_bits() -> int:
	return int(f.s.flags.get("tomb_floor", 0))


func step_frame(control: Vector2i):
	app.elapsed += TICK
	app.walk(Vector2(control), TICK, 1)


func check_terraces():
	var old_tilt: bool = app.tilted
	var expected := {
		"54": [Vector4(18, 9.5, 24, 14)],
		"55": [Vector4(0, 1.5, 2, 6), Vector4(0, 16.5, 2, 21), Vector4(0, 31.5, 2, 36)],
		"56": [Vector4(58, 1.5, 66, 6)]
	}
	for code in expected:
		app.tilted = true
		app.open_map(app.by_code[code])
		var paper = app.paper
		app.refresh()
		check(paper.city.tomb_steps == PackedVector4Array(expected[code]), "stone footprints " + code)
		for box: Vector4 in expected[code]:
			var full: float = .54 * paper.stair_lift()
			for path: Vector2 in [Vector2.UP, Vector2.LEFT, Vector2.RIGHT]:
				if path == Vector2.RIGHT and box.x == 0.:
					continue
				var edge := (
					Vector2(box.z - 1.5, box.w)
					if path == Vector2.UP
					else Vector2(box.x if path.x > 0. else box.z, box.w - 2.)
				)
				var previous := 0.
				for frame in 10:
					var point := edge + path * (frame * .125)
					var h: float = paper.elevation(point) + paper.half_step_at(point)
					check(
						h >= previous - .0001 and h - previous <= full / 8. + .0001,
						"successive stair feet " + str(point)
					)
					previous = h
				check(is_equal_approx(previous, full), "four levels " + str(edge))
			app.place_test(int(box.z) - 2, int(box.w) - 1)
			for view in [true, false]:
				app.tilted = view
				app.refresh()
				if view:
					check(
						(
							paper.actors[0].position.distance_to(
								paper.get_viewport().get_visible_rect().get_center()
							)
							< .01
						),
						"centered on altar steps"
					)
				if not shots:
					continue
				for i in 3:
					await RenderingServer.frame_post_draw
				var mask: Image = app.map_shadows.get_texture().get_image()
				var spot := Vector2i(Vector2(box.z - 1.5, box.y + .5) * 16. - app.map_shadows.origin)
				var shade := mask.get_pixelv(spot)
				check(
					maxf(shade.r, shade.g) < .04, "no rock shadow on landing " + str([code, box, view, shade])
				)
	app.tilted = old_tilt


func check_fixtures():
	var tilted: bool = app.tilted
	var sheet: Image = app.tomb.sheet_for().get_image()
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(sheet.get_data())
	check(
		digest.finish().hex_encode() == "d008a84c1b8488c2171cbb8ed4d7425b3891332263afbd33c2aa538bba18cf5e",
		"all true-color flames and mechanisms"
	)
	for code in ["03", "51", "54", "55", "56", "00"]:
		app.open_map(app.by_code[code])
		var n: int = {"03": 6, "51": 15, "54": 6, "55": 4, "56": 4, "00": 0}[code]
		var bits := 15 if code in ["54", "55"] else 0
		check(
			app.cave_lights.centers.size() == n and app.mat.get_shader_parameter("fire_count") == n,
			"only lit fixtures " + code
		)
		check(app.mat.get_shader_parameter("wall_fire_mask") == bits, "wall lamps " + code)
		if code not in ["54", "55", "56"]:
			continue
		var objects: Array = app.tomb.data.objects[code]
		for i in objects.size():
			var row: Array = objects[i]
			if row[2] == 2:
				continue
			var wall: bool = row[2] == 0
			var at := Vector2(row[0] + .5, row[1] + .5)
			app.place_test(row[0], row[1] + 1)
			var center := at if wall else at - Vector2.DOWN * .25
			check(
				(
					app.cave_lights.centers.has(center)
					and app.cave_lights.walls.get_pixelv(Vector2i(center)).r8 == 0
				),
				"source not occluded " + str(at)
			)
			for hd in [true, false]:
				app.tilted = hd
				app.refresh()
				var flame: Sprite2D = app.tomb.marks[i]
				var bottom := flame.transform * Vector2(0, 4 if wall else 2)
				if hd:
					var material: ShaderMaterial = app.paper.backdrop.material
					check(
						(
							material.get_shader_parameter("fire_count") == n
							and material.get_shader_parameter("wall_fire_mask") == bits
						),
						"HD light setup"
					)
					var mount: Vector2 = (
						app.paper.project(at, -.54 * app.paper.stair_lift())
						if wall
						else app.paper.project(at + Vector2.DOWN * .5, -.75)
					)
					check(bottom.distance_to(mount) < .01, "HD fixture " + str(at))
				else:
					var mount: Vector2 = (
						# 移动端场景独立缩放，灯座与火焰要在同一地图视口比较。
						app.map_anchor(flame.get_viewport().get_visible_rect().size)
						+ (center * 16. - app.pos) * app.zoom
					)
					check(bottom.distance_to(mount) < .72, "top fixture " + str(at))
	app.tilted = tilted


func check_turns():
	app.open_map(app.by_code["56"])
	check(app.tomb.turns.size() == 9, "nine turns")
	f.s.smoke = 64
	f.s.antidote = 128
	f.encounters = true
	var order := [U, D, L, R]
	for j in 9:
		var row: Array = app.tomb.data.turns[j]
		var tile := Vector2i(row[0], row[1])
		for i in 4:
			if stop:
				return
			if f.s.smoke < 3:
				f.s.smoke = 64
			var before_smoke: int = f.s.smoke
			var before_guard: int = f.s.antidote
			var incoming: Vector2i = order[i]
			var outgoing: int = i ^ (3 if j < 7 else 2)
			var force: Vector2i = order[outgoing]
			position_at(tile - incoming, incoming)
			if i == 0:
				app.elapsed = 0.
				app.refresh()
				check(
					(
						app.tomb.marks.size() >= 13
						and app.tomb.marks[j].visible
						and app.tomb.marks[j].frame == 4
					),
					"first CHR frame"
				)
				if j in [0, 1, 2, 7]:
					await snap("game-turn-%d-%d" % [tile.x, tile.y])
				app.elapsed = 32. / 60.
				app.refresh()
				check(app.tomb.marks[j].frame == 5, "second CHR frame")
			for tick in 31:
				if stop:
					return
				var was: Vector2 = app.pos
				if tick == 14:
					key()
				step_frame(incoming if tick == 0 or i % 2 else Vector2i.ZERO)
				var delta := Vector2(incoming if tick < 15 else force) * (2. if tick == 0 else 1.)
				check(app.pos - was == delta, "15 entry frames, 16 forced frames")
				check(not ui.busy(), "no interruption")
				if tick == 14:
					check(
						cell() == tile and app.pos != app.dest and app.facing[0] == Vector2(force),
						"step committed"
					)
					check(not f.records.write(1), "no mid-turn saving")
					check(not ui.pending_field_key, "no buffered menu")
			check(cell() == tile + force and app.pos == app.dest, "exit " + str(tile))
			check(
				(
					app.spots[1] == Vector2(tile) * 16. + Vector2(8, 8)
					and app.spots[2] == Vector2(tile - incoming) * 16. + Vector2(8, 8)
				),
				"turning trail"
			)
			check(
				f.s.smoke == before_smoke - 2 and f.s.antidote == before_guard - 2 and f.s.steps == 0,
				"JP $F543 and $F572 on entry and forced step"
			)
			report.turns.append([tile.x, tile.y, i, cell().x, cell().y, dir(app.facing[0]), 31])
	# 一样的地面图案不能当成机关。
	f.s.smoke = 51
	f.s.antidote = 0
	position_at(Vector2i(16, 15), U)
	walk(U)
	check(cell() == Vector2i(16, 14) and app.pos == app.dest and f.s.smoke == 50, "ordinary junction")
	f.encounters = false
	f.s.smoke = 0
	position_at(Vector2i(24, 14), L)
	check(f.records.write(2), "legacy on switch")
	check(f.records.restore(2), "load legacy")
	check(app.dest != app.pos and app.facing[0] == Vector2.DOWN, "forced when restoring previous save")
	app.gate_delay = 0.
	for tick in 16:
		step_frame(Vector2i.ZERO)
	check(cell() == Vector2i(24, 15), "resumed exit")
	app.tilted = false
	position_at(Vector2i(24, 15), U)
	await snap("game-flat")
	app.tilted = true
	position_at(Vector2i(24, 17), U)
	await snap("game-step-back")
	position_at(Vector2i(23, 14), R)
	await snap("game-side")
	position_at(Vector2i(61, 5), U)
	await snap("game-altar")


func plates():
	var all := [[27, 3, 0, 1], [27, 4, 0, 1]]
	for row in app.tomb.data.walls:
		var k := int(row[2])
		for index in range(6, 10):
			all.append([int(row[0]) * 16 + index, int(row[1]), 6 if k < 0 else 0, 2 if k < 0 else k])
	for test in all:
		if stop:
			return
		var at := Vector2i(test[0], test[1])
		var d := R if at.x == 27 else D
		f.s.flags.tomb_floor = test[2]
		app.open_map(app.by_code["55"])
		position_at(at - d, d)
		var before: int = app.sfx._turn
		if at == Vector2i(23, 36):
			await snap("game-below-before")
		walk(d)
		check(cell() == at and floor_bits() == test[3], "plate " + str(test))
		check(app.story_mask == test[3] << 25, "applied grid")
		check(app.sfx._turn == (before + 1) % app.sfx.VOICES, "one click")
		var audio_id: AudioStream = app.sfx.players[before].stream
		check(audio_id == app.sfx.clip(0x38), "ROM command 38")
		var after: int = app.sfx._turn
		var art: PackedByteArray = app.grid.get_data()
		if at.x == 27 or at.x % 16 == 7:
			report.walls.append([at.x, at.y, test[2], test[3], 1])
			await snap("game-wall-%d-%d" % [at.x, at.y])
			check(f.records.write(1), "save moved walls")
			app.open_map(app.by_code["54"])
			check(f.records.restore(1), "restore moved walls")
			check(
				cell() == at and art == app.grid.get_data() and floor_bits() == test[3],
				"art and walkability survive"
			)
			app.gate_delay = 0.
		walk(-d)
		walk(d)
		check(app.sfx._turn == after and floor_bits() == test[3] and cell() == at, "idempotent")
	for d in [R, L]:
		if stop:
			return
		position_at(Vector2i(30, 55) - d, d)
		if not app.valid(app.pos):
			return
		walk(d)
		check(c.code == "54" and not f.s.flags.has("tomb_floor"), "leave resets flags")
		position_at(Vector2i(14, 54), D)
		walk(D)
		check(c.code == "55" and app.story_mask == 0, "fresh reentry")


# 逐格验证与原版卡带实走相同的输入，包括每次换层和自动追加的一步。
func round_trip(take: bool, kind := "route"):
	if stop:
		return
	check(FileAccess.file_exists(OUT + kind + ".json"), "missing tomb route")
	if stop:
		return
	var path: Array = JSON.parse_string(FileAccess.get_file_as_string(OUT + kind + ".json"))
	f.encounters = false
	f.s.smoke = 0
	app.open_map(app.by_code["00"])
	app.history.clear()
	position_at(Vector2i(137, 125), D)
	f.s.flags.erase("tomb_mark")
	check(not c.investigate(), "unmarked tomb")
	f.s.flags.tomb_mark = true
	f.s.flags.cao_done = true
	check(not c.investigate(), "closed after Chengdu")
	f.s.flags.erase("cao_done")
	action()
	check(c.code == "54" and cell() == Vector2i(40, 53) and app.facing[0] == Vector2.RIGHT, "entrance")
	var n := 0
	var turns := []
	var clicks := []
	for leg in path:
		for row in leg:
			if stop:
				return
			var incoming: Vector2i = [U, D, L, R]["UDLR".find(row[0])]
			var old: String = c.code
			var before := steps
			var sound: int = app.sfx._turn
			var crossed: Vector2i = Vector2i(app.people.origin) + cell() + incoming
			walk(incoming)
			if old == "56" and steps - before == 2:
				turns.append([n, crossed.x, crossed.y, dir(app.facing[0])])
			if old == "55" and c.code == "55" and sound != app.sfx._turn:
				check(
					(
						app.sfx._turn == (sound + 1) % app.sfx.VOICES
						and app.sfx.players[sound].stream == app.sfx.clip(0x38)
					),
					"plate sound " + str(n)
				)
				clicks.append([n, crossed.x, crossed.y])
			n += 1
			var origin: Array = app.maps[app.index].origin
			var world := Vector2i(origin[0], origin[1]) + cell()
			check(
				(
					c.code == "%02X" % int(row[1])
					and world == Vector2i(row[2], row[3])
					and floor_bits() == int(row[4])
				),
				"cartridge step " + str(n) + " " + str(row)
			)
		if c.code == "56":
			check(cell() == Vector2i(61, 2) and not c.roster.carries(123), "untouched blood letter")
			if take:
				action()
				respond()
				check(c.roster.carries(123), "take letter")
				action()
				respond()
				# 取到的信件只存一份，检查重要物品、辎重和个人行囊。
				var copies: int = f.s.key_items.count(123)
				for item in f.s.armory + f.s.store:
					if item[0] == 123:
						copies += item[1]
				for id in f.s.order:
					for item in army.bag(id):
						if item[0] == 123:
							copies += item[1]
				check(f.s.key_items.count(123) == 1 and copies == 1, "one shared letter without copies")
	check(
		c.code == "00" and cell() == Vector2i(137, 125) and c.roster.carries(123) == take, "return from tomb"
	)
	var reference := (
		"res://build/fc2-run/jp/tomb/"
		+ ("fc-sweep" if kind == "sweep" else ("fc-journey" if take else "fc-journey-empty"))
		+ ".json"
	)
	var trip := {count = n, letter = take, turns = turns, switches = clicks, matched = false}
	if FileAccess.file_exists(reference):
		var fc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(reference))
		check(
			(
				fc.count == n
				and fc.letter == take
				and fc.turns.size() == turns.size()
				and fc.switches.size() == clicks.size()
			),
			"original counts"
		)
		for i in mini(fc.turns.size(), turns.size()):
			check(
				PackedInt32Array(fc.turns[i]) == PackedInt32Array(turns[i]),
				"redirect at step " + str(turns[i])
			)
		for i in mini(fc.switches.size(), clicks.size()):
			check(
				PackedInt32Array(fc.switches[i]) == PackedInt32Array(clicks[i]),
				"click at step " + str(clicks[i])
			)
		for movement in fc.get("slides", []):
			check(movement.size() == 16, "$F751 updates")
			for pixel in movement:
				check(pixel[2] == 1, "automatic movement resets Red Hare")
		if kind == "sweep" and FileAccess.file_exists("res://build/fc2-run/jp/tomb/fast-fc-sweep.json"):
			var fast: Dictionary = JSON.parse_string(
				FileAccess.get_file_as_string("res://build/fc2-run/jp/tomb/fast-fc-sweep.json")
			)
			check(fast.turns == fc.turns and fast.switches == fc.switches, "speed-independent switches")
			for row in fast.entries:
				check(row.size() == 15 and row[0] == 2 and row.count(1.) == 14, "Red Hare on turn tile")
		trip.matched = not stop
	trips.append(trip)
	print(
		"CARTRIDGE ",
		kind,
		" steps=",
		n,
		" letter=",
		take,
		" turns=",
		turns.size(),
		" clicks=",
		clicks.size(),
		" matched=",
		trip.matched
	)


func run():
	launch()
	# 读完皇帝对白，再布置陵墓测试队伍。
	pages()
	check(ui.mode == ui.Mode.FIELD and not ui.box.visible, "field ready before tomb tests")
	shots = "--shots" in opts
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	f.records.folder = "user://tomb_test"
	c.roster.join(3)
	c.roster.join(15)
	c.roster.join(87)
	f.s.chapter = 6
	f.s.flags.chapter_six = c.Six.Step.SHU
	f.s.flags.tomb_mark = true
	f.update_walk()
	f.encounters = false
	check_fixtures()
	await check_terraces()
	await check_turns()
	if not stop:
		await plates()
	round_trip(false)
	if not stop:
		check(f.records.write(2), "unopened tomb after leaving empty-handed")
	round_trip(true, "sweep")
	if not stop:
		check(f.records.restore(2), "reload before taking the letter")
		f.encounters = false
	round_trip(true)
	var out := FileAccess.open(OUT + "game.json", FileAccess.WRITE)
	out.store_string(JSON.stringify(report))
	out.close()
	FileAccess.open(OUT + "trips.json", FileAccess.WRITE).store_string(JSON.stringify(trips))
	var direct := "res://build/fc2-run/jp/tomb/fc.json"
	if FileAccess.file_exists(direct):
		var rom: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(direct))
		for k in report:
			check(rom[k].size() == report[k].size(), "ROM count " + k)
			for i in report[k].size():
				var row := PackedInt32Array(rom[k][i])
				check(row == PackedInt32Array(report[k][i]), "ROM match " + k + str(i))
	print(
		"TOMB turns=",
		report.turns.size(),
		" walls=",
		report.walls.size(),
		" checks=",
		checks,
		" status=",
		"FAIL" if stop else "PASS"
	)
	quit(int(stop))
