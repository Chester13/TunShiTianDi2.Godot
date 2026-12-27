extends SceneTree
## 原游戏镜头实拍。第一个参数是 build/village_review/ 下的相册名。
## --roofs 在每一处茅屋前取景，文件名为地图编号和屋顶左上角的图块坐标。
## --all 拍全 47 个村庄图集场景。--flat 或 --evening 分别增加俯视与黄昏。
const VIEWS := {
	"09": [8, 22, 10.6, .69, .07],
	"0A": [25, 23, 10.8, .69, -.09],
	"0B": [22, 22, 11.2, .68, .1],
	"0F": [30, 22, 11.4, .73, -.065],
	"23": [32, 24, 12.8, .68, -.07],
	"24": [23, 30, 13.5, .69, .08],
	"25": [32, 23, 13., .70, .04],
	"26": [33, 7, 11., .64, -.04],
	"28": [39, 30, 13.3, .65, 0.],
	"15": [24, 7, 11.2, .65, -.09],
	"2F": [24, 14, 13.4, .7, -.08],
	"9B": [23, 16, 13.4, .68, .095],
	"83": [16, 24, 12.2, .69, .06],
	"P37-1": [24, 22, 10.5, .67, -.09],
	"P37-5": [28, 23, 12.9, .69, .04],
	"P49-9": [23, 21, 10.7, .68, -.055],
	"P60-20": [22, 23, 12.2, .69, .05],
	"P60-24": [16, 19, 11.6, .66, -.06],
	"V0B-26-50": [23, 7, 10.7, .61, .025],
	"R99-13": [32, 23, 12.3, .65, -.06],
	"V15-29-56": [8, 15, 10.9, .74, -.03],
	"R34-6": [23, 12, 10.8, .68, -.06],
	"R103-26": [30, 23, 11.7, .67, .035],
	"R103-14": [25, 22, 13.8, .71, .08]
}
const BONUS := {
	"28_main": ["28", 39, 22, 10., .64, 0.],
	"0F_house": ["0F", 30, 23, 8.7, .68, .1],
	"9B_field": ["9B", 23, 20, 10.1, .74, -.14],
	"0B_bridge": ["0B", 21, 22, 8.6, .65, -.14],
	"28_bridge": ["28", 39, 33, 10.5, .65, -.08],
	"25_lake": ["25", 35, 24, 10.4, .68, -.06]
}
var app
var count := 0
var errors := 0
var folder: String


func _initialize():
	call_deferred("run")


func roof_views() -> Dictionary:
	var views := {}
	var seen := {}
	for entry in app.maps:
		if int(entry.kind) not in [6, 9] or int(entry.bank) not in [7, 15] or seen.has(entry.key):
			continue
		seen[entry.key] = true
		var grid: Image = app.map_library.images.image(entry.grid)
		var island := int(entry.bank) == 15
		var first := 2 if island else 0x53
		for y in grid.get_height():
			for x in grid.get_width():
				if grid.get_pixel(x, y).r8 != first:
					continue
				var label := "%s_%02d_%02d" % [entry.code, x, y]
				views[label] = [x + 2, y + 1, 7.8 if island else 7.4, .71, 0.]
	if views.size() != 39:
		push_error("Expected 39 huts, found %d" % views.size())
		errors += 1
	return views


func run():
	AudioServer.set_bus_mute(0, true)
	var options := OS.get_cmdline_user_args()
	var name := options[0] if options.size() > 0 else "current"
	if name.get_file() != name or name in [".", ".."]:
		quit(1)
		return
	folder = "res://build/village_review/" + name + "/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	app = preload("res://game/maps.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	root.add_child(app)
	app.set_process(false)
	app.get_node("Overlay").hide()
	app.hidden_hud = true
	app.capture_time = 3.
	app.elapsed = 3.
	app.front.touch.hide()
	var small := "--sample" in options
	var cases := VIEWS.duplicate()
	if "--all" in options:
		for e in app.maps:
			if int(e.kind) in [6, 9] and not cases.has(e.code):
				cases[e.code] = [e.start[0], e.start[1], 10.15, .66, 0.]
	if "--bonus" in options:
		for key in BONUS:
			cases[key] = BONUS[key].slice(1)
	var roofs := "--roofs" in options
	if roofs:
		cases = roof_views()
	for key in cases:
		var code: String = BONUS[key][0] if BONUS.has(key) else key
		if roofs:
			code = key.get_slice("_", 0)
		if small and code not in ["0B", "0F", "9B", "28", "25", "83", "R99-13", "P60-24"]:
			continue
		app.open_map(app.by_code[code])
		var view: Array = cases[key]
		app.fly = not ("--party" in options)
		app.place_test(view[0], view[1])
		app.paper.reset_camera()
		app.paper.distance = view[2]
		app.paper.pitch = view[3]
		app.paper.tilt = view[4]
		app.tilted = true
		app.unlit = false
		app.paper.evening = 0.
		await capture(key)
		if "--evening" in options:
			app.paper.evening = 1.
			await capture(key + "_dusk")
			app.paper.evening = 0.
		if "--flat" in options:
			app.tilted = false
			await capture(key + "_flat")
	print("Village views ", count, " errors ", errors)
	app.queue_free()
	await process_frame
	await process_frame
	quit(1 if errors else 0)


func capture(label: String):
	app.refresh()
	app.front.touch.hide()
	for j in 4:
		await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	if frame.save_png(folder + label + ".png") != OK:
		errors += 1
	if app.tilted and (not app.paper.visible or app.paper.key != app.maps[app.index].code):
		errors += 1
	if frame.get_used_rect().size == Vector2i.ZERO:
		errors += 1
	count += 1
	print("SHOT ", label, " ", frame.get_size())
