extends SceneTree
## 同一地点、动画帧和时间，分别保存低透视和正俯视。所有截图均直接来自视口。
const SPOTS := [
	["68", 57, 5],
	["66", 127, 32],
	["65", 17, 2],
	["36", 132, 13],
	["62", 29, 10],
	["02", 12, 16],
	["38", 8, 24],
	["91", 21, 25],
	["00", 347, 89],
	["00", 285, 122],
	["01", 246, 138],
	["0D", 7, 6],
	["13", 7, 7],
	["08", 7, 7],
	["0C", 8, 8],
	["0F", 30, 22],
	["57", 23, 26],
	["82", 6, 12],
	["0B", 22, 22],
	["83", 8, 24],
	["1D", 16, 17],
	["28", 39, 30],
	["29", 7, 7],
	["61", 11, 47],
	["5D", 18, 21],
	["03", 13, 6],
	["11", 44, 12],
	["55", 40, 33],
	["05", 55, 11],
	["31", 8, 33],
	["32", 8, 33],
	["63", 16, 10],
	["P25-16", 19, 6]
]
var host
var errors := 0
var args := OS.get_cmdline_user_args()
var target := "user://view_colors" if args.is_empty() or args[0].begins_with("--") else args[0]


func check(ok: bool, why: String):
	if ok:
		return
	errors += 1
	if errors < 16:
		printerr("FAIL ", why)


func _initialize():
	call_deferred("run")


func setup(view: Array):
	host.open_map(host.by_code[view[0]])
	host.pos = Vector2(view[1], view[2]) * 16 + Vector2(8, 8)
	var direction := Vector2.RIGHT if view[0] in ["68", "65", "38", "57", "61"] else Vector2.UP
	host.form_up(direction, true)
	for i in 3:
		host.spots[i] = host.pos - direction * 16. * float(i)
		host.goals[i] = host.spots[i]
	host.fly = false
	host.hidden_hud = true
	host.elapsed = 0.
	host.gait = 0
	host.capture_time = 3.


func frame(tilt: bool):
	host.tilted = tilt
	host.refresh()
	# 飘尘使用引擎的全局时间。只让这层跟上当前测试帧，避免读屏间隔引入位移。
	if "--live" in args:
		host.air.shader_mat.set_shader_parameter("seconds", host.elapsed)
	for i in 4:
		await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func run():
	var folder := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(target))
	if folder != OK:
		printerr("FAIL output ", target, " ", folder)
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
	if "--sweep" in args:
		await sweep()
	if "--tone" in args:
		await tone()
	if "--live" in args:
		await live()
	var shots := 0
	var records := {}
	for v in SPOTS:
		if "--sweep" in args or "--tone" in args or "--live" in args:
			break
		var k: String = v[0]
		if "--quick" in args and not k in ["68", "02", "00", "61", "03", "0D", "57", "05", "32", "0C"]:
			continue
		setup(v)
		if "--dusk" in args:
			host.paper.evening = .875
		if "--hdr-off" in args:
			host.hdr_enabled = false
		var file := "%s_%d_%d" % [k, v[1], v[2]]
		var angles := []
		for tilt in [true, false]:
			var img: Image = await frame(tilt)
			var tag := file + ("_tilt" if tilt else "_flat")
			check(img.save_png(target.path_join(tag + ".png")) == OK, "save " + tag)
			angles.append(img.get_data())
			var actor: Sprite2D = host.paper.actors[0] if host.paper.visible else host.party[0]
			records[tag] = {
				"w": img.get_width(),
				"h": img.get_height(),
				"foot": [actor.position.x, actor.position.y],
				"scale": actor.scale.x,
				"paper": host.paper.visible
			}
			shots += 1
		if k in ["36", "62", "65", "66", "68"]:
			check(angles[0] == angles[1], "mountain " + k)
		print("COLOR SAMPLE ", file)
	var out := FileAccess.open(target.path_join("samples.json"), FileAccess.WRITE)
	if not out:
		printerr("FAIL samples ", target)
		quit(1)
		return
	out.store_string(JSON.stringify(records))
	out.close()
	host.queue_free()
	await process_frame
	await process_frame
	print("COLORS DONE errors=", errors, " shots=", shots)
	quit(int(errors > 0))


func sweep():
	var count := 0
	var banks := {}
	var outdoor := 0
	var actors := 0
	var buildings := 0
	for e in host.maps:
		host.tilted = false
		host.capture_time = 3.
		host.elapsed = 0.
		host.paper.evening = .75 if count % 2 else 0.
		host.open_map(host.by_code[e.code])
		var origin: Vector2 = host.pos
		var first: Image = await frame(false)
		var flat: ShaderMaterial = host.mat
		var post: ShaderMaterial = host.depth.material
		var p = host.paper
		var outside: bool = !host.interior_view
		check(!p.visible and host.lens == host.FLAT, "orthographic " + e.code)
		if outside:
			outdoor += 1
			check(post.shader == p.finish.material.shader, "post " + e.code)
			check(p.key == e.code, "scene " + e.code)
			check(flat.get_shader_parameter("cave") == p.city.cave, "cave " + e.code)
			check(
				flat.get_shader_parameter("shades") == p.backdrop.material.get_shader_parameter("shades"),
				"shade " + e.code
			)
			var slot := "slope_map" if host.mobile_world and p.city.kind == 0 else "reflection"
			check(
				flat.get_shader_parameter("reflection") == p.backdrop.material.get_shader_parameter(slot),
				"mirror " + e.code
			)
			for property in ["time_s", "evening", "dof"]:
				check(
					flat.get_shader_parameter(property) == post.get_shader_parameter(property),
					property + " " + e.code
				)
			if !p.city.streamed:
				var bounds = flat.get_shader_parameter("mirror_bounds")
				for item in p.all_items:
					if item.kind not in ["house", "palace"]:
						continue
					check(
						bounds.has(Vector4(item.at.x, item.at.y, item.size.x * .5, item.size.y)),
						"window " + e.code
					)
					buildings += 1
			check(post.get_shader_parameter("hdr") == host.hdr_enabled, "hdr " + e.code)
			check(flat.get_shader_parameter("time_s") == host.capture_time, "timer " + e.code)
			check(flat.get_shader_parameter("evening") == host.paper.evening, "daylight " + e.code)
		# 切换到低透视时会停用正俯视的灯光，先保存当前实际使用的灯位。
		var room_count: int = flat.get_shader_parameter("room_count")
		var room_sources = flat.get_shader_parameter("room_sources")
		var middle: Image = await frame(true)
		if host.on_mountain():
			check(!p.visible and first.get_data() == middle.get_data(), "locked " + e.code)
		else:
			check(p.visible and p.key == e.code, "perspective " + e.code)
			var ground: ShaderMaterial = p.backdrop.material
			if outside:
				for prop in [
					"cloud_noise",
					"time_s",
					"evening",
					"fx",
					"indoor",
					"cave",
					"fire_count",
					"fire_lit",
					"explorer",
					"world_size",
					"bank_id",
					"streamed",
					"dof"
				]:
					check(
						flat.get_shader_parameter(prop) == ground.get_shader_parameter(prop),
						"ground " + prop + " " + e.code
					)
				for prop in [
					"time_s", "evening", "fx", "indoor", "cave", "burning", "hdr", "dof", "finite_map"
				]:
					check(
						post.get_shader_parameter(prop) == p.finish.material.get_shader_parameter(prop),
						"grading " + prop + " " + e.code
					)
				for i in 3:
					if !p.actors[i].visible:
						continue
					var a: ShaderMaterial = host.party[i].material
					var b: ShaderMaterial = p.actors[i].material
					for prop in ["time_s", "evening", "fx", "indoor", "cave", "explorer", "cloud_noise"]:
						check(
							a.get_shader_parameter(prop) == b.get_shader_parameter(prop),
							"actor " + prop + " " + e.code
						)
					check(a.get_shader_parameter("base_pixel") == p.spots[i] * 16., "foot " + e.code)
					actors += 1
			else:
				check(
					room_count > 0 and room_count == ground.get_shader_parameter("room_count"),
					"rooms " + e.code
				)
				check(room_sources == ground.get_shader_parameter("room_sources"), "lamps " + e.code)
		var last: Image = await frame(false)
		if first.get_data() != last.get_data():
			if errors < 8:
				first.save_png(target.path_join(e.code + "_first.png"))
				last.save_png(target.path_join(e.code + "_last.png"))
			check(false, "unstable " + e.code)
		check(host.pos == origin, "origin " + e.code)
		count += 1
		banks[e.bank] = true
		if count % 32 == 0:
			print("COLOR MAPS ", count, " ", e.code, " errors=", errors)
	check(count == 221 and banks.size() >= 16 and outdoor > 0, "coverage")
	print(
		"COLOR MAPS all=",
		count,
		" banks=",
		banks.size(),
		" outside=",
		outdoor,
		" actors=",
		actors,
		" buildings=",
		buildings,
		" errors=",
		errors
	)


# 先测原始着色，再由正常镜头截图检查泛光和景深。用 1152×648 使每个原始像素占 3×3。
func shade_frame(tilt: bool, terrain: bool, water: bool) -> Image:
	host.tilted = tilt
	host.fly = terrain
	host.refresh()
	var stage = host.paper
	host.air.hide()
	host.depth.hide()
	stage.finish.hide()
	for a in host.people.active:
		a.flat.hide()
		a.body.hide()
		a.shadow.hide()
	if terrain:
		# 对齐两只相机焦点处的同一行像素。保持倾角、灯位、阴影和曝光不变。
		var center: Vector2 = root.size * .5 + Vector2(0., .5)
		var point: Vector2 = host.actor_foot(host.pos, true)
		if tilt:
			var rise: float = stage.drop if water else 0.
			stage.backdrop.material.set_shader_parameter("pivot", center - Vector2(0., rise * stage.zoom))
		else:
			host.mat.set_shader_parameter("pixel_origin", center - (point - host.pos) * host.zoom)
	else:
		# 人物中心使用自然投影位置，不允许后排人物或前景覆盖到取色点。
		var leader: Sprite2D = stage.actors[0] if tilt else host.party[0]
		leader.z_index = 3800
		check(leader.visible and leader.position.is_equal_approx(root.size * .5), "leader center")
		check(leader.scale == Vector2(3, 3), "integer scale")
		for i in [1, 2]:
			host.party[i].hide()
			stage.actors[i].hide()
	for i in 4:
		await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func tone():
	check(root.size == Vector2i(1152, 648), "tone test needs 1152x648")
	var pixels := 0
	var ground := 0
	var previous := {}
	var transitions := 0
	for rgb in [true]:
		for dusk in [0., .875]:
			host.paper.evening = dusk
			for spec in [
				["00", 157, 202],
				["02", 12, 16],
				["1D", 19, 25],
				["0B", 28, 18],
				["31", 6, 27],
				["57", 23, 21],
				["61", 11, 47],
				["91", 21, 25],
				["0D", 7, 6],
				["13", 7, 7],
				["08", 7, 7]
			]:
				setup(spec)
				var a: Image = await shade_frame(true, false, false)
				var b: Image = await shade_frame(false, false, false)
				var leader: Sprite2D = host.party[0]
				var mask := leader.texture.get_image()
				var dim := Vector2i(mask.get_width() / leader.hframes, mask.get_height())
				var mismatch := 0
				var sample := PackedColorArray()
				for y in dim.y:
					for x in dim.x:
						if mask.get_pixel(leader.frame * dim.x + x, y).a8 != 255:
							continue
						var cell := Vector2i(dim.x - 1 - x if leader.flip_h else x, y)
						var at := root.size / 2 - dim * 3 / 2 + cell * 3 + Vector2i.ONE
						if a.get_pixelv(at) != b.get_pixelv(at):
							mismatch += 1
						sample.append(b.get_pixelv(at))
						pixels += 1
				var k: String = spec[0]
				check(
					sample.size() > 60 and mismatch == 0,
					"actor %s %s %s differing=%d" % [k, rgb, dusk, mismatch]
				)
				if dusk == 0.:
					previous[k] = sample
				elif host.interior_view or host.paper.city.cave:
					check(previous[k] == sample, "no outdoor light " + k)
				else:
					check(previous[k] != sample, "daylight " + k)
					transitions += 1
			for spec in [
				["00", 157, 202, false],
				["1D", 19, 25, false],
				["0B", 28, 18, false],
				["31", 6, 27, false],
				["57", 23, 21, false],
				["02", 3, 11, true],
				["57", 32, 15, true]
			]:
				setup(spec)
				var a: Image = await shade_frame(true, true, spec[3])
				var b: Image = await shade_frame(false, true, spec[3])
				var mismatch := 0
				for i in range(-42, 42):
					var pixel := root.size / 2 + Vector2i(i, 0)
					if a.get_pixelv(pixel) != b.get_pixelv(pixel):
						mismatch += 1
					ground += 1
				check(mismatch == 0, "surface %s %s %s differing=%d" % [spec, rgb, dusk, mismatch])
				if mismatch and dusk == 0. and rgb:
					var id := "%s_%d_" % [spec[0], spec[1]]
					a.save_png(target.path_join(id + "a.png"))
					b.save_png(target.path_join(id + "b.png"))
	print("COLOR TONE actor=", pixels, " ground=", ground, " daylight=", transitions, " errors=", errors)


# 运行时不锁定截图时间。覆盖不同动画相位、暮色、HDR、景深开关和离开山道。
func live():
	var frames := 0
	var locked := 0
	var changes := 0
	for v in [
		["38", 8, 24],
		["68", 57, 5],
		["02", 12, 16],
		["65", 17, 2],
		["0C", 8, 8],
		["36", 132, 13],
		["61", 11, 47],
		["32", 8, 33],
		["66", 127, 32],
		["57", 23, 26],
		["62", 29, 10],
		["00", 347, 89]
	]:
		host.tilted = false
		setup(v)
		host.capture_time = -1.
		var old := PackedByteArray()
		for t in [0., .284, .575, 1.035, 1.425, 1.822, 2.6, 3.971]:
			host.elapsed = t
			host.gait = int(t * 5.) * 128
			host.paper.evening = minf(1., t * .58)
			host.paper.dof = t < 1.5
			host.hdr_enabled = t < 2.1
			var before: Image = await frame(false)
			var a: ShaderMaterial = host.mat
			check(is_equal_approx(a.get_shader_parameter("time_s"), t), "field clock " + v[0])
			check(
				is_equal_approx(host.depth.material.get_shader_parameter("time_s"), t), "post clock " + v[0]
			)
			check(host.depth.material.get_shader_parameter("hdr") == host.hdr_enabled, "hdr " + v[0])
			if old.size() and old != before.get_data():
				changes += 1
			old = before.get_data()
			var alt: Image = await frame(true)
			if host.on_mountain():
				locked += 1
				check(!host.paper.visible and before.get_data() == alt.get_data(), "mountain clock " + v[0])
			else:
				check(host.paper.visible and host.paper.key == v[0], "perspective restored " + v[0])
				var b: ShaderMaterial = host.paper.backdrop.material
				for prop in ["phase", "time_s", "evening", "fx", "dof", "fire_lit"]:
					if prop == "phase" and host.frame_count == 0:
						continue
					check(
						a.get_shader_parameter(prop) == b.get_shader_parameter(prop),
						"time " + prop + " " + v[0]
					)
			var back: Image = await frame(false)
			check(before.get_data() == back.get_data(), "animated switch " + v[0])
			frames += 1
		print("COLOR LIVE ", v[0], " frames=", frames, " errors=", errors)
	check(frames == 96 and locked == 40 and changes >= 72, "moving views")
	print("COLOR LIVE frames=", frames, " locked=", locked, " changes=", changes, " errors=", errors)
