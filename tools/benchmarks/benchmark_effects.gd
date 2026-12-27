extends SceneTree
## 固定时钟后逐帧比较角色、地面和最终画面。--timing 测量与截图分开运行。

const PLACES := [
	"0D", "02", "03", "51", "55", "27", "31", "32", "36", "0C", "00", "0F", "68", "65", "0B", "28"
]
const FRAMES := 90
var app
var rid: RID
var samples := 0


func _initialize():
	call_deferred("run")


func set_area(code: String):
	app.tilted = true
	app.unlit = false
	app.hdr_enabled = true
	app.paper.dof = true
	app.paper.evening = 0.
	app.open_map(app.by_code[code])
	app.fly = false
	if code == "32":
		app.place_test(8, 33)
	elif code == "51":
		app.place_test(21, 20)
	elif code == "03":
		app.place_test(12, 7)
	elif code == "68":
		app.place_test(57, 5)
	elif code == "0F":
		app.place_test(30, 24)
	elif code == "0B":
		app.place_test(23, 23)
	elif code == "00":
		app.place_test(347, 89)
	app.refresh()


func snapshot(key: String):
	app.refresh()
	for i in 3:
		await RenderingServer.frame_post_draw
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(root.get_texture().get_image().get_data())
	print("FRAME ", key, " ", hash.finish().hex_encode())
	samples += 1


# 从同一机位向四侧移动再返回，覆盖建筑、摆件和底影进出取景范围的情况。
func pan_views():
	var offsets := [
		Vector2i.ZERO,
		Vector2i(14, 0),
		Vector2i(15, 1),
		Vector2i(0, 10),
		Vector2i(-14, 1),
		Vector2i(-15, 0),
		Vector2i(0, -10),
		Vector2i.ZERO
	]
	for code in ["02", "0B", "0F", "28", "32", "51", "68", "0D", "0C"]:
		set_area(code)
		var start := Vector2i(app.pos / 16.)
		var last: Vector2i = app.grid.get_size() - Vector2i.ONE
		app.capture_time = 2.375
		app.elapsed = app.capture_time
		for i in offsets.size():
			var point: Vector2i = (start + offsets[i]).clamp(Vector2i.ZERO, last)
			app.place_test(point.x, point.y)
			app.paper.reset_camera()
			if i > 0 and i < offsets.size() - 1:
				app.paper.move_camera(Vector2(.16 if i % 2 else -.17, .11 if i < 4 else -.07))
				app.paper.distance *= .84 if i % 2 else 1.19
			await snapshot("pan-" + code + "-" + str(i))
	print("PAN FRAMES ", samples)


func scenes():
	for rgb in [true]:
		for code in PLACES:
			set_area(code)
			var label := "%s-%d-" % [code, int(rgb)]
			app.elapsed = 1.875
			app.capture_time = app.elapsed
			await snapshot(label + "day")
			app.paper.dof = false
			await snapshot(label + "sharp")
			app.paper.dof = true
			app.hdr_enabled = false
			await snapshot(label + "nohdr")
			app.hdr_enabled = true
			app.unlit = true
			await snapshot(label + "plain")
			app.unlit = false
			app.tilted = false
			await snapshot(label + "flat")
			app.hdr_enabled = false
			await snapshot(label + "flat-nohdr")
			if code in ["03", "51"]:
				app.hdr_enabled = true
				app.pos = Vector2(12, 20)
				app.form_up(Vector2.RIGHT)
				await snapshot(label + "edge-flat")
				app.tilted = true
				await snapshot(label + "edge")
	print("LIGHT FRAMES ", samples)


func median(values: Array[float]) -> float:
	values.sort()
	return snappedf(values[values.size() / 2], .001)


func bench(code: String, flat := false):
	set_area(code)
	app.tilted = not flat
	var draw: Array[float] = []
	var update: Array[float] = []
	var gpu: Array[float] = []
	var cpu: Array[float] = []
	for i in FRAMES + 20:
		app.elapsed = float(i) / 60.
		app.capture_time = app.elapsed
		var tick := Time.get_ticks_usec()
		app.refresh()
		var ready := Time.get_ticks_usec()
		await RenderingServer.frame_post_draw
		await process_frame
		if i >= 20:
			draw.append((Time.get_ticks_usec() - tick) / 1000.)
			update.append((ready - tick) / 1000.)
			gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
			cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
	var info := {
		"area": code,
		"flat": flat,
		"frame_ms": median(draw),
		"cpu_ms": median(update),
		"submit_ms": median(cpu),
		"gpu_ms": median(gpu),
		"p95": snappedf(draw[floori((FRAMES - 1) * .95)], .001)
	}
	print("PROFILE ", JSON.stringify(info))


func run():
	rid = root.get_viewport_rid()
	app = load("res://game/main.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	root.add_child(app)
	app.set_process(false)
	app.front.xuzhou()
	app.front.change(app.front.Mode.FIELD)
	app.front.field.encounters = false
	app.hidden_hud = true
	while app.map_library.progress().x < app.map_library.progress().y:
		await process_frame
	if "--pan" in OS.get_cmdline_user_args():
		await pan_views()
	elif "--timing" in OS.get_cmdline_user_args():
		RenderingServer.viewport_set_measure_render_time(rid, true)
		for code in ["0D", "02", "03", "51", "32", "00", "68", "0F", "0B"]:
			await bench(code)
		await bench("03", true)
		await bench("00", true)
		RenderingServer.viewport_set_measure_render_time(rid, false)
	else:
		await scenes()
	app.free()
	quit()
