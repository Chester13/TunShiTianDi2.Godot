extends SceneTree
## 在两个版本上以相同窗口尺寸运行，按标签比较原贴图、投影和最终画面的 SHA-256。
## 显卡读回只在这个离线检查中使用，计时不含截图或校验。

var samples := 0
var unique := {}
var texture_bytes := 0
var painted := 0
var full_quads := 0
var shots := ""
var variants := {"tactic": {}, "fire": {}, "area": {}, "weather": {}}


func _initialize():
	call_deferred("run")


func digest(bytes: PackedByteArray) -> String:
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(bytes)
	return hash.finish().hex_encode()


func texture(label: String, tex: Texture2D):
	var image := tex.get_image()
	var bytes := image.get_data()
	if not unique.has(tex):
		texture_bytes += bytes.size()
		unique[tex] = true
	print("TEX ", label, " ", image.get_size(), " ", digest(bytes))


func frame(label: String, keep := false):
	await RenderingServer.frame_post_draw
	var shot := root.get_texture().get_image()
	var signature := digest(shot.get_data())
	variants[label.get_slice("-", 0)][signature] = true
	print("FRAME ", label, " ", signature)
	samples += 1
	if keep and not shots.is_empty():
		assert(shot.save_png(shots.path_join(label + ".png")) == OK)


func bench_tactics(art, feet: PackedVector2Array):
	var rid := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	art.light.set_shader_parameter("hdr", true)
	for mask in [1023, 31]:
		var gpu: Array[float] = []
		var cpu: Array[float] = []
		var submit: Array[float] = []
		for loop in 10:
			for id in art.clips:
				var clip: Dictionary = art.clips[id]
				for i in clip.frames[0].size():
					var t: float = (i * clip.step + .5) / clip.ticks
					var tick := Time.get_ticks_usec()
					art.present(feet, mask, t, id)
					var end := Time.get_ticks_usec()
					await RenderingServer.frame_post_draw
					await process_frame
					if loop >= 2:
						cpu.append((end - tick) / 1000.)
						gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
						submit.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
		cpu.sort()
		gpu.sort()
		submit.sort()
		var mid := gpu.size() / 2
		print(
			"TACTICS ",
			JSON.stringify(
				{
					"mask": mask,
					"frames": gpu.size(),
					"cpu_ms": cpu[mid],
					"gpu_ms": gpu[mid],
					"p95": gpu[int(gpu.size() * .95)],
					"submit_ms": submit[mid]
				}
			)
		)
	RenderingServer.viewport_set_measure_render_time(rid, false)


# 覆盖近景火计、远景火线和天书雨，三组均使用战斗内部时钟。
func climate(stage, feet: PackedVector2Array):
	stage.burning.prepare(stage.fire)
	var timing := "--timing" in OS.get_cmdline_user_args()
	var rid := root.get_viewport_rid()
	if timing:
		RenderingServer.viewport_set_measure_render_time(rid, true)
	for label in ["attack", "distant", "rain"]:
		var gpu: Array[float] = []
		var cpu: Array[float] = []
		for i in 540 if timing else 52:
			var seconds := (i * (1. if timing else 7.) + 1.) / 60.
			var tick := Time.get_ticks_usec()
			match label:
				"attack":
					if not timing:
						stage.fire.light.set_shader_parameter("hdr", i < 26)
					stage.fire.present(feet, 1023, fmod(seconds, 1.), i % 5 != 0)
				"distant":
					var k: int = [3, 4, 5, 6, 2][int(i / 10) % 5]
					stage.burning.flanks = k == 4
					stage.burning.origin_x = .38 if k == 5 else .5
					stage.burning.effect.set_shader_parameter("hdr", timing or i % 3 != 0)
					stage.burning.advance(k, seconds, k == 2, minf(1., seconds * 1.25), .4 if k == 6 else 0.)
				"rain":
					stage.rain_drops.advance(seconds, clampf(seconds / .8, .1, 1.))
			var elapsed := Time.get_ticks_usec() - tick
			if timing:
				await RenderingServer.frame_post_draw
				await process_frame
				if i >= 60:
					cpu.append(elapsed / 1000.)
					gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
			else:
				await frame("weather-%s-%02d" % [label, i], i == 11)
		if timing:
			gpu.sort()
			cpu.sort()
			var mid := gpu.size() / 2
			print(
				"CLIMATE ",
				label,
				" ",
				JSON.stringify(
					{
						"frames": gpu.size(),
						"cpu_ms": cpu[mid],
						"gpu_ms": gpu[mid],
						"gpu_p95": gpu[int(gpu.size() * .95)]
					}
				)
			)
		stage.fire.hide()
		stage.burning.hide()
		stage.rain_drops.hide()
	if timing:
		RenderingServer.viewport_set_measure_render_time(rid, false)


func battle():
	var stage := load("res://game/battle/battle_canvas.gd").new() as ColorRect
	stage.size = root.size
	root.add_child(stage)
	stage.setup()
	stage.show()
	stage.fit()
	var fire = stage.fire
	var tactics = stage.tactics
	var start := Time.get_ticks_usec()
	fire.prepare()
	tactics.prepare()
	print("PREP_US ", Time.get_ticks_usec() - start)
	# 脱离背景，左右两套原帧同时叠到深色底上，包含小数脚点与群体命中。
	stage.material = null
	stage.color = Color("172238")
	for item in stage.formation.get_children():
		if item != fire and item != tactics:
			item.hide()
	var feet := PackedVector2Array()
	for side in 2:
		for i in 5:
			feet.append(Vector2(155 + 656 * side + i % 2 * 330, 146 + int(i / 2) * 224))
	feet[2] += Vector2(.375, .667)
	if "--weather" in OS.get_cmdline_user_args():
		await climate(stage, feet)
		stage.free()
		return
	if "--timing" in OS.get_cmdline_user_args():
		await bench_tactics(tactics, feet)
		stage.free()
		return
	for i in fire.frames.size():
		texture("fire-%02d" % i, fire.frames[i])
	texture("ember", fire.fleck)
	for id in tactics.clips:
		for side in 2:
			var group: Array = tactics.clips[id].frames[side]
			for i in group.size():
				texture("tactic-%d-%d-%02d" % [id, side, i], group[i])
	print("POSES_AND_EMBER ", unique.size(), " BYTES ", texture_bytes)
	texture("rising-bloom", fire.rising_glow)
	for id in tactics.clips:
		for side in 2:
			for glow in tactics.clips[id].bloom[side]:
				if glow and not unique.has(glow):
					texture("glow-%d" % unique.size(), glow)
	print("DISTINCT_TEXTURES ", unique.size(), " BYTES ", texture_bytes)
	stage.weather.prepare(stage)
	for i in stage.weather.spray.size():
		texture("spray-%d" % i, stage.weather.spray[i])
	for hdr in [true, false]:
		fire.light.set_shader_parameter("hdr", hdr)
		tactics.light.set_shader_parameter("hdr", hdr)
		for large in [false, true]:
			var ticks := 79 if large else 49
			for i in 16 if large else 10:
				var t := (i * 5 + 1.) / ticks
				fire.present(feet, 1023, t, large)
				await frame("fire-%d-%d-%02d" % [int(hdr), int(large), i], i == 8 and large)
		fire.hide()
		for id in tactics.clips:
			var clip: Dictionary = tactics.clips[id]
			for i in clip.frames[0].size():
				var t: float = (i * clip.step + .5) / clip.ticks
				tactics.present(feet, 1023, t, id)
				var area := 64 * 64
				if clip.has("regions"):
					var bounds: Vector4 = tactics.light.get_shader_parameter("glow_bounds")
					area = roundi((bounds.z - bounds.x) * (bounds.w - bounds.y) * 64 * 64)
				painted += area * tactics.sprites.size()
				full_quads += 64 * 64 * tactics.sprites.size()
				await frame("tactic-%d-%d-%02d" % [int(hdr), id, i], i == 6 and id == 9)
		tactics.hide()
	print("SAMPLE_AREA ", painted, " OF ", full_quads)
	unique.clear()
	stage.free()


func maps():
	var app = load("res://game/main.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	root.add_child(app)
	app.set_process(false)
	app.front.xuzhou()
	app.front.change(app.front.Mode.FIELD)
	app.front.field.encounters = false
	app.hidden_hud = true
	app.fly = false
	while app.map_library.progress().x < app.map_library.progress().y:
		await process_frame
	for code in ["02", "03", "27", "31", "32", "00", "32"]:
		var start := Time.get_ticks_usec()
		app.open_map(app.by_code[code])
		app.tilted = true
		app.elapsed = 0.
		app.capture_time = 0.
		app.refresh()
		print("OPEN_US ", code, " ", Time.get_ticks_usec() - start)
		var fire = app.paper.wildfire
		if code == "32":
			assert(fire.count > 0 and fire.field.texture != null)
			var run: Rect2i = fire.runs[int(fire.runs.size() / 2)]
			app.place_test(run.get_center().x, run.position.y)
			for i in 7:
				fire.select(i)
				texture("field-%d" % i, fire.field.texture)
				print("CAST ", i, " ", digest(fire.field.source.get_data()))
		for tilted in [true, false]:
			app.tilted = tilted
			for i in 7 if code == "32" else 3:
				app.elapsed = (i * 16 + 1.) / 60.
				app.capture_time = app.elapsed
				app.refresh()
				await RenderingServer.frame_post_draw
				await frame("area-%s-%d-%d" % [code, int(tilted), i], code == "32" and i == 2)
		if code == "03":
			var air = app.air
			start = Time.get_ticks_usec()
			for i in 10000:
				air.update_view(Vector2(root.size), app.zoom, app.pos, -1., true)
			print("STILL_AIR_10000_US ", Time.get_ticks_usec() - start)
	print("TEX_MEM ", Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED))
	unique.clear()
	app.free()


func run():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			shots = arg.trim_prefix("--output=")
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(shots))
	if "--maps-only" not in OS.get_cmdline_user_args():
		await battle()
	if "--battle-only" not in OS.get_cmdline_user_args():
		await maps()
	for key in variants:
		var count: int = variants[key].size()
		print("VARIANTS ", key, " ", count)
		if count == 1:
			push_error("No motion in " + key)
			quit(1)
			return
	print("EFFECT FRAMES ", samples)
	quit()
