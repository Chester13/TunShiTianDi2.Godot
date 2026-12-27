extends SceneTree
const Route = preload("res://game/world/story_paths.gd")


func _initialize():
	var path := "res://build/fc2-run/source/path-tests.json"
	var tests: Array = JSON.parse_string(FileAccess.get_file_as_string(path))
	var cases := {}
	var count := 0
	var failed := 0
	var frames := 0
	for row in tests:
		cases[row[0]] = true
		var actual := Route.segments(
			int(row[0]),
			Vector2i(row[2][0], row[2][1]),
			Vector2i(row[3][0], row[3][1]),
			int(row[4]),
			int(row[5]),
			int(row[6])
		)
		var expected: Array = []
		for seg in row[7]:
			expected.append(seg.map(func(x): return int(x)))
			frames += int(seg[2]) * 16 / int(seg[1])
		count += 1
		if actual != expected:
			if failed < 12:
				printerr("FAIL %05x %s want %s got %s" % [row[0], row[1], expected, actual])
			failed += 1
	if cases.size() != 105:
		failed += 1
	print("ROM PATHS ", cases.size(), " sites, ", count, " cases, ", frames, " frames, ", failed, " failures")
	quit(1 if failed else 0)
