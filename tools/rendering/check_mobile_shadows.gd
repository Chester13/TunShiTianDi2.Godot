extends SceneTree
## 设备或调试版 --phone-view 下，把新露出的投影和同一世界位置全量重算的遮光率逐字节比较。
const Shadows := preload("res://game/rendering/map_shadows.gd")
const SHIFTS := [
	Vector2i.ZERO,
	Vector2i(32, 0),
	Vector2i(32, 0),
	Vector2i(-32, 0),
	Vector2i(0, 32),
	Vector2i(0, -32),
	Vector2i(0, -48),
	Vector2i(0, 48),
	Vector2i(48, 0),
	Vector2i(-64, 0),
	Vector2i(64, 64),
	Vector2i(-864, 0),
	Vector2i(0, -32),
	Vector2i(0, 32),
	Vector2i(32, 0)
]


func _initialize():
	call_deferred("run")


func run():
	AudioServer.set_bus_mute(0, true)
	var host = load("res://game/maps.tscn").instantiate()
	root.add_child(host)
	host.set_process(false)
	host.set_process_input(false)
	host.get_node("Overlay").hide()
	var held := Shadows.new()
	var full := Shadows.new()
	root.add_child(held)
	root.add_child(full)
	if not held.reuse_area:
		push_error("Run with -- --phone-view or on Android")
		quit(1)
		return
	var checks := 0
	var errors := 0
	var partial := 0
	for key in ["00", "03", "05", "2A", "54", "5E", "69", "4B", "0D", "62", "P65-5"]:
		host.open_map(host.by_code[key])
		host.fly = false
		if key == "00":
			host.place_test(347, 89)
		host.refresh()
		await RenderingServer.frame_post_draw
		held.set_map(host.mat)
		full.set_map(host.mat)
		var point: Vector2 = host.pos.snapped(Vector2(16, 16))
		for i in SHIFTS.size():
			point += Vector2(SHIFTS[i])
			var bounds := Vector2(500.35, 338.51) if i < 12 else Vector2(432., 216.)
			held.sync_bounds(host.mat, point, bounds)
			full.dirty = true
			full.sync_bounds(host.mat, point, bounds)
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			if held.passes[0].size != Vector2(held.size):
				partial += 1
			# 阴影贴图外侧留有不可见滤波余量。检查范围比视锥多一圈，排除缓存最外沿。
			var region := Rect2i(Vector2i.ZERO, held.size).grow(1 - Shadows.FILTER_GUARD)
			var base := full._sheet.get_texture().get_image().get_region(region)
			var moved := held.get_texture().get_image().get_region(region)
			if held.origin != full.origin or base.get_data() != moved.get_data():
				errors += 1
				push_error("shadow mismatch %s step %s" % [key, i])
			checks += 1
	# 重现领队沿水岸上下坡，视锥从 721×500 变到 716×494 的过程。
	# 整算与缓存的原点不再要求相同，按世界像素对齐后比较实际视锥。
	host.open_map(host.by_code["00"])
	host.refresh()
	held.set_map(host.mat)
	full.set_map(host.mat)
	var capacity := Vector2i(721, 500)
	var strips := 0
	var focus := Vector2(232, 160) * 16. + Vector2(8., 8.)
	for i in 65:
		var shift := mini(i, 64 - i)
		var point := focus + Vector2(shift * 2, -minf(shift * .25, 3.))
		var bounds := Vector2(649., 428.) - Vector2(mini(shift, 5), mini(shift, 6))
		if i in [22, 23, 39, 40]:
			bounds += Vector2(32., 32.)
		held.sync_bounds(host.mat, point, bounds)
		full.dirty = true
		full.sync_bounds(host.mat, point, bounds)
		if i and held._pending:
			if held.passes[0].size == Vector2(held.size):
				errors += 1
				push_error("unexpected full refresh on slope %d" % i)
			else:
				strips += 1
		await RenderingServer.frame_post_draw
		var area := Rect2(point - bounds * .5, bounds).grow(1.)
		var visible := Rect2i(
			Vector2i(area.position.floor()), Vector2i(area.end.ceil() - area.position.floor())
		)
		var from_cache := visible
		var from_full := visible
		from_cache.position -= Vector2i(held.origin)
		from_full.position -= Vector2i(full.origin)
		var cached := held.get_texture().get_image().get_region(from_cache)
		var original := full._sheet.get_texture().get_image().get_region(from_full)
		if held.size != capacity or cached.get_data() != original.get_data():
			errors += 1
			push_error("visible shadow mismatch on slope %d" % i)
		checks += 1
	if not strips:
		errors += 1
		push_error("shadow cache did not follow the party")
	held.sync_bounds(host.mat, focus, Vector2(788., 509.))
	if held.size != Vector2i(860, 581):
		errors += 1
		push_error("shadow cache did not expand after zoom")
	partial += strips
	if partial < 100:
		errors += 1
		push_error("missing incremental redraws")
	host.queue_free()
	full.queue_free()
	held.queue_free()
	await process_frame
	print("PASS mobile shadow compare ", checks, " cases, ", partial, " strips, ", errors, " failures")
	quit(int(errors > 0))
