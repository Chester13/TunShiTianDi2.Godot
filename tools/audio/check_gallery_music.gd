extends "res://tools/ui/check_enemy_book.gd"
## 复用胜利写入和图鉴的真实输入。只校验曲号、资源、播放位置，不改播放器音量或用户设置。


func track(id: int, where: String):
	var music = app.bgm
	check(music.playing and music.current_track == id and music.stream == music.song(id), where)
	print("BGM ", where, " track=", music.current_track, " expected=", id, " enhanced=", music.orchestral)


func select_name(label: String):
	var row: int = field.current.rows.find(label)
	check(row >= 0, "收录 " + label)
	if row < 0:
		return
	field.current.pos = row
	key(KEY_Z)
	check(field.current.id == "enemy_detail", "进入 " + label)


func run():
	AudioServer.set_bus_mute(0, true)
	load_game()
	await process_frame
	party.reset()
	ui.change(ui.Mode.FIELD)
	ui.xuzhou()
	for group in [0, 1, 2, 3]:
		settle_group(group)
	for row in party.state.enemy_book:
		check(row.battle_music == (6 if row.id in party.db.battles[2] else 5), "战绩保留实际曲目")
	check(field.records.write(2) and field.records.restore(2), "战绩存读")
	var before: int = party.rng.state
	for enhanced in [false, true]:
		app.bgm.set_versions(enhanced, false)
		home_book()
		track(0, "名册")
		app.bgm.seek(1.2)
		await create_timer(.1).timeout
		select_name("刘备")
		track(4, "我方")
		app.bgm.seek(1.2)
		await create_timer(.1).timeout
		key(KEY_RIGHT)
		track(4, "换关羽同曲")
		key(KEY_Z)
		track(4, "换造型")
		await create_timer(.1).timeout
		check(app.bgm.get_playback_position() >= 1., "同曲和换造型不重播")
		key(KEY_X)
		track(0, "返回名册")
		await create_timer(.1).timeout
		check(app.bgm.get_playback_position() >= 1., "接续菜单曲")
		select_name("车胄")
		track(5, "普通剧情战")
		key(KEY_LEFT)
		track(6, "决战")
		key(KEY_RIGHT)
		track(5, "切回剧情战")
		key(KEY_X)
		key(KEY_X)
		track(0, "返回标题")
		field.slots = [{"state": {"flags": {"wu": {"seen": ["lu", "ji", "sun", "yu"], "palace_yu": true}}}}]
		field.open_enemy_book()
		for pair in [["陆逊", 13], ["于吉", 13], ["孙权", 6], ["周瑜", 6]]:
			var last: int = field.current.rows.rfind(pair[0])
			check(last >= 0, "江东 " + pair[0])
			if last < 0:
				continue
			field.current.pos = last
			key(KEY_Z)
			track(pair[1], "伐吴 " + pair[0])
			key(KEY_X)
		key(KEY_X)
	check(party.rng.state == before, "图鉴试听不消费战斗随机数")
	for id in [135, 177]:
		check(ui.siege.gallery_track({"id": id}) == 6, "旧档主将")
		check(ui.siege.gallery_track({"id": id, "battle_music": 5}) == 5, "以实际战斗曲目为先")
		check(ui.siege.gallery_track({"id": id, "battle_music": 96}) == 6, "无效曲号回退")
	check(ui.siege.gallery_track({"id": 2, "defeated": {"id": 14, "battle_music": 4}}) == 4, "归队后保留交战曲")
	check(ui.siege.gallery_track({"id": 25, "battle_music": 3}) == 3, "野战沿用真实曲目")
	print("GALLERY MUSIC ", checks, " checks, ", failed, " failures")
	app.queue_free()
	await process_frame
	quit(int(failed > 0))
