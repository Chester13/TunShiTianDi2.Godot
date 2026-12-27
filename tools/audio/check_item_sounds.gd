extends "res://tools/ui/check_inventory.gd"


## 通过真正的行军和战斗菜单检查道具声。原版核对模式另由 check_combat_scenes 校验。
func count_sound(since: int, clip_id: int) -> int:
	var found := 0
	var fx = app.sfx
	while since != fx._turn:
		var voice = fx.players[since]
		if voice.stream == fx.clip(clip_id) and voice.bus == &"SFX":
			found += 1
		since = (since + 1) % fx.VOICES
	return found


func march_supply(item: int, effect: int, alive: bool):
	party.reset()
	party.state.spent = 52
	party.bag(1).assign([[item, 1, false]])
	if not alive:
		party.set_troops(1, 0)
	field.update_walk()
	enter()
	tab(party.who(1))
	var voice: int = app.sfx._turn
	pick(party.item(item).name)
	key(KEY_X)
	check(count_sound(voice, effect) == 0, "cancel without item sound")
	pick(party.item(item).name)
	voice = app.sfx._turn
	pick("使用")
	check(count_sound(voice, effect) == int(alive), "field activation " + str([item, alive]))
	check(party.bag(1).is_empty() == alive, "supply consumed only on use")
	if alive:
		check(party.state.smoke > 0 if item == 0x5e else party.state.spent < 52, "field result")
	field.close()


func battle_supply(item: int, effect: int, quick: bool):
	party.reset()
	field.update_walk()
	field.begin_combat(58)
	var battle = field.fight
	battle.jp_orders = false
	field.fast = quick
	field.battle_root()
	var owner: Dictionary = field.chosen
	party.state.spent = 52
	party.bag(owner.id).assign([[item, 1, false]])
	var voice: int = app.sfx._turn
	field.combat_items()
	field.accept()
	check(count_sound(voice, effect) == 0, "silent item order")
	check(battle.plans.has(owner.slot), "item queued")
	battle.queue = [{"unit": owner, "cmd": battle.plans[owner.slot]}]
	field.pages.clear()
	field.go("play", "", [], Callable())
	check(field.play_action(), "item turn")
	check(party.bag(owner.id).is_empty(), "item spent")
	var mark := 73 if item == 0x5e else 83
	voice = app.sfx._turn
	var at := 0
	while field.timer > 0. and at < 300:
		field._advance_action(1. / 60.)
		at += 1
		check(count_sound(voice, effect) == int(field.playback_tick() >= mark), "one sound on item frame")
	check(at < 300 and count_sound(voice, effect) == 1, "end of item sound")
	field.combat = false
	field.close()
	ui.change(ui.Mode.FIELD)


func run():
	AudioServer.set_bus_mute(0, true)
	load_game()
	ui.change(ui.Mode.FIELD)
	party.reset()
	field.update_walk()
	ui.xuzhou()
	for stereo in [false, true]:
		app.bgm.set_versions(false, stereo)
		for k in [0x5e, 0x5f, 0x60, 0x61]:
			var effect := 0x34 if k == 0x5e else 0x33
			for valid in [false, true]:
				march_supply(k, effect, valid)
				battle_supply(k, effect, valid)
		var fx = app.sfx
		fx.stop_all()
		fx.drum_accent(true)
		fx.stop_all()
		for i in fx.VOICES:
			var voice: int = fx._turn
			fx.play(fx.CURSOR)
			check(
				fx.players[voice].pitch_scale == 1. and fx.players[voice].volume_db == 0.,
				"restored menu voice"
			)
	print("ITEM SFX checks=", checks, " failures=", failed)
	app.queue_free()
	await process_frame
	quit(int(failed != 0))
