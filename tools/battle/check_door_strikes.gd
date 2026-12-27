extends "res://tools/check_chapter_one.gd"


## 同一套行军输入、攻击计时和音效播放器，使用独立测试状态。
func door(x: int, y: int, d: Vector2i, code: String, expected: Vector2):
	app.place_test(x, y)
	walk(d)
	check(c.code == code, "door " + code)
	check(app.facing.count(expected) == 3, "facing " + str(app.facing))
	check(app.spots.count(app.pos) == 3, "stacked party")


func doors():
	for d: Vector2i in DIRS:
		app.open_map(0)
		door(321 - d.x, 118 - d.y, d, "02", Vector2.UP)
		door(10, 15, Vector2i.UP, "0D", Vector2.UP)
		door(7, 29, Vector2i.DOWN, "02", Vector2.DOWN)
		door(13, 25, Vector2i.UP, "V08-12-41", Vector2.UP)
		door(8, 14, Vector2i.DOWN, "02", Vector2.DOWN)
		door(21, 28, Vector2i.DOWN, "00", Vector2.DOWN)
	app.open_map(0)
	door(345, 83, Vector2i.RIGHT, "0A", Vector2.UP)
	door(25, 29, Vector2i.DOWN, "00", Vector2.DOWN)
	door(347, 89, Vector2i.RIGHT, "03", Vector2.RIGHT)
	app.open_map(1)
	door(290, 275, Vector2i.UP, "R99-13", Vector2.UP)
	# 旧档中出口可能保留了以前的来向。
	app.history[-1][2] = Vector2.LEFT
	door(47, 25, Vector2i.RIGHT, "01", Vector2.DOWN)


func attack_sounds(actor: Dictionary, hits: Array, expected: Array):
	var b = f.fight
	var sfx = app.sfx
	# 此组手工构造命中列表，不能沿用上一条真实指令留下的播放时钟。
	b.playback.clear()
	b.actor = actor
	b.victim = b.sides[1 - actor.side][0]
	b.strikes.clear()
	for sound in hits:
		b.strikes.append(Vector2i(sound, 0 if sound == 0x3d else 7))
	f.next_strike_sound = 0
	var slot: int = sfx._turn
	var duration: float = f.action_duration()
	# 总攻可能在首个屏幕帧内完成接近。按原动画的出招点核对声音。
	var fx = ui.battlefield.strike
	var tick: float = duration / fx.ticks(b)
	f.timer = duration - (fx.STEP - 1) * tick
	f.advance_strike_audio()
	check(sfx._turn == slot, "silent approach")
	f.timer = duration - fx.STEP * tick
	f.advance_strike_audio()
	check(sfx._turn == (slot + 1) % sfx.VOICES, "swing starts on the attack frame")
	for i in range(1, ceili(duration * 60) + 1):
		if i / 60. <= fx.STEP * tick:
			continue
		f.timer = maxf(0., duration - i / 60.)
		f.advance_strike_audio()
	f.advance_strike_audio()
	for sound in expected:
		check(sfx.players[slot].stream == sfx.clip(sound), "expected " + str(sound) + " " + actor.title)
		slot = (slot + 1) % sfx.VOICES
	check(slot == sfx._turn, "no duplicated sounds")
	sfx.stop_all()


func sound_test(stereo: bool):
	var sfx = app.sfx
	app.bgm.set_versions(false, stereo)
	var b = f.fight
	var u = b.sides[0][0]
	var v = b.sides[1][0]
	var archer = b.sides[0][1]
	check(army.officer(archer.id).weapon == 4, "archer")
	for speed in 3:
		f.rush = speed > 0
		f.fast = speed == 2
		attack_sounds(u, [0x1f, 0x21], [0x1f, 0x27, 0x21, 0x27])
		attack_sounds(v, [0x20, 0x22], [0x20, 0x27, 0x22, 0x27])
		attack_sounds(archer, [0x1f, 0x21], [0x25, 0x26, 0x25, 0x26])
		attack_sounds(u, [0x3d, 0x21], [0x3d, 0x21, 0x27])
	# 快进音效越过八声道边界时，最长的敌军奋战仍应自然播完。
	var slot: int = sfx._turn
	sfx.play(0x22)
	var tail: AudioStreamPlayer = sfx.players[slot]
	var done := [false]
	tail.finished.connect(func(): done[0] = true, CONNECT_ONE_SHOT)
	for i in 10:
		sfx.play(0x27 if i % 2 else 0x1f)
	check(tail.playing and tail.stream == sfx.clip(0x22), "no voice stealing")
	# 音频线程按真实时间混音。等待 finished 信号，避免加载资源时用游戏帧时间误判。
	var deadline := Time.get_ticks_msec() + 2400
	var played := 0.
	while not done[0] and Time.get_ticks_msec() < deadline:
		played = maxf(played, tail.get_playback_position())
		await process_frame
	check(done[0] and not tail.playing, "natural end stereo=" + str(stereo))
	print("SFX stereo=", stereo, " finished=", done[0], " last position=", played)


func run():
	app = load("res://game/main.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	root.add_child(app)
	app.set_process(false)
	ui = app.front
	c = ui.campaign
	f = ui.field
	f.encounters = false
	army = f.army
	ui.xuzhou()
	ui.change(ui.Mode.FIELD)
	doors()
	ui.xuzhou()
	army.reset()
	army.rng.seed = 1205
	army.state.order = [2, 70, 123, 138, 8]
	army.state.level = 25
	for id in army.state.order:
		army.state.members[str(id)] = {"hp": army.maximum(id), "bag": []}
	f.begin_combat(23)
	var b = f.fight
	f.rush = true
	f.play_round()
	var start: int = b.round_no
	check(not b.actor.is_empty() and f.timer > 0., "immediate action")
	for i in 100:
		check("回合" not in b.message and not b.message.is_empty(), "rush " + b.message)
		if b.round_no > start:
			break
		f.advance(2.)
	check(b.round_no > start, "round mechanics")
	for stereo in [false, true]:
		await sound_test(stereo)
	print("DOOR STRIKES ", checks, " checks, ", failures, " failures")
	app.queue_free()
	await process_frame
	quit(int(failures > 0))
