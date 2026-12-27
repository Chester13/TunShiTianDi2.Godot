extends SceneTree
## 使用真实地图与固定镜头隔离环境层，并单独推进其时钟。只在传入 --output 时写截图。
const VIEWS := [
	["city", "02", 12, 16],
	["world", "00", 347, 89],
	["cave", "03", 12, 7],
	["mountain", "68", 57, 5],
	["village", "0F", 30, 24],
	["river", "00", 285, 122],
	["valley", "65", 17, 2],
	["houses", "0B", 23, 23],
	["hamlet", "09", 9, 17],
	["torch", "51", 21, 20],
	["island", "28", 39, 31],
	["nanjun", "42", 16, 12],
	["pass", "1B", 9, 17],
	["gate", "2E", 8, 17],
	["camp", "06", 24, 17],
	["stockade", "2C", 8, 25],
	["tomb", "54", 20, 15],
	["wall", "55", 40, 50],
	["turn", "56", 40, 29],
	["forest", "05", 23, 36],
	["coast", "27", 11, 3],
	["dam", "57", 32, 25],
	["burnt", "4F", 8, 17],
	["fires", "32", 8, 33],
	["fleet", "0C", 8, 8],
	["maze", "67", 64, 25],
]
const PATHS := [
	["mountain", "68", 57, 5],
	["crossing", "68", 12, 1],
	["valley", "65", 17, 2],
	["edge", "65", 41, 17],
	["stairs", "66", 42, 5],
	["highbridge", "66", 19, 20],
	["snow", "36", 139, 50],
	["fall", "36", 135, 18],
	["cliff", "36", 43, 18],
	["cavemouth", "62", 10, 6],
	["p49", "P49-18", 16, 25],
	["p61", "P61-10", 8, 16],
	["p65", "P65-5", 24, 18],
]
var game
var output := ""
var failures := 0


func _initialize():
	call_deferred("run")


func check(ok: bool, message: String):
	if not ok:
		failures += 1
		printerr("FAIL ", message)


func screen() -> Image:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func compare_pixels(a: Image, b: Image) -> Vector3i:
	var left := a.get_data()
	var right := b.get_data()
	var changed := 0
	var strong := 0
	var maximum := 0
	var stride := left.size() / (a.get_width() * a.get_height())
	for offset in range(0, left.size(), stride):
		if (
			left[offset] == right[offset]
			and left[offset + 1] == right[offset + 1]
			and left[offset + 2] == right[offset + 2]
		):
			continue
		var delta := 0
		for i in 3:
			delta = maxi(delta, absi(left[offset + i] - right[offset + i]))
		changed += 1
		if delta >= 12:
			strong += 1
		maximum = maxi(maximum, delta)
	return Vector3i(changed, strong, maximum)


func pose(view: Array):
	game.open_map(game.by_code[view[1]])
	game.place_test(view[2], view[3])
	game.fly = false
	game.form_up(Vector2.DOWN)
	game.paper.reset_camera()
	game.hidden_hud = true
	game.unlit = false


# 每张图在入口固定一帧。室内图集另看一处靠近台阶的机位，船阵也纳入。
# 用 --all-maps [--flat] [--fc] 可以比较两次运行的 FRAME 记录。
func map_views(tilted: bool) -> Array:
	var views := []
	for area in game.maps:
		views.append([area.code, area.code, area.start[0], area.start[1]])
		if int(area.kind) in [2, 3] and tilted:
			views.append([area.code + "-mid", area.code, 7, 6])
	return views


func check_ground(label: String):
	if not game.paper.visible:
		return
	var area = game.paper.city
	if not area.indoor:
		check(not area.court and not area.temple and area.loft == Vector4.ZERO, label + " outdoor dais")
		return
	check(
		not area.streamed and not area.platforms and not area.cliffs and not area.cave, label + " room relief"
	)
	check(not area.terrain_cover and game.paper.wildfire.count == 0, label + " room cover")
	var grid: Image = area.floor_grid
	for row in grid.get_height():
		for col in grid.get_width():
			if grid.get_pixel(col, row).g8 == 10:
				check(false, label + " indoor water")
				return


func sample(view: Array, args: PackedStringArray):
	pose(view)
	game.tilted = "--flat" not in args
	game.elapsed = 2.375
	game.capture_time = game.elapsed
	game.paper.evening = 1. if "--night" in args else 0.
	game.refresh()
	var label: String = view[0] + ("-night" if "--night" in args else "-day")
	var image := await screen()
	if output:
		check(image.save_png(output.path_join(label + ".png")) == OK, label)
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(image.get_data())
	print("FRAME ", label, " ", hash.finish().hex_encode())
	if "--all-maps" in args:
		check_ground(label)
		return
	if "--measure" in args:
		if game.air.local_style():
			check(game.air.shader_mat.get_shader_parameter("grid") != null, label + " terrain mask")
			print("SITES ", label, " ", game.air.shader_mat.get_shader_parameter("site_count"))
		var active: bool = game.air.visible
		var mat: ShaderMaterial = game.air.shader_mat
		var clock: float = mat.get_shader_parameter("seconds") if active else game.capture_time
		mat.set_shader_parameter("seconds", clock + .625)
		var moved := await screen()
		mat.set_shader_parameter("seconds", clock)
		game.air.hide()
		var clear := await screen()
		if output and "--air-layers" in args:
			check(clear.save_png(output.path_join(label + "-clear.png")) == OK, label + " clear")
			check(moved.save_png(output.path_join(label + "-moved.png")) == OK, label + " moved")
		var delta := compare_pixels(image, clear)
		print("AIR ", label, " type ", game.air.effect, " active ", active, " delta ", delta)
		if game.air.effect == game.air.Effect.CLEAR:
			check(not active and delta.x == 0, label + " indoor")
		else:
			check(active and delta.y > 0, label + " empty")
			check(moved.get_data() != image.get_data(), label + " particles stopped")
		game.refresh()
		var back := await screen()
		check(image.get_data() == back.get_data(), label + " fixed time")
	if "--preview" not in args:
		var t: float = game.capture_time
		game.capture_time = t + .625
		game.refresh()
		var next := await screen()
		check(image.get_data() != next.get_data(), label + " still")
		game.unlit = true
		game.refresh()
		check(not game.air.visible, label + " unlit")
		game.unlit = false
		game.refresh()


# 只写游戏实际绘制的帧。顺序为城市、大地图、洞窟、蜀栈道、花村和水边村庄。
func record_motion():
	if not output:
		check(false, "motion capture needs --output")
		return
	var raw := FileAccess.open(output.path_join("day.rgb"), FileAccess.WRITE)
	if not raw:
		check(false, "motion output")
		return
	var total := 0
	for index in [0, 1, 2, 3, 4, 7]:
		var view: Array = VIEWS[index]
		pose(view)
		game.tilted = true
		game.paper.evening = 0.
		game.capture_time = 1.
		game.elapsed = 1.
		game.refresh()
		await screen()
		var previous := PackedByteArray()
		var moving := 0
		for i in 240:
			game.elapsed = 1. + i / 60.
			game.capture_time = game.elapsed
			game.refresh()
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			image.convert(Image.FORMAT_RGB8)
			var bytes := image.get_data()
			if not previous.is_empty() and bytes != previous:
				moving += 1
			previous = bytes
			raw.store_buffer(bytes)
			total += 1
		check(moving > 225, view[0] + " animation stopped")
		print("MOTION ", view[0], " changed ", moving, " of 239")
	raw.flush()
	check(raw.get_error() == OK, "motion write")
	print("MOTION FRAMES ", total, " bytes ", raw.get_length())
	raw.close()


func run():
	var args := OS.get_cmdline_user_args()
	for arg in args:
		if arg.begins_with("--output="):
			output = arg.trim_prefix("--output=")
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
	AudioServer.set_bus_mute(0, true)
	game = load("res://game/main.tscn").instantiate()
	game.get_node("Music").settings_path = ""
	root.add_child(game)
	game.set_process(false)
	game.front.xuzhou()
	game.front.change(game.front.Mode.FIELD)
	game.front.field.encounters = false
	game.hdr_enabled = "--no-hdr" not in args
	game.capture_time = 0.
	if "--motion" in args:
		await record_motion()
	else:
		var views := PATHS if "--paths" in args else VIEWS
		if "--all-maps" in args:
			views = map_views("--flat" not in args)
		for view in views:
			await sample(view, args)
	print("AIR CHECKS errors ", failures)
	game.free()
	quit(int(failures > 0))
