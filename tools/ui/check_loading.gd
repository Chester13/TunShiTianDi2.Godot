extends SceneTree
## 新建隔离目录，检查预载与前台抢先进入、地图变体、同长度换档及从备份复原。
var game
var field
var records
var checks := 0
var failures := 0


func _initialize():
	call_deferred("run")


func check(ok: bool, message: String):
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", message)


func put(path: String, text: String):
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func check_slots():
	var path: String = records.path(1)
	field.s.gold = 111
	check(records.write(1), "write original")
	var copy: Dictionary = records.read(1)
	copy.state.gold = 123
	copy.trail.clear()
	var saved: Dictionary = records.read(1)
	check(saved.state.gold == 111 and saved.trail.size() == 2, "return isolated snapshots")
	var first := FileAccess.get_file_as_string(path)
	var body := first.substr(first.find("\n") + 1)
	var alternate := body.replace('"gold":111', '"gold":222')
	var second := alternate.sha256_text() + "\n" + alternate
	check(first.length() == second.length() and first != second, "same length fixture")
	put(path, second)
	check(records.read(1).state.gold == 222, "detect same-length replacement")
	put(path + ".bak", first)
	put(path, second.left(64) + "\n" + body)
	var backup: Dictionary = records.read(1)
	check(backup.get("from_backup", false) and backup.state.gold == 111, "reject modified primary")
	check(records.restore(1) and field.s.gold == 111, "restore backup")
	put(path, second)
	check(records.restore(1) and field.s.gold == 222, "restore repaired primary")
	field.s.gold = 333
	check(records.read(1).state.gold == 222, "playing does not mutate cache")
	check(records.erase(1) and records.read(1).is_empty(), "delete both copies")


func press(code: Key):
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	game._input(event)


func check_pending_load():
	# 工作者已经退出。手动控制完成时机，覆盖慢读、取消后完成、等待中存档变更。
	var pool = game.map_library
	pool.stop()
	var key: String = game.maps[game.index].key
	var path: String = records.path(1)
	var saved_gold: int = field.s.gold
	check(records.write(1), "pending load fixture")
	var intact := FileAccess.get_file_as_string(path)
	field.s.gold += 1
	var previous: Dictionary = field.s.duplicate(true)
	field.record_panel(false, true)
	field.current.pos = 0
	for action in ["cancel", "broken", "backup"]:
		pool._preparing[key] = true
		press(KEY_Z)
		check(field.current.id == "confirm" and field.current.pos == 0, "load prompt")
		press(KEY_DOWN)
		press(KEY_Z)
		for i in 5:
			press(KEY_Z)
		await process_frame
		check(field.current.id == "slots" and field.current.extra.get("loading_slot") == 1, "waiting")
		check(field.s == previous, "no changes while waiting")
		match action:
			"cancel":
				press(KEY_X)
				check(
					field.info.is_empty() and not field.current.extra.has("loading_slot"),
					"B cancels pending load"
				)
			"broken":
				put(path, "broken")
			"backup":
				put(path + ".bak", intact)
				put(path, "broken")
		pool._preparing.erase(key)
		await process_frame
		await process_frame
		if action == "backup":
			check(field.pages.is_empty() and field.s.gold == saved_gold, "recheck backup after wait")
		else:
			check(field.current.id == "slots" and field.s == previous, "keep progress after " + action)
			if action == "broken":
				check(field.info == "记录无法读取，当前进度已保留", "stale file rejected")
				put(path, intact)
	check(records.erase(1), "clean pending load fixture")


func check_maps():
	game.open_map(game.by_code["02"])
	var city = game.paper.city
	var pieces: int = city.pieces.size()
	game.open_map(game.by_code["0D"])
	game.open_map(game.by_code["02"])
	check(city == game.paper.city and game.paper.all_items.size() == pieces, "return to city")
	for item in city.pieces:
		check(not item.has("sprites") and not item.has("base_shadow"), "no scene nodes in layout")
	game.refresh()
	check(game.paper.city == city, "refresh reuses true-color layout")
	game.open_map(game.by_code["00"])
	var original: PackedByteArray = game.visual_grid.get_data()
	field.s.flags.powder_used = true
	game.update_story_pages()
	check(game.story_mask != 0 and original != game.visual_grid.get_data(), "story variant")
	check(game.paper.city.grid.get_data() == game.visual_grid.get_data(), "current foreground")
	field.s.flags.erase("powder_used")
	game.update_story_pages()
	check(game.visual_grid.get_data() == original, "restore story variant")
	game.open_map(game.by_code["03"])
	var original_grid: PackedByteArray = game.grid.get_data()
	field.s.found["59,277"] = true
	game.update_chests(game.maps[game.index], false, "59,277")
	check(game.grid.get_data() != original_grid, "chest opens")
	check(game.grid.get_data() == game.paper.city.grid.get_data(), "open chest foreground")
	field.s.found.erase("59,277")
	game.open_map(game.by_code["03"])
	check(
		game.grid.get_data() == original_grid and game.paper.city.grid.get_data() == original_grid,
		"loading a different save closes the chest"
	)


func run():
	AudioServer.set_bus_mute(0, true)
	game = load("res://game/main.tscn").instantiate()
	game.get_node("Music").settings_path = ""
	root.add_child(game)
	game.set_process(false)
	field = game.front.field
	records = field.records
	records.folder = "user://load_check_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	game.front.campaign.new_game()
	check(game.maps[game.index].code == "0D", "start in the audience hall")
	var trail: Array = game.history.duplicate(true)
	check_slots()
	game.open_map(game.by_code["02"])
	check(trail.size() == 2 and trail[0] == game.history[0], "world return")
	check(trail[1] == [game.by_code["02"], Vector2(168, 232), Vector2.DOWN], "hall exit")
	var started := Time.get_ticks_msec()
	var progress: Vector2i = game.map_library.progress()
	while progress.x < progress.y and Time.get_ticks_msec() - started < 60000:
		await process_frame
		progress = game.map_library.progress()
	check(progress.x == progress.y and progress.y == game.maps.size() - 1, "all unique maps loaded")
	await check_pending_load()
	check_maps()
	var pool = game.map_library
	check(pool.textures.bytes <= pool.textures.BUDGET, "large texture budget")
	print("PREPARED ", progress.x, " maps, ", pool.hits, " hits, ", pool.misses, " builds")
	game.queue_free()
	await process_frame
	await process_frame
	print("LOAD SAFETY ", checks, " checks, ", failures, " failures")
	quit(int(failures != 0))
