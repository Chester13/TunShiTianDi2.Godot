extends SceneTree
## 连续走遍两套配色，检查冷地图不会留下整张未压缩的投影和反射图。
var app
var faults := 0


func _initialize():
	call_deferred("run")


func verify(ok: bool, message: String):
	if not ok:
		faults += 1
		printerr("FAIL ", message)


func inspect(pass_index: int):
	var library = app.map_library
	var cold := 0
	var cold_bytes := 0
	for area in library._areas.values():
		if area in library._resident:
			continue
		for img in [area.layout.shade_map, area.layout.mirror]:
			if img != null and img.get_data_size() >= 32768:
				cold += 1
				cold_bytes += img.get_data_size()
	var memory := roundi(OS.get_static_memory_usage() / 1048576.)
	var textures := roundi(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.)
	print(
		"RESIDENT ",
		pass_index,
		" areas ",
		library._resident.size(),
		" cold ",
		cold,
		" bytes ",
		cold_bytes,
		" ram ",
		memory,
		" textures ",
		textures,
		" hits ",
		library.hits,
		" builds ",
		library.misses,
		" peak MiB ",
		roundi(OS.get_static_memory_peak_usage() / 1048576.)
	)
	verify(cold == 0, "large surface left in inactive layouts")
	verify(library._resident.size() <= library.RESIDENT_AREAS, "active layout count")
	verify(
		library.textures.bytes <= library.textures.BUDGET and library.textures.bytes >= 0,
		"texture cache budget"
	)


func run():
	app = load("res://game/main.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	root.add_child(app)
	app.set_process(false)
	app.front.xuzhou()
	app.front.change(app.front.Mode.FIELD)
	app.front.field.encounters = false
	app.capture_time = 1.25
	while app.map_library.progress().x < app.map_library.progress().y:
		await process_frame
	inspect(0)
	for round_index in 3:
		for i in app.maps.size():
			app.open_map(i)
			if i % 10 == 0:
				await process_frame
		await process_frame
		inspect(round_index + 1)
	app.free()
	print("RESIDENCY errors ", faults)
	quit(int(faults > 0))
