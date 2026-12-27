extends "res://tools/check_system.gd"
## 让胜败短曲真正播到尾，确认战果翻页期间不会提前串回地图音乐。
const Results = preload("res://tools/support/result_pages.gd")


func wait_for_end(music):
	var length: float = music.stream.get_length()
	music.seek(maxf(0., length - .15))
	var deadline := Time.get_ticks_msec() + 2000
	while music.playing and Time.get_ticks_msec() < deadline:
		await process_frame
	await process_frame


func result_case(won: bool, linger: bool):
	var music = app.bgm
	party.reset()
	field.xp_mult = 2
	field.begin_combat(0)
	check(ui.battlefield.visible and not app.visible, "map hidden")
	var b = field.fight
	b.ended = "win" if won else "lose"
	field.show_result()
	var end_track: int = music.VICTORY if won else music.DEFEAT
	check(music.current_track == end_track and music.playing, "start result cue")
	if linger:
		await wait_for_end(music)
		check(not music.playing and music.current_track == end_track, "finished cue holds")
		if won:
			key(KEY_Z)
			check(field.current.title.begins_with("得到了\n经验点") and not music.playing, "reward page")
			key(KEY_Z)
			check(field.current.title == "刘备军的水平增长了" and ui.battlefield.visible, "level page")
			check(music.playing and music.current_track == music.LEVEL_UP, "level cue replaces victory")
			await wait_for_end(music)
			check(not music.playing and music.current_track == music.LEVEL_UP, "held on level page")
			for i in 32:
				if not field.combat or field.current.id != "result":
					break
				key(KEY_Z)
		else:
			Results.read_all(field, key, check)
	else:
		Results.read_all(field, key, check)
	check(not ui.battlefield.visible and app.visible, "map restored")
	check(music.current_track == music.field_track() and music.playing, "map audio at exit")


func run():
	AudioServer.set_bus_mute(0, true)
	load_game()
	await process_frame
	ui.xuzhou()
	ui.change(ui.Mode.FIELD)
	var music = app.bgm
	for skip in [false, true]:
		party.reset()
		field.fast_text = false
		field.xp_mult = 0
		field.begin_combat(0)
		field.fight.ended = "win"
		field.show_result()
		check(not music.playing, "silence while victory sentence appears")
		if skip:
			key(KEY_Z)
		else:
			var length: int = field.current.title.replace("\n", "").replace("　", "").length()
			field.advance((length - .1) / field.TEXT_RATE)
			check(not music.playing, "no early victory cue")
			field.advance(.2 / field.TEXT_RATE)
		check(music.playing and music.current_track == music.VICTORY, "victory after sentence")
		Results.read_all(field, key, check)
	field.fast_text = true
	for enhanced in [false, true]:
		music.set_versions(enhanced, enhanced)
		for won in [true, false]:
			for linger in [true, false]:
				await result_case(won, linger)
	# 新的战斗或剧情曲可以替换待恢复的地图曲。
	field.begin_combat(0)
	music.settle_battle()
	music.return_to_map()
	check(music.current_track == music.VICTORY, "explicit map request waits for exit")
	music.enter_battle(5)
	ui.battlefield.hide()
	check(music.current_track == 5 and music.playing, "next battle takes priority")
	field.end_combat()
	music.celebrate()
	await wait_for_end(music)
	check(music.current_track == music.field_track() and music.playing, "field celebration returns")
	print("BATTLE MUSIC ", checks, " checks, ", failed, " failures")
	app.queue_free()
	await process_frame
	quit(int(failed > 0))
