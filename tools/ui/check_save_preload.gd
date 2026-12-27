extends SceneTree
## 标题预载只优化最近存档的首帧，不能让旧进度出现在另一个存档或新游戏里。

const Records = preload("res://game/state/records.gd")
const LoadAhead = preload("res://game/main/load_ahead.gd")

var game
var field
var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func run() -> void:
	AudioServer.set_bus_mute(0, true)
	# 每次都从空的临时进度起步，不读写个人游戏记录。
	game = load("res://game/maps.tscn").instantiate()
	game.get_node("Music").settings_path = ""
	root.add_child(game)
	game.set_process(false)
	field = game.front.field
	var root_path := "user://tests/preload-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	field.records.folder = root_path.path_join("new")
	game.front.campaign.new_game()
	field.records.folder = root_path.path_join("load")
	var recent: Dictionary = field.records.snapshot().duplicate(true)
	_prepare_collection(recent)
	recent.state.flags.powder_used = true
	var untouched: Dictionary = recent.duplicate(true)
	field.slots = [{}, recent]
	field.saved_slot = 2
	var library = game.map_library
	var untouched_grid: PackedByteArray = library.images.image("grids/00.png").get_data()
	game.add_child(LoadAhead.new())
	var started := Time.get_ticks_msec()
	var progress: Vector2i = library.progress()
	while progress.x < progress.y and Time.get_ticks_msec() - started < 60000:
		await process_frame
		progress = library.progress()
	check(progress.x > 0 and progress.x == progress.y, "preload finished")
	check(field.slots[1] == untouched and not field.s.flags.get("powder_used", false), "snapshot isolated")
	check(library.images.image("grids/00.png").get_data() == untouched_grid, "source unchanged")
	_check_collection()
	check_worlds(untouched_grid)
	game.queue_free()
	await process_frame
	await process_frame
	print("SAVED WORLD ", checks, " checks, ", failures, " failures")
	quit(int(failures > 0))


# 只写本次测试专用目录。直接换文件，模拟预载后玩家替换了同一份图鉴。
func _write_fixture(file: String, data: Dictionary, corrupt := false) -> void:
	var body := JSON.stringify(data)
	var handle := FileAccess.open(file, FileAccess.WRITE)
	check(handle != null, "write " + file.get_file())
	if handle == null:
		return
	handle.store_line("invalid" if corrupt else body.sha256_text())
	handle.store_string(body)
	handle.close()


func _enemy(wins: int) -> Dictionary:
	return {
		"id": 4,
		"chapter": 1,
		"place": "徐州",
		"wins": wins,
		"max_hp": 100,
		"strength": 40,
		"iq": 40,
		"speed": 40,
		"ap": 40,
		"ac": 40,
		"gear": [1, 2],
	}


func _book(wins: int) -> Dictionary:
	return {"version": 1, "enemy_book": [_enemy(wins)], "ally_book": {}}


func _prepare_collection(record: Dictionary) -> void:
	var records = field.records
	var path: String = records.collection_path()
	check(records.store_file(path, _book(3), true), "valid initial collection")
	var old := record.duplicate(true)
	old.state.erase("ally_book")
	old.state.flags.yan_joined = true
	old.state.enemy_book = [_enemy(5)]
	check(records.store_file(records.path(1), old), "first independent save")
	old.state.enemy_book = [_enemy(8)]
	check(records.store_file(records.path(2), old), "second independent save")


func _check_collection() -> void:
	var records = field.records
	var path: String = records.collection_path()
	check(records.shared.folder != records.folder, "preview did not import any slots")
	check(not records._collection_preview.is_empty(), "collection decoded off the main thread")
	check(not FileAccess.file_exists(path + ".bak"), "preview did not write a backup")
	var previous := FileAccess.get_file_as_bytes(path)
	_write_fixture(path, _book(7))
	check(FileAccess.get_file_as_bytes(path).size() == previous.size(), "same length replacement")
	check(records.parse(path, true) == _book(7), "changed file takes precedence over preview")

	# 先预读，再破坏主文件。不能因为内存里还有旧图鉴而绕开备份。
	records.accept_collection(Records.read_document(path))
	_write_fixture(path + ".bak", _book(6))
	_write_fixture(path, _book(9), true)
	check(records.parse(path, true).is_empty(), "damaged collection is rejected")
	var initial: Dictionary = records.read(2)
	if initial.is_empty():
		check(false, "missing second independent save")
		return
	_write_fixture(records.path(2) + ".bak", initial)
	_write_fixture(records.path(2), initial, true)
	var summary: Dictionary = records.read_summary(2)
	check(summary.get("from_backup", false), "summary kept the backup marker")
	check(not summary.state.has("enemy_book"), "summary skipped the collection")
	for key in Records.SUMMARY_FIELDS:
		check(summary.state[key] == initial.state[key], "summary field " + key)
	summary.state.flags.clear()
	summary.state.order.clear()
	summary.at[0] = "invalid"
	var backup: Dictionary = records.read(2)
	check(backup.state == initial.state and backup.at == initial.at, "summary cannot change the saved state")
	check(backup.get("from_backup", false), "damaged slot fell back to backup")
	records.shared.load_folder(records)
	var book: Dictionary = records.shared.data
	check(
		book.ally_book.is_empty() and not records._verified.has(records.path(1)), "no automatic scan of slots"
	)
	check(
		book.enemy_book.size() == 1 and book.enemy_book[0].wins == 6,
		"only the shared backup supplies the book"
	)
	check(records.parse(path + ".bak", true) == _book(6), "collection backup retained after recovery")
	check(records.parse(path, true) == book, "repaired primary collection verified")
	if not book.enemy_book.is_empty():
		book.enemy_book[0].gear.clear()
	if not backup.is_empty():
		backup.state.order.clear()
	var reread: Dictionary = records.read(2)
	check(reread.get("state") == initial.state, "snapshot and restored save own independent data")
	check(not reread.state.has("ally_book"), "collection left cached state untouched")
	records.folder += "-other"
	check(records.read(2).is_empty() and records._collection_preview.is_empty(), "folder caches isolated")


func check_worlds(untouched_grid: PackedByteArray) -> void:
	var library = game.map_library
	var hits: int = library.hits
	game.open_map(game.by_code["00"])
	var original: PackedByteArray = game.visual_grid.get_data()
	check(game.grid.get_data() == untouched_grid and game.story_mask == 0, "new game grid")
	check(library.hits == hits + 1, "base still prepared")
	var start: Vector2 = game.pos
	game.pos = Vector2(58.5, 336.5) * 16.
	game.refresh()
	check(game.island_view and game.visual_grid.get_data() != original, "island view")
	check(game.paper.city.grid.get_data() == game.visual_grid.get_data(), "island layout")
	game.pos = start
	game.refresh()
	check(not game.island_view and game.visual_grid.get_data() == original, "mainland view")
	field.s.flags.powder_used = true
	hits = library.hits
	game.update_story_pages()
	var changed: PackedByteArray = game.visual_grid.get_data()
	check(library.hits == hits + 1, "saved world prepared")
	check(game.story_mask == 1 << 2 and changed != original, "saved bridge")
	check(game.paper.city.grid.get_data() == changed, "saved foreground")
	# 未预载的第三种进度必须走正常建图。切回最近档后即使图号相同也要恢复原分屏。
	var misses: int = library.misses
	field.s.flags.north_done = true
	game.update_story_pages()
	check(library.misses == misses + 1 and game.visual_grid.get_data() != changed, "different save rebuilt")
	field.s.flags.erase("north_done")
	game.update_story_pages()
	check(
		game.visual_grid.get_data() == changed and game.paper.city.grid.get_data() == changed,
		"recent restored"
	)
	game.refresh()
	check(game.visual_grid.get_data() == changed, "refresh retains story terrain")
	field.s.flags.erase("powder_used")
	game.update_story_pages()
	check(game.grid.get_data() == untouched_grid, "return to new game")
	check(
		game.visual_grid.get_data() == original and game.paper.city.grid.get_data() == original,
		"no stale progress"
	)
