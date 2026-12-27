extends SceneTree
## 验证两套配乐、音效、目录试听、总线和换曲。设置测试不读取或覆盖玩家偏好。
var app


func _initialize():
	call_deferred("run")


func check_bank():
	var music = app.bgm
	var index: Dictionary = preload("res://data/audio/bgm.json").data.duplicate(true)
	var rate := int(AudioServer.get_mix_rate())
	assert(music.titles.size() == 26)
	var looped := 0
	for id in music.titles.size():
		var track: AudioStreamOggVorbis = music.song(id)
		var row: Dictionary = index.tracks[id]
		assert(absf(track.get_length() * index.rate - row.samples) < 2.)
		# 四首主线战斗曲与东吴之战在 48 kHz 原始录音中的循环起点。
		if id in [3, 4, 5, 6]:
			assert(row.loop == [256383, 134981, 294721, 352227][id - 3])
		if id == 0x0d:
			assert(music.WU_BATTLE == id and music.titles[id] == "东吴之战" and row.loop == 122201)
		var p := track.instantiate_playback()
		p.start()
		var audio := p.mix_audio(1., roundi((track.get_length() + .2) * rate))
		var peak := 0.
		for i in range(0, audio.size(), 31):
			peak = maxf(peak, maxf(absf(audio[i].x), absf(audio[i].y)))
		assert(peak > .04 and peak < .95)
		if row.loop >= 0:
			assert(p.is_playing() and p.get_loop_count() == 1)
			assert(absf(p.get_playback_position() - row.loop / index.rate - .2) < .01)
			looped += 1
		else:
			assert(!p.is_playing())
		p.stop()
	assert(looped == 21)
	for e: Dictionary in app.maps:
		assert(music.song(music.banks[int(e.bank)]).loop)
	print("PASS ", app.maps.size(), " maps / 26 streams / 21 loops / 5 one-shots")


func check_switches():
	var music = app.bgm
	app.open_map(app.by_code["0C"])
	assert(music.current_track == 0x12 and music.playing and music.stream == music.song(0x12))
	music.enter_battle(3)
	music.return_to_map()
	assert(music.current_track == 0x12)
	app.open_map(app.by_code["07"])
	assert(music.current_track == 0x0a)
	app.open_map(0)
	music.set_late_chapter(true)
	music.set_aboard(true)
	assert(music.current_track == 0x12 and music.song(0x12).loop)
	music.set_aboard(false)
	assert(music.current_track == 2)
	music.set_late_chapter(false)
	print("PASS ship / return / shop / late field, enhanced=", music.orchestral)
	music.enter_map(0)
	music.seek(5.)
	var voice: AudioStreamPlayback = music.get_stream_playback()
	music.enter_map(0)
	assert(music.get_stream_playback() == voice and music.get_playback_position() >= 4.9)
	for bank in [1, 3, 1, 0]:
		music.enter_map(bank)
		assert(music.current_track == music.banks[bank] and music.playing)
		assert(music.get_stream_playback() != voice and music.get_playback_position() < .15)
		voice = music.get_stream_playback()
		music.seek(5.)
	for id in music.titles.size():
		music.audition(id)
		assert(music.playing and music.stream == music.song(id))
	for battle in range(3, 7):
		music.enter_battle(battle)
		assert(music.current_track == battle and music.get_playback_position() < .15)
		music.settle_battle()
		assert(music.current_track == 0x16)
		music.return_to_map()
		assert(music.current_track == 1 and music.get_playback_position() < .15)
	print("PASS immediate changes, same-track continuity, 26 auditions and restart on return")


func check_effects(stereo: bool):
	var fx = app.sfx
	var table: Dictionary = preload("res://data/audio/sfx.json").data.duplicate(true)
	assert(fx.titles.size() == 36 and fx.stereo == stereo)
	assert(AudioServer.get_bus_index("SFX") > 0 and AudioServer.get_bus_index("Music") > 0)
	assert(app.bgm.bus == &"Music" and fx.preview.bus == &"SFX")
	var bg: AudioStreamPlayback = app.bgm.get_stream_playback()
	for row: Dictionary in table.effects:
		var id := int(row.id)
		var clip: AudioStreamWAV = fx.clip(id)
		assert(
			(
				clip.stereo == stereo
				and clip.mix_rate == 48000
				and clip.loop_mode == AudioStreamWAV.LOOP_DISABLED
			)
		)
		assert(absf(clip.get_length() * 48000. - row.samples) < 2.)
		var p := clip.instantiate_playback()
		p.start()
		var samples := p.mix_audio(1., roundi((clip.get_length() + .10) * AudioServer.get_mix_rate()))
		var peak := 0.
		for i in range(0, samples.size(), 11):
			peak = maxf(peak, maxf(absf(samples[i].x), absf(samples[i].y)))
		assert(peak > .015 and peak < .95 and !p.is_playing())
		p.stop()
		var slot: int = fx._turn
		fx.play(id)
		assert(fx.players[slot].stream == clip and fx.players[slot].bus == &"SFX")
	assert(app.bgm.get_stream_playback() == bg)
	fx.stop_all()
	print("PASS 36 effects and independent buses, stereo=", stereo)


func check_versions():
	var music = app.bgm
	var fx = app.sfx
	var panel = app.audio_panel
	music.set_versions(false, false)
	for id in 26:
		music.audition(id)
		var at: float = music.stream.get_length() * .62
		music.seek(at)
		for enhanced in [true, false]:
			var old: AudioStream = music.stream
			music.set_versions(enhanced, false)
			assert(music.current_track == id and music.stream != old and music.stream == music.song(id))
			assert(music.playing and absf(music.get_playback_position() - at) < .15)
			assert(is_equal_approx(music.stream.loop_offset, old.loop_offset))
			assert(music.stream.loop == old.loop and !fx.stereo)
	music.return_to_map()
	var key := InputEventKey.new()
	key.pressed = true
	key.keycode = KEY_TAB
	app._input(key)
	assert(panel.clips.item_count == 36)
	var bg: AudioStreamPlayback = music.get_stream_playback()
	for i in 36:
		panel.clips.select(i)
		panel.clips.item_selected.emit(i)
		assert(fx.preview.stream == fx.clip(0x1a + i))
	assert(music.get_stream_playback() == bg)
	panel.effect_modes[1].button_pressed = true
	panel.effect_modes[1].pressed.emit()
	assert(fx.stereo and !music.orchestral and fx.preview.stream == fx.clip(0x3d))
	panel.music_volume.value = 42
	panel.effect_volume.value = 0
	assert(AudioServer.is_bus_mute(AudioServer.get_bus_index("SFX")))
	assert(!AudioServer.is_bus_mute(AudioServer.get_bus_index("Music")))
	assert(absf(db_to_linear(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Music"))) - .42) < .001)
	music.settings_path = "res://build/test_audio.cfg"
	music.save_settings()
	music.set_levels(85, 90)
	music.set_versions(true, false)
	music.load_settings()
	assert(fx.stereo and !music.orchestral and music.music_level == 42 and music.effects_level == 0)
	music.settings_path = ""
	panel.music_volume.value = 100
	panel.effect_volume.value = 100
	app._input(key)
	key.keycode = KEY_F9
	key.shift_pressed = true
	for enabled in [true, false]:
		app._input(key)
		assert(music.orchestral == enabled and fx.stereo == enabled)
		assert(
			panel.music_modes[int(enabled)].button_pressed and panel.effect_modes[int(enabled)].button_pressed
		)
	print("PASS 52 live version switches, FX preview, volume controls, persistence and Shift+F9")


func check_wall():
	app.open_map(0)
	app.place_test(0, 0)
	var fx = app.sfx
	var start: int = fx._turn
	app.walk(Vector2.LEFT, .5, 1)
	assert(fx.players[start].stream == fx.clip(0x1b))
	assert(fx._turn == (start + 1) % 8)
	app.walk(Vector2.ZERO, .1, 1)
	app.walk(Vector2.LEFT, .1, 1)
	assert(fx._turn == (start + 2) % 8)
	print("PASS held collision sounds only once per press")


func check_march():
	app.open_map(2)
	for fps in [30, 60, 120, 144]:
		app.place_test(18, 22)
		var start: Vector2 = app.pos
		for f in fps:
			app.walk(Vector2.RIGHT, 1. / fps, 1)
		assert(app.pos - start == Vector2(120, 0), "speed at %d fps" % fps)
		app.walk(Vector2.ZERO, 4. / 60., 1)
		assert(app.pos == app.dest and app.pos - start == Vector2(128, 0))
	app.place_test(18, 22)
	var trail: Array = app.spots.duplicate()
	for direction in [Vector2.RIGHT, Vector2.UP, Vector2.DOWN, Vector2.LEFT]:
		app.walk(direction, 1. / 60., 1)
		app.walk(Vector2.ZERO, 7. / 60., 1)
		assert(app.pos == trail[0] + direction * 16 and app.spots[1] == trail[0] and app.spots[2] == trail[1])
		trail = app.spots.duplicate()
	var foot: int = app.gait
	app.walk(Vector2.ZERO, 32. / 60., 1)
	assert(app.gait == (foot ^ 0x80))
	app.open_map(0)
	app.place_test(321, 119)
	app.route_step(Vector2.UP, "02")
	assert(app.bgm.current_track == 7)
	assert(app.sfx.players[app.sfx._turn - 1].stream == app.sfx.clip(0x2b))
	app.place_test(10, 15)
	app.route_step(Vector2.UP, "0D")
	assert(app.bgm.current_track == 11)
	app.backtrack()
	assert(app.bgm.current_track == 7)
	app.backtrack()
	assert(app.bgm.current_track == 1)
	print("PASS 30/60/120/144 fps, release, turn, idle gait, world/city/palace backtrack")
	var key := InputEventKey.new()
	key.pressed = true
	key.keycode = KEY_TAB
	app._input(key)
	assert(app.panel.visible and app.songs.item_count == 27)
	app.songs.item_selected.emit(0x12 + 1)
	assert(app.bgm.current_track == 0x12)
	app.songs.item_selected.emit(0)
	assert(app.bgm.current_track == 1)
	app._input(key)
	key.keycode = KEY_F8
	app._input(key)
	assert(app.bgm.current_track == 2)
	key.keycode = KEY_F9
	app._input(key)
	assert(app.bgm.muted)
	assert(AudioServer.is_bus_mute(AudioServer.get_bus_index("Music")))
	assert(AudioServer.is_bus_mute(AudioServer.get_bus_index("SFX")))
	key.keycode = KEY_F7
	for id in range(3, 7):
		key.ctrl_pressed = id >= 5
		key.shift_pressed = id % 2 == 0
		app._input(key)
		assert(app.bgm.current_track == id)
		app._input(key)
		assert(app.bgm.current_track == (0x15 if key.shift_pressed else 0x16))
		app._input(key)
		assert(app.bgm.current_track == 2)
	print("PASS music picker, chapter, mute, battle keys, early exit")


func run():
	AudioServer.set_bus_mute(0, true)
	app = load("res://game/maps.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	root.add_child(app)
	app.set_process(false)
	for enhanced in [false, true]:
		app.bgm.set_versions(enhanced, enhanced)
		check_bank()
		check_switches()
		check_effects(enhanced)
	check_versions()
	check_wall()
	check_march()
	quit()
