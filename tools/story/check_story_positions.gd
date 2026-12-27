extends SceneTree
## 独立对照日版 $719E4 的 30 组记录。从落点输入行军，经两个真实出口回到世界图。
const AT := {
	1: Vector2i(8, 4),
	3: Vector2i(6, 4),
	5: Vector2i(3, 3),
	6: Vector2i(23, 6),
	7: Vector2i(7, 7),
	8: Vector2i(7, 7),
	9: Vector2i(23, 6),
	11: Vector2i(23, 6),
	24: Vector2i(13, 4),
	25: Vector2i(4, 3),
	28: Vector2i(12, 5)
}
const ROOMS := "0D 1E 16 R45-20 9A 13 21 22 3F 50 3A 34 5B 5B 5B 5B 9E 5B 5B 92 93 95 94 86 R47-28 R47-18 98 99 6F 96"
const TOWNS := "02 0A 10 0B 8C 09 1C 1D 3B 38 37 39 41 42 44 43 46 47 45 3C 4B 48 4C 4E 8D 8D 8E 90 R34-6 80"
const WORLD := [
	[321, 118],
	[347, 83],
	[319, 20],
	[259, 86],
	[287, 121],
	[321, 29],
	[237, 159],
	[233, 140],
	[233, 140],
	[247, 202],
	[311, 228],
	[203, 168],
	[189, 262],
	[247, 247],
	[241, 230],
	[297, 256],
	[297, 283],
	[261, 294],
	[217, 288],
	[233, 140],
	[119, 161],
	[165, 198],
	[119, 82],
	[55, 161],
	[203, 144],
	[203, 144],
	[193, 123],
	[173, 63],
	[215, 23],
	[225, 91]
]
const GATES := [
	[10, 14],
	[21, 21],
	[16, 8],
	[23, 19],
	[23, 9],
	[7, 21],
	[32, 7],
	[14, 9],
	[14, 9],
	[14, 14],
	[22, 8],
	[8, 20],
	[24, 7],
	[16, 17],
	[6, 9],
	[12, 18],
	[14, 17],
	[20, 9],
	[24, 7],
	[23, 11],
	[14, 11],
	[6, 12],
	[6, 8],
	[15, 13],
	[7, 7],
	[7, 22],
	[6, 7],
	[6, 7],
	[23, 8],
	[22, 7]
]
var steps := 0
var errors := 0


func _initialize():
	call_deferred("run")


func check(value: bool, stage: int, what: String):
	if value:
		return
	errors += 1
	printerr("FAIL ", stage, " ", what)


func exit_by_foot(app, c, i: int):
	var code: String = c.code
	var start := Vector2i(app.pos / 16)
	var todo := [start]
	var parent := {start: start}
	var origin := Vector2i(app.people.origin)
	var target := Vector2i(-999, -999)
	var k := 0
	while k < todo.size() and target.x == -999:
		var here: Vector2i = todo[k]
		k += 1
		for d: Vector2i in [Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP]:
			var at := here + d
			if parent.has(at) or app.doors.has(origin + at):
				continue
			var g: int = (
				app.grid.get_pixelv(at).g8 if Rect2i(Vector2i.ZERO, app.grid.get_size()).has_point(at) else -1
			)
			if g >= 10 or g == 8 or app.people.occupied(Vector2(at) * 16 + Vector2(8, 8)):
				continue
			parent[at] = here
			if g in [-1, 9]:
				target = at
				break
			todo.append(at)
	if target.x == -999:
		check(false, i, "no route from " + code + " " + str(start))
		return
	var route := []
	while target != start:
		route.push_front(target - parent[target])
		target = parent[target]
	for d in route:
		app.gate_delay = 0.
		app.walk(d, app.step_seconds(), 1)
		steps += 1
	check(c.code != code, i, "cannot leave " + code + " " + str(Vector2i(app.pos / 16)))


func run():
	AudioServer.set_bus_mute(0, true)
	var app = load("res://game/main.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	root.add_child(app)
	app.set_process(false)
	var c = app.front.campaign
	# 导出包的 res:// 是只读的。图鉴和测试存档共用独立的可写目录。
	app.front.field.records.folder = "user://qa_story_positions"
	c.new_game()
	var field = app.front.field
	field.encounters = false
	# 仅检查复归表本身。各章剧情专用测试另外从战斗结算走到下一事件。
	field.s.flags.chapter_two = c.Two.Step.AUDIENCE
	field.s.flags.chapter_two_view = "liu"
	field.s.flags.chapter_six = c.Six.Step.COMPLETE
	field.s.flags.end_done = true
	var rooms := ROOMS.split(" ")
	var towns := TOWNS.split(" ")
	var i := 0
	for row in c.recovery.db.points:
		check(row.room == rooms[i] and row.town == towns[i], i, "JP recovery maps")
		# 2 号点生效在刘备初到冀州时。送信后那一对挡门卫兵在此阶段尚未出现。
		field.s.chapter = 2 if i == 2 else 6
		var expected: Vector2i = AT.get(i, Vector2i(7, 6))
		field.s.flags.recovery = i
		c.recovery.place(c, i)
		check(c.code == rooms[i], i, "room " + c.code)
		check(
			Vector2i(app.pos / 16) == expected and app.facing[0] == Vector2.UP,
			i,
			"spawn " + c.code + " " + str(app.pos / 16)
		)
		check(app.valid(app.pos) and not app.people.occupied(app.pos), i, "blocked")
		check(app.history.size() == 2, i, "history")
		exit_by_foot(app, c, i)
		check(c.code == towns[i] and app.valid(app.pos), i, "street " + c.code)
		check(Vector2i(app.pos / 16) == Vector2i(GATES[i][0], GATES[i][1]), i, "door " + str(app.pos / 16))
		if app.history.size() == 1:
			exit_by_foot(app, c, i)
		check(c.code == ("00" if WORLD[i][1] < 180 else "01") and app.valid(app.pos), i, "world " + c.code)
		check(
			Vector2i(app.pos / 16) == Vector2i(WORLD[i][0], WORLD[i][1]) and app.history.is_empty(),
			i,
			"outside " + str(app.pos / 16)
		)
		if i == 28:
			for n in 3:
				app.gate_delay = 0.
				app.walk(Vector2.DOWN, app.step_seconds(), 1)
			check(Vector2i(app.pos / 16) == Vector2i(215, 26), i, "leave Huang's village on foot")
		i += 1
	check(i == 30, i, "incomplete recovery table")
	print("CHECKPOINTS ", i, " exits=", 2 * i, " steps=", steps, " errors ", errors)
	app.queue_free()
	await process_frame
	quit(int(errors > 0))
