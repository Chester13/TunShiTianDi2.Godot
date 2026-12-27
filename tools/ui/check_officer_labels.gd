extends "res://tools/check_system.gd"
## 姓名来自编号对应的中文显示表。让当前系统的文字引擎实际排版，捕捉缺字和无效的回退字体。
var proof: Control
var uncommon: Array[int] = []


func render_sheet():
	field.paint.ui = proof
	field.paint.frame(120, 32, 1040, 652)
	var initial: String = field.chinese.language
	for i in uncommon.size():
		var name: String = party.who(uncommon[i])
		for j in 4:
			field.chinese.select("hans" if j < 2 else "hant")
			# 每种语言的两列依次核对正文整倍点阵和窄栏平滑字形。
			field.paint.text(165 + j * 246, 84 + i * 47, name.length() * (32 if j % 2 == 0 else 26), name, 30)
	field.chinese.select(initial)
	field.paint.ui = field


class ProofLayer:
	extends Control
	var pixel := true


func run():
	shots = DisplayServer.get_name() != "headless" and "--shots" in OS.get_cmdline_user_args()
	out_folder = "res://build/fc2-run/labels"
	if shots:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_folder))
	load_game()
	await process_frame
	var ts := TextServerManager.get_primary_interface()
	var total := 0
	var original: String = field.chinese.language
	for id in range(1, party.db.generals.size()):
		if not party.db.generals[id].has("name"):
			continue
		for language in ["hans", "hant"]:
			field.chinese.select(language)
			var officer: String = field.chinese.display(party.who(id))
			for pt in [field.chinese.GRID, 30]:
				var font: Font = field.chinese.system_font() if pt == 30 else field.chinese.pixel_font()
				var buf := ts.create_shaped_text()
				var tag: String = language + " " + str(id) + " " + officer + " " + str(pt)
				check(ts.shaped_text_add_string(buf, officer, font.get_rids(), pt), tag + " text")
				check(ts.shaped_text_shape(buf), tag + " shape")
				var glyphs := ts.shaped_text_get_glyphs(buf)
				check(glyphs.size() == officer.length(), tag + " length")
				for g in glyphs:
					check(
						g.font_rid.is_valid() and g.index > 0 and (g.flags & TextServer.GRAPHEME_IS_VALID),
						tag + " glyph " + str(g.start)
					)
				ts.free_rid(buf)
		if id in [63, 73, 82, 88, 95, 161, 164, 185, 202, 225, 232, 237]:
			uncommon.append(id)
		total += 1
	field.chinese.select(original)
	check(total == 254, "all named officers")
	print("LABELS ", uncommon.map(func(id): return party.who(id)))
	if shots:
		proof = ProofLayer.new()
		proof.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		proof.draw.connect(render_sheet)
		var layer := CanvasLayer.new()
		layer.layer = 126
		root.add_child(layer)
		layer.add_child(proof)
		proof.size = Vector2(1280, 720)
		proof.queue_redraw()
		await snap("names")
		var captured := root.get_texture().get_image()
		for i in uncommon.size():
			for j in 4:
				var pixels := 0
				for x in range(165 + j * 246, 165 + j * 246 + 136):
					for y in range(63 + i * 47, 105 + i * 47):
						if captured.get_pixel(x, y).g > .65:
							pixels += 1
				check(pixels > 55, "rendered " + party.who(uncommon[i]) + " size " + str(j))
	print(
		"OFFICER LABELS officers=",
		total,
		" fonts=4 checks=",
		checks,
		" status=",
		"FAIL" if failed else "PASS"
	)
	quit(1 if failed else 0)
