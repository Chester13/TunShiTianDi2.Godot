extends SceneTree
## 从人物录打开实地对话，核查两处取用的头像和六帧行走图。--shots 保存实机截图。
const OUT := "res://build/fc2_cast/"
var app
var ui
var failures := 0


func _initialize():
	call_deferred("run")


func check(ok: bool, reason: String):
	if ok:
		return
	printerr("FAIL ", reason)
	failures += 1


func key(code: Key):
	var press := InputEventKey.new()
	press.keycode = code
	press.pressed = true
	app._input(press)


func snap(file: String):
	if "--shots" not in OS.get_cmdline_user_args():
		return
	for i in 4:
		await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(OUT + file + ".png") == OK, file)


func run():
	AudioServer.set_bus_mute(0, true)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	app = load("res://game/main.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	root.add_child(app)
	app.set_process(false)
	ui = app.front
	key(KEY_ENTER)
	key(KEY_ENTER)
	preload("res://tools/support/dialogue_steps.gd").opening(ui, true)
	var people = app.people
	var seen := {}
	var archive = ui.roster
	key(KEY_N)
	for i in people.cast.size():
		var r: Dictionary = people.cast[i]
		check(not people.book.sheets[r.sheet][-1].begins_with("officer_walk"), "weapon overlay")
		if r.face < 0:
			check(people.portrait(i) == null, r.name + " empty")
			continue
		archive.pick(archive.hits.find(i))
		check(archive.icon.texture == people.portrait(i) and archive.icon.visible, r.name + " book")
		if seen.has(r.name):
			check(seen[r.name] == r.face, r.name + " alias")
		seen[r.name] = r.face
		var uid: int = people.book.faces[r.face].split("/")[1].hex_to_int()
		var source: String = people.book.sheets[r.sheet][-1]
		check(source.begins_with("fc2/walk/%02x/" % uid), "FC2 " + r.name)
		check(
			(
				people.frame_set(r.sheet).flat.get_image().get_data()
				== ui.field.army.sheet(uid).flat.get_image().get_data()
			),
			"six frames " + r.name
		)
		check(
			people.portrait(i).get_image().get_data() == ui.field.army.face(uid).get_image().get_data(),
			"portrait " + r.name
		)
	check(seen.size() == 76 and seen["蔡瑁"] != seen["张鲁"], "FC2 IDs")
	check(
		not seen.has("张昭") and ui.field.army.face(236) == null and ui.field.army.sheet(236).flat != null,
		"Zhang Zhao has a sprite but no portrait"
	)
	check(not seen.has("董承") and not seen.has("皇帝"), "no invented portraits")
	check(archive.visit.disabled, "plot keeps roster read-only")
	key(KEY_ESCAPE)
	# 预览模式的四个跨地点跳转与剧情中面对面谈话分开验证。
	ui.field.army.reset()
	ui.field.update_walk()
	ui.xuzhou()
	var expected := {"朱灵": 0xc9, "路昭": 0xf0, "车胄": 0xf1, "纪灵": 0x19}
	for who in expected:
		key(KEY_N)
		var found := -1
		for i in archive.hits:
			var row = people.cast[i]
			if row.name == who and not row.lines.is_empty() and not row.codes.is_empty():
				found = i
				break
		check(found >= 0, who + " lookup")
		if found < 0:
			key(KEY_ESCAPE)
			continue
		archive.pick(archive.hits.find(found))
		var p = archive.icon.texture
		var data = people.cast[found]
		check(people.book.faces[data.face].begins_with("fc2/%02x/" % expected[who]), who + " ID")
		if who == "路昭":
			await snap("roster")
		archive.go()
		check(
			ui.mode == ui.Mode.TALK and ui.talking == found and ui.portrait.accessibility_name == who,
			who + " dialogue"
		)
		check(ui.portrait.visible and ui.portrait.texture == p, who + " portrait")
		key(KEY_Z)
		await snap("talk_%02x" % expected[who])
		preload("res://tools/support/dialogue_steps.gd").talk(ui)
	print("ART ", seen.size(), " portraits, 4 dialogue routes, errors=", failures)
	app.queue_free()
	await process_frame
	await process_frame
	quit(int(failures > 0))
