extends SceneTree
## 遍历真彩地图，验证环境分类、灯位、视角和材质状态。
const Air = preload("res://game/rendering/map_air.gd")
const Tomb = preload("res://game/world/tomb.gd")
var failures := 0
var checks := 0


func check(ok: bool, key: String):
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", key)


func _initialize():
	call_deferred("run")


func lamps(controller: MapAir, entry: Dictionary, tomb):
	var code: String = entry.code
	var expected := PackedVector4Array()
	for loc in entry.fires:
		expected.append(Vector4(loc[0], loc[1], 0., Air.Site.BRAZIER))
	for row in tomb.data.objects.get(code, []):
		var x: float = row[0] * 16. + 8.
		var y: float = row[1] * 16.
		match int(row[2]):
			Tomb.WALL:
				for offset in [-4., 4.]:
					expected.append(Vector4(x + offset, y + 8., 0., Air.Site.WALL_LAMP))
			Tomb.BOWL:
				expected.append(Vector4(x, y + 4., 0., Air.Site.BRAZIER))
	var mat := controller.shader_mat
	var bound: PackedVector4Array = mat.get_shader_parameter("sites")
	check(mat.get_shader_parameter("site_count") == expected.size(), code + " lamps")
	check(bound.slice(0, expected.size()) == expected, code + " lamp positions")
	if code in ["54", "55", "56"]:
		check(expected.size() == {"54": 10, "55": 8, "56": 4}[code], code + " tomb fixtures")


func check_fragments(controller: MapAir):
	var sheet := Air.fragments().get_image()
	check(controller.texture == Air.fragments(), "original map mask")
	check(controller.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "no smoothing")
	check(sheet.get_size() == Vector2i(10, 72), "two motifs per group")
	var totals := [7, 4, 4, 5, 6, 9, 13, 9, 5, 5, 21, 9]
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(sheet.get_data())
	check(
		hash.finish().hex_encode() == "e0b12e50e9385d3b708e5585440d48be7d18c544b20b95af0ca56a544672527e",
		"all original alpha masks"
	)
	for i in totals.size():
		var pixels: Array[Vector2i] = []
		for y in Air.CELL.y:
			for x in Air.CELL.x:
				var pixel := sheet.get_pixel(x, i * Air.CELL.y + y)
				if pixel.a8 != 0:
					pixels.append(Vector2i(x, y))
		check(pixels.size() == totals[i] and pixels.size() >= 4, "intact original pixel cluster " + str(i))
		if pixels.is_empty():
			continue
		# 防止图集更新后混入散落的亮点或十字形图案。
		var connected: Array[Vector2i] = [pixels[0]]
		var cursor := 0
		var cross := false
		while cursor < connected.size():
			var center: Vector2i = connected[cursor]
			cursor += 1
			var arms := 0
			for delta: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var neighbor := center + delta
				if neighbor in pixels:
					arms += 1
					if neighbor not in connected:
						connected.append(neighbor)
			if arms == 4:
				cross = pixels.all(func(q): return q.x == center.x or q.y == center.y)
		check(connected.size() == pixels.size(), "no detached dot " + str(i))
		check(not cross, "no cross " + str(i))


func run():
	var entries: Array = preload("res://data/maps/index.json").data.duplicate(true)
	var controller := Air.new()
	var tomb := Tomb.new()
	root.add_child(controller)
	check_fragments(controller)
	for mat in [controller._local, controller._weather]:
		# 环境不接受战斗贴图或字形图集。
		for param in mat.shader.get_shader_uniform_list():
			if param.type == TYPE_OBJECT:
				check(param.name in ["grid", "scene"], "unexpected particle texture " + param.name)
	var counts := {}
	var by_code := {}
	for entry: Dictionary in entries:
		var fires := PackedVector2Array()
		for fire in entry.fires:
			fires.append(Vector2(fire[0], fire[1]))
		var mask := tomb.append_lights(entry.code, fires)
		controller.select_map(entry, null, fires, mask)
		controller.update_view(Vector2(1280, 720), 3., Vector2(120, 150), 2.5, true)
		var effect := controller.effect
		var label: String = entry.code
		check(controller.visible == (effect != Air.Effect.CLEAR), label + " visible")
		if controller.visible:
			check(controller.shader_mat.get_shader_parameter("seconds") == 2.5, label + " clock")
			check(controller.shader_mat.get_shader_parameter("eye") == Vector2(120, 150), label + " eye")
			check(controller.multimesh.visible_instance_count > 0, label + " instances")
		counts[effect] = counts.get(effect, 0) + 1
		by_code[label] = effect
		var inside: bool = int(entry.kind) in [2, 3] and label != "0C"
		check(inside == (effect == Air.Effect.CLEAR), label + " indoor")
		if effect in [Air.Effect.CAVERN, Air.Effect.TOMB]:
			lamps(controller, entry, tomb)
		if controller.local_style():
			var mat := controller.shader_mat
			check(mat.get_shader_parameter("bank") == int(entry.bank), label + " bank")
			check(mat.get_shader_parameter("map_kind") == int(entry.kind), label + " terrain")
			check(
				mat.get_shader_parameter("ambient_count") >= mat.get_shader_parameter("water_start"),
				label + " water"
			)
		controller.update_view(Vector2(1280, 720), 3., Vector2(120, 150), 2.5, false)
		check(not controller.visible, label + " unlit")
	var groups := {
		Air.Effect.CITY: ["02", "42", "8C"],
		Air.Effect.FIELD: ["00", "01"],
		Air.Effect.CAVERN: ["03", "51"],
		Air.Effect.VILLAGE: ["09", "0B", "0F", "28"],
		Air.Effect.RIDGE: ["36", "62", "65", "66", "68", "P49-18", "P61-10", "P65-5"],
		Air.Effect.PASS: ["1B", "2E", "31"],
		Air.Effect.CAMP: ["06", "2C", "R103-14"],
		Air.Effect.TOMB: ["54", "55", "56", "58", "59", "5A"],
		Air.Effect.FOREST: ["05", "P61-3"],
		Air.Effect.ASH: ["4F"],
		Air.Effect.EMBERS: ["32"],
		Air.Effect.DUST: ["67"],
		Air.Effect.COAST: ["0C", "27", "57", "5E", "63", "P25-16"]
	}
	for kind in groups:
		for code in groups[kind]:
			check(by_code.get(code) == kind, code + " classification")
	print("AIR TYPES ", counts, " maps ", entries.size(), " checks ", checks, " errors ", failures)
	controller.free()
	quit(int(failures > 0))
