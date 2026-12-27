extends "res://tools/check_system.gd"
## 通过实际行军菜单编排，验证大将、调查文字、随行位以及七人队列和满员预备队。


func edit_order():
	key(KEY_X)
	choose(1)
	choose(0)
	check(field.current.id == "order", "two-column menu")


func run():
	shots = "--shots" in OS.get_cmdline_user_args()
	out_folder = "res://build/field_order"
	if shots:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_folder))
	AudioServer.set_bus_mute(0, true)
	load_game()
	for code in [KEY_ENTER, KEY_ENTER]:
		key(code)
	preload("res://tools/support/dialogue_steps.gd").opening(ui, true)
	field.fast_text = true
	field.encounters = false
	var story = ui.campaign
	edit_order()
	key(KEY_Z)
	key(KEY_Z)
	check(ui.mode == ui.Mode.FIELD and field.s.order == [1], "single officer")
	for id in [2, 3, 7, 8, 9, 11, 12]:
		story.roster.join(id)
	field.s.advisor = 8
	field.s.form = 3
	party.member(2).hp = 101
	story.set_stage(story.Step.JI_LING)
	app.open_map(app.by_code["03"])
	app.place_test(27, 3)
	edit_order()
	await snap("seven")
	key(KEY_DOWN)
	key(KEY_Z)
	choose(3)
	choose(1)
	check(field.current.extra.placed == [2, 8, 3] and field.current.pos == 0, "cursor and selected officers")
	await snap("picking")
	for i in 4:
		key(KEY_Z)
	check(
		(
			field.s.order == [2, 8, 3, 1, 7, 9, 11]
			and field.s.reserve == [12]
			and field.s.advisor == 8
			and field.s.form == 3
		),
		"full order with formation and adviser"
	)
	await snap("ready")
	key(KEY_Z)
	check(
		app.party[0].texture == (party.sheet(2).outlined if app.paper.outlined else party.sheet(2).plain),
		"Guan leads"
	)
	key(KEY_Z)
	check(ui.mode == ui.Mode.TALK and ui.words.text == "关羽向四处张望", "Guan investigates ground")
	await snap("guan")
	finish_text()
	edit_order()
	choose(2)
	for i in 6:
		key(KEY_Z)
	key(KEY_X)
	check(field.s.advisor == 8 and field.s.form == 3, "confirm with cancel after selecting all")
	check(
		(
			party.leader() == 3
			and (
				app.party[0].texture
				== (party.sheet(3).outlined if app.paper.outlined else party.sheet(3).plain)
			)
		),
		"Zhang leads"
	)
	app.place_test(27, 2)
	key(KEY_Z)
	check(ui.words.text == "张飞向四处张望", "Zhang investigates chest")
	await snap("zhang")
	key(KEY_Z)
	check(ui.words.text == "找到了宝箱", "chest text")
	finish_text()
	for ch in range(1, 7):
		field.s.chapter = ch
		check(
			(
				story.text_for("002") == "张飞向四处张望"
				and story.text_for("003") == "什么也没有发现"
				and story.text_for("005") == "找到了宝箱"
			),
			"search in chapter " + str(ch)
		)
	field.s.chapter = 1
	check(story.text_for("105").begins_with("曹操："), "JP refusal is spoken by Cao Cao")
	party.reset()
	story.roster.join(party.LADY)
	field.s.order = [2, party.LADY, 3, 1]
	field.s.form = 1
	edit_order()
	check(field.current.extra.waiting == [2, 3, 1], "escort not selectable")
	for i in 4:
		key(KEY_Z)
	check(field.s.order == [2, party.LADY, 3, 1] and field.s.form == 1, "escort slot and unchanged formation")
	print("FIELD ORDER checks=", checks, " failures=", failed)
	app.queue_free()
	await process_frame
	await process_frame
	quit(int(failed > 0))
