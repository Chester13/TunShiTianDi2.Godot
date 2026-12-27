extends "res://tools/ui/check_fc_commands.gd"
## 同一队列在普通、快速、总攻和按住确认时均须完成演出，跨页不能消费连发事件。
var frames := 0
const DialogueSteps = preload("res://tools/support/dialogue_steps.gd")


func touch_a(down: bool, cancel := false):
	var pad = ui.touch
	var ev := InputEventScreenTouch.new()
	ev.index = 1
	ev.position = pad._center(pad._keys[pad.A])
	ev.pressed = down
	ev.canceled = cancel
	app._input(ev)


func repeat_key(code := KEY_Z):
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	ev.echo = true
	app._input(ev)


func keyboard_hold(code: Key, down: bool):
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()


func sample(kind: String, rate: int, holding: bool, fast: bool) -> Array:
	rush_fixture()
	field.fast = fast
	field.pages.clear()
	field.go("play", "", [], Callable())
	var target: Dictionary = b.sides[1][0]
	var actor: Dictionary = b.sides[0][0]
	actor.iq = 220
	b.queue = [{"unit": actor, "cmd": b.choice(kind, target, 10 if kind == "spell" else 0)}]
	check(field.play_action(), "start " + kind)
	var start: float = field.timer
	var q: int = b.queue.size()
	var hp: int = target.hp
	if holding:
		touch_a(true)
	check(field.timer == start and start > 0 and ui.touch.held(4) == holding, "press never clears " + kind)
	var n := 0
	var last: float = field.timer
	var sounded := 0
	var voice: int = app.sfx._turn
	while field.current.id == "play" and n < rate * 20:
		if holding:
			repeat_key()
			check(field.timer == last, "echo preserves current frame")
		field.advance(1. / rate)
		if field.current.id == "play" and b.queue.size() == q:
			check(
				field.timer <= last and field.timer >= 0 and target.hp == hp,
				"one-way clock and single damage"
			)
			last = field.timer
		sounded += posmod(app.sfx._turn - voice, app.sfx.VOICES)
		voice = app.sfx._turn
		n += 1
	if holding:
		touch_a(false)
	check(field.current.id == "battle" and n > 1, "complete " + kind)
	frames += n
	return [n, snapshot(), sounded]


func check_speed():
	for rate in [30, 60, 120]:
		for kind in ["hit", "spell"]:
			for quick in [false, true]:
				var normal := sample(kind, rate, false, quick)
				var held := sample(kind, rate, true, quick)
				var context := str([kind, rate, quick, normal[0], held[0]])
				check(held[0] == normal[0], "A never changes action duration " + context)
				check(normal.slice(1) == held.slice(1), "same damage, TP, RNG and SFX " + context)
				print("PACE ", context, " cues=", normal[2])
	field.fast = false


func check_devices():
	rush_fixture()
	field.pages.clear()
	field.go("play", "", [], Callable())
	field.timer = 1.
	var original: Array = field.mapping.duplicate()
	for k in [KEY_Z, KEY_ENTER, KEY_KP_ENTER, KEY_J, KEY_V]:
		if k == KEY_V:
			field.mapping[4] = KEY_V
		var before: float = field.timer
		keyboard_hold(k, true)
		check(Input.is_key_pressed(k) and field.timer == before, "held " + str(k))
		field.advance(.01)
		check(is_equal_approx(field.timer, before - .01), "unchanged clock")
		keyboard_hold(k, false)
		field.advance(.01)
		check(is_equal_approx(field.timer, before - .02), "release continues same clock")
	keyboard_hold(KEY_Z, true)
	check(not field.held(4, []), "old confirmation key unbound")
	keyboard_hold(KEY_Z, false)
	field.mapping = original
	for swap in [false, true]:
		field.swap_touch_ab = swap
		ui.refresh_touch()
		touch_a(true)
		check(ui.touch.held(4), "A after swap " + str(swap))
		touch_a(false, true)
		check(not ui.touch.held(4), "touch cancellation releases A")
	var pad_event := InputEventJoypadButton.new()
	pad_event.button_index = field.pad[4]
	pad_event.pressed = true
	var before: float = field.timer
	app._input(pad_event)
	check(field.timer == before, "controller A never skips")
	pad_event.pressed = false
	app._input(pad_event)
	field.rush = true
	key(KEY_X)
	check(not field.rush and field.stopping_rush and field.timer == before, "B requests end of rush")
	field.stopping_rush = false


func check_pages():
	field.fast_text = false
	field.battle_text_line("军令", field.battle_root)
	DialogueSteps.back_inputs(app, ui.touch)
	check(
		field.current.id == "battle_text" and field.visible_letters() == 0, "B leaves battle speech printing"
	)
	repeat_key()
	check(field.current.id == "battle_text", "echo cannot skip a story line")
	key(KEY_Z)
	check(
		field.current.id == "battle_text" and field.visible_letters() == -1, "first press fills a story line"
	)
	DialogueSteps.back_inputs(app, ui.touch)
	check(
		field.current.id == "battle_text" and field.visible_letters() == -1, "B leaves full speech on screen"
	)
	repeat_key()
	check(field.current.id == "battle_text", "held confirmation cannot skip full text")
	key(KEY_Z)
	check(field.current.id == "battle", "new press confirms a story line")
	for outcome in ["win", "lose"]:
		if not field.combat:
			field.begin_combat(0)
		prepare(0)
		field.pages.clear()
		field.go("play", "", [], Callable())
		b.ended = outcome
		field.timer = .3
		touch_a(true)
		field.advance(.05)
		check(field.current.id == "play" and is_equal_approx(field.timer, .25), "last animation visible")
		field.advance(.26)
		check(field.current.id == "result" and not b.result.is_empty(), "show " + outcome)
		var rewards := [field.s.gold, field.s.xp, b.result]
		var receipt: Dictionary = field.current.duplicate(true)
		DialogueSteps.back_inputs(app, ui.touch)
		check(field.current == receipt, "B keeps partial results unchanged")
		for tick in 90:
			repeat_key()
			field.advance(1. / 60.)
		check(
			field.current.id == "result" and rewards == [field.s.gold, field.s.xp, b.result],
			"no repeated dismiss or rewards"
		)
		touch_a(false)
		receipt = field.current.duplicate(true)
		DialogueSteps.back_inputs(app, ui.touch)
		check(
			field.current == receipt and rewards == [field.s.gold, field.s.xp, b.result],
			"B cannot close results or repeat rewards"
		)
		check(field.current.id == "result", "release does not confirm")
		touch_a(true)
		touch_a(false)
		if outcome == "win":
			check(
				field.current.id == "result" and field.current.extra.code == 0x3d,
				"next press only opens rewards"
			)
			for i in 60:
				if not field.combat:
					break
				key(KEY_Z)
		check(not field.combat and ui.mode == ui.Mode.FIELD, "confirmed pages exit " + outcome)


func check_reading():
	field.fast_text = false
	ui.change(ui.Mode.TALK)
	ui.pages = PackedStringArray(["第一句，短按补全。", "第二句，长按续读。", "第三句，松手停在这里。", "第四句，恢复正常出字。"])
	ui.page = 0
	ui.show_page()
	DialogueSteps.back_inputs(app, ui.touch)
	check(
		ui.mode == ui.Mode.TALK and ui.page == 0 and ui.words.visible_characters == 0,
		"B keeps field dialogue printing"
	)
	touch_a(true)
	check(
		ui.page == 0 and ui.words.visible_characters == ui.words.text.length(), "press reveals current page"
	)
	for i in 180:
		ui.advance(1. / 60.)
		if ui.page == 1:
			break
	check(
		ui.page == 1 and ui.words.visible_characters == ui.words.text.length(),
		"held A advances and completes next page"
	)
	DialogueSteps.back_inputs(app, ui.touch)
	check(
		ui.mode == ui.Mode.TALK and ui.page == 1 and ui.touch.held(4),
		"B neither turns the page nor releases A"
	)
	ui.advance(5.)
	check(ui.page == 1, "long frame cannot consume a page")
	for i in 180:
		ui.advance(1. / 60.)
		if ui.page == 2:
			break
	check(ui.page == 2 and ui.words.visible_characters == ui.words.text.length(), "held A continues reading")
	touch_a(false, true)
	for i in 180:
		ui.advance(1. / 60.)
	check(ui.page == 2 and not ui.dialogue_hold.active, "release holds current page")
	key(KEY_Z)
	check(ui.page == 3 and ui.words.visible_characters == 0, "next tap returns to typing")
	keyboard_hold(KEY_ENTER, true)
	for i in 25:
		ui.advance(1. / 60.)
	check(ui.words.visible_characters == ui.words.text.length(), "keyboard hold")
	keyboard_hold(KEY_ENTER, false)
	ui.advance(1. / 60.)
	DialogueSteps.back_inputs(app, ui.touch)
	check(ui.mode == ui.Mode.TALK and ui.page == 3, "B leaves final line visible")
	key(KEY_Z)
	check(ui.mode == ui.Mode.FIELD, "A exits after the last line")
	field.begin_combat(0)
	field.pages.clear()
	field.go(
		"battle_text",
		"",
		[],
		field.battle_root,
		{"event": "opening", "lines": [{"actor": {}, "line": "传令。"}, {"actor": {}, "line": "伏兵已至。"}]}
	)
	field.next_battle_text()
	touch_a(true)
	for i in 180:
		field.advance(1. / 60.)
		if b.message == "伏兵已至。":
			break
	check(b.message == "伏兵已至。" and field.visible_letters() == -1, "battle speech automatically displayed")
	for i in 200:
		field.advance(1. / 60.)
	check(field.current.id == "battle" and not field.rush, "stop at battle command")
	touch_a(false)
	# 续读到周仓的选择时，应停在原选项而且不自动加入。
	field.battle_text_line("选择前的对话。", field.offer_zhou_cang)
	touch_a(true)
	for i in 240:
		ui.advance(1. / 60.)
	check(
		field.current.id == "confirm" and field.current.pos == 0 and 12 not in field.s.order,
		"never select answer"
	)
	touch_a(false)


func check_held_opening():
	field.combat = false
	field.close()
	ui.home()
	field.fast_text = false
	field.virtual_buttons = true
	ui.refresh_touch()
	ui.title_screen.start_game()
	var opening = ui.title_screen.opening
	DialogueSteps.back_inputs(app, ui.touch)
	check(
		ui.mode == ui.Mode.PROLOGUE and opening.row == 0 and opening.revealed == 0,
		"B leaves opening on its first page"
	)
	touch_a(true)
	var shown := {}
	for tick in 8200:
		ui.advance(1. / 60.)
		if ui.mode != ui.Mode.PROLOGUE:
			break
		if opening.moving:
			continue
		if opening.row == 0 and not opening.hold.active:
			continue
		if not shown.has(opening.row):
			check(opening.row == shown.size(), "hold keeps every page in order")
			check(opening.revealed == opening.body.length(), "full on first held frame " + str(opening.row))
			DialogueSteps.back_inputs(app, ui.touch)
			check(
				ui.mode == ui.Mode.PROLOGUE and opening.row == shown.size(), "B cannot jump out of narration"
			)
			shown[opening.row] = true
	check(
		(
			shown.size() == 27
			and ui.mode == ui.Mode.TALK
			and ui.page == 0
			and ui.portrait.accessibility_name == "皇帝"
		),
		"held prologue enters the palace"
	)
	check(
		ui.touch.held(4) and ui.words.visible_characters == ui.words.text.length(),
		"first palace dialogue instantly complete"
	)
	touch_a(false)
	var first = ui.words.text
	for i in 150:
		ui.advance(1. / 60.)
	check(
		ui.page == 0 and ui.words.text == first and not ui.dialogue_hold.active,
		"release stops on the first palace line"
	)


func run():
	AudioServer.set_bus_mute(0, true)
	load_game()
	await process_frame
	ui.xuzhou()
	ui.change(ui.Mode.FIELD)
	party.reset()
	for id in [8, 7]:
		ui.campaign.roster.join(id)
	b = field.fight
	ui.campaign.step = -1
	field.virtual_buttons = true
	field.begin_combat(7)
	ui.refresh_touch()
	check_devices()
	check_speed()
	check_pages()
	check_reading()
	check_held_opening()
	print("BATTLE HOLD frames=", frames, " checks=", checks, " failures=", failed)
	app.queue_free()
	await process_frame
	quit(int(failed > 0))
