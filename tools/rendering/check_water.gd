extends SceneTree
## 用实机的原画相位、视角和离屏层检查水面。兼容 --main-pack 和 --phone-view。
const SPOTS := [
	["tan", "00", 232, 160],
	["bridge", "00", 243, 140],
	["sea", "00", 337, 163],
	["south", "01", 296, 211],
	["town", "3B", 15, 11],
	["village", "0B", 23, 22],
	["grove", "05", 55, 11],
	["fleet", "0C", 8, 8],
	["city", "02", 12, 16],
	["cave", "2A", 55, 25]
]
var host
var errors := 0
var args := OS.get_cmdline_user_args()
var target := "user://water"


func _initialize():
	for a in args:
		if a.begins_with("--out="):
			target = a.trim_prefix("--out=")
	call_deferred("run")


func check(ok: bool, reason: String):
	if ok:
		return
	errors += 1
	printerr("FAIL ", reason)


func draw_frame(tick: int, light_tick: int):
	host.elapsed = tick / 60.
	host.capture_time = light_tick / 60.
	host.refresh()
	if host.air.visible:
		host.air.shader_mat.set_shader_parameter("seconds", host.capture_time)
	for i in 3:
		await RenderingServer.frame_post_draw


func capture(tick: int, light_tick: int, name: String):
	await draw_frame(tick, light_tick)
	var image: Image = root.get_texture().get_image()
	check(image.get_width() > 0, name + " viewport")
	check(image.save_png(target.path_join(name + ".png")) == OK, name + " save")
	return image


# 固定光照和镜头，在主角右侧水面上比对右移、静止和左移三个取样位置。
func check_flow(first: Image, label: String):
	var step: Image = await capture(30, 0, label + "-right")
	var mat: ShaderMaterial = host.paper.backdrop.material if host.tilted else host.mat
	check(mat.get_shader_parameter("phase") == 0, label + " original water palette")
	check(is_equal_approx(mat.get_shader_parameter("water_offset"), .125), label + " flow clock")
	# 反光时钟锁住时，亮点留在原地。跟踪两段等长时间内的水纹变化，
	# 让静止的反光、岸影和屏幕滤镜在做差时抵消，避免把它们当成静止的水。
	await draw_frame(60, 0)
	var next: Image = root.get_texture().get_image()
	var loop: Image = await capture(240, 0, label + "-loop")
	check(first.get_data() == loop.get_data(), label + " seamless loop")
	var offset := maxi(1, roundi(2. * host.zoom))
	var size := first.get_size()
	var right := 0
	var left := 0
	var still := 0
	for y in range(roundi(size.y * .46), roundi(size.y * .54), 2):
		for x in range(roundi(size.x * .60), roundi(size.x * .73), 2):
			var change := step.get_pixel(x, y).g8 - first.get_pixel(x, y).g8
			right += absi(change - (next.get_pixel(x + offset, y).g8 - step.get_pixel(x + offset, y).g8))
			left += absi(change - (next.get_pixel(x - offset, y).g8 - step.get_pixel(x - offset, y).g8))
			still += absi(change - (next.get_pixel(x, y).g8 - step.get_pixel(x, y).g8))
	print("FLOW ", label, " dx=", offset, " right=", right, " left=", left, " still=", still)
	check(right < mini(still, left), label + " visible movement to the right")
	if host.mobile_world and not host.tilted:
		var start: Image = await capture(2, 0, label + "-start")
		check(start.get_data() != first.get_data(), label + " subpixel movement")


# 单独走四分之一秒的反光时钟。相机、云影和原水格都不动，检查确有局部亮点在游走。
func check_glints(label: String):
	await draw_frame(0, 0)
	var mat: ShaderMaterial = host.paper.backdrop.material if host.tilted else host.mat
	var surface: Viewport = host.mobile_world.buffer if host.mobile_world else root
	mat.set_shader_parameter("cloud_seconds", 0.)
	var frames: Array[Image] = []
	for t in [0., .25]:
		mat.set_shader_parameter("time_s", t)
		for i in 3:
			await RenderingServer.frame_post_draw
		frames.append(surface.get_texture().get_image())
	mat.set_shader_parameter("cloud_seconds", -1.)
	mat.set_shader_parameter("time_s", 0.)
	var size := frames[0].get_size()
	var bright := 0
	var total := 0
	for y in range(roundi(size.y * .40), roundi(size.y * .57)):
		for x in range(roundi(size.x * .60), roundi(size.x * .73)):
			var a := frames[0].get_pixel(x, y).g8
			var b := frames[1].get_pixel(x, y).g8
			if absi(a - b) > 22 and maxi(a, b) > 190:
				bright += 1
			total += 1
	print("GLINTS ", label, " moving=", bright, "/", total)
	check(bright * 1000 > total and bright * 4 < total, label + " local glints without full-water flash")


# 固定水纹相位和日照，沿纵向走过一个原图像素。直接检查手机地表缓冲，
# 排除角色、屏幕滤镜和放大倍率。逐行取绝对差，整片平均会漏掉窄亮带。
func check_camera_motion(label: String):
	var origin: Vector2 = host.pos
	var previous: Image
	var peak := 0.
	var motion := 0.
	for i in 9:
		host.pos = origin + Vector2.DOWN * (i / 8.)
		await draw_frame(0, 0)
		var frame: Image = host.mobile_world.buffer.get_texture().get_image()
		if previous:
			var width := frame.get_width()
			var height := frame.get_height()
			var x0 := roundi(width * .60)
			var x1 := roundi(width * .73)
			for y in range(roundi(height * .25), roundi(height * .60)):
				var row := 0.
				for x in range(x0, x1):
					row += absi(frame.get_pixel(x, y).g8 - previous.get_pixel(x, y).g8)
				peak = maxf(peak, row / (x1 - x0))
				motion += row
		previous = frame
	host.pos = origin
	print("PAN ", label, " peak row delta=", peak)
	check(motion > 0. and peak < 16., label + " moving camera without row flicker")


func run():
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(target)) != OK:
		printerr("FAIL water output")
		quit(1)
		return
	AudioServer.set_bus_mute(0, true)
	host = load("res://game/maps.tscn").instantiate()
	root.add_child(host)
	host.set_process(false)
	host.set_process_input(false)
	host.get_node("Overlay").hide()
	for i in 4:
		await RenderingServer.frame_post_draw
	check((host.mobile_world != null) == ("--phone-view" in args or OS.has_feature("android")), "renderer")
	for view in SPOTS:
		host.open_map(host.by_code[view[1]])
		host.pos = Vector2(view[2], view[3]) * 16. + Vector2(8, 8)
		host.form_up(Vector2.UP, true)
		host.fly = false
		host.hidden_hud = true
		host.gait = 0
		host.tilted = true
		var label: String = view[0]
		print("WATER ", label, " ", view[1], " ", host.maps[host.index].name, " ", host.frame_count)
		if "--film" in args and label in ["tan", "town"]:
			for frame in 128:
				await capture(frame * 2, frame * 2, label + "-movie-%03d" % frame)
		if "--film" in args:
			continue
		var first: Image = await capture(0, 0, label)
		if "--quick" in args:
			continue
		if label in ["sea", "south"]:
			await check_flow(first, label)
			await check_glints(label)
			if host.mobile_world:
				await check_camera_motion(label)
			host.tilted = false
			var flat: Image = await capture(0, 0, label + "-flat")
			await check_flow(flat, label + "-flat")
			await check_glints(label + "-flat")
			continue
		host.tilted = false
		await capture(0, 0, label + "-flat")
		host.tilted = true
		if label in ["tan", "bridge"]:
			var moved: Image = await capture(30, 0, label + "-right")
			var loop: Image = await capture(240, 0, label + "-loop")
			check(
				first.get_data() != moved.get_data() and first.get_data() == loop.get_data(),
				label + " world water"
			)
		elif label in ["town", "village", "grove"]:
			var changed := false
			for i in range(1, host.frame_count):
				var step: Image = await capture(16 * i, 0, label + "-step%02d" % i)
				changed = changed or step.get_data() != first.get_data()
			var loop: Image = await capture(host.frame_count * 16, 0, label + "-loop")
			check(changed and first.get_data() == loop.get_data(), label + " complete animation")
		if label in ["tan", "town", "village", "grove"]:
			var shine: Image = await capture(0, 12, label + "-light")
			check(shine.get_data() != first.get_data(), label + " light")
			host.unlit = true
			await capture(0, 0, label + "-unlit")
			host.unlit = false
	print("WATER checks ", SPOTS.size(), " scenes ", errors, " failures")
	quit(1 if errors else 0)
