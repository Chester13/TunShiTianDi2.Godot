extends "res://tools/check_system.gd"
## 战斗道具的携带、命令取消与行动中断。完整战斗、复归和伏击消耗由章节脚本另测。
const Battle = preload("res://game/battle/battle.gd")
const Items = preload("res://game/battle/combat_items.gd")
const Five = preload("res://game/story/chapter_five.gd")


func prepare():
	party.reset()
	field.s.chapter = 5
	field.s.level = 45
	field.s.flags = {"chapter_five": Five.Step.JINNANG, "done_41": true, "jinnang_done": true}
	ui.campaign.roster.join(8)
	field.s.order = [2, 3, 8]
	field.s.reserve = [1]
	field.s.advisor = 8
	for id in field.s.order:
		party.replenish(id)
		party.bag(id).clear()
	field.update_walk()


func restrictions():
	var battle = Battle.new()
	for item in [Items.SECRET_BOOK, Items.RAIN_BOOK, Items.STRATAGEM_BAG]:
		prepare()
		var group: int = {Items.SECRET_BOOK: 28, Items.RAIN_BOOK: 112, Items.STRATAGEM_BAG: 42}[item]
		var id := 3 if group == 42 else 8
		var name: String = party.item(item).name
		battle.start(party, group, 0)
		var holder: Dictionary = battle.live(0).filter(func(u): return u.id == id).front()
		var other: Dictionary = battle.live(0).front()
		party.stash(item)
		check(not battle.story_item_allowed(holder, item), name + " in stock")
		check(battle.use_bag(holder, holder, item) == "物品已经用完", name + " no remote access")
		party.move_item(field.s.armory, field.s.armory.find([item, 1, false]), other.id)
		check(not battle.story_item_allowed(holder, item), name + " on someone else")
		if group != 42:
			check(battle.use_bag(other, other, item) == "战斗中无法使用", name + " wrong reader")
			check(party.bag_index(other.id, item) >= 0, name + " wrong reader keeps book")
		party.move_item(party.bag(other.id), party.bag_index(other.id, item), id)
		check(battle.story_item_allowed(holder, item), name + " eligible holder")
		check(not battle.story_item_allowed({"id": id, "side": 1}, item), name + " enemy")
		battle.start(party, 41, 0)
		check(battle.use_bag(holder, holder, item) == "战斗中无法使用", name + " wrong battle")
		check(party.bag_index(id, item) >= 0 and battle.timed_exit.is_empty(), name + " retained")
		battle.start(party, group, 0)
		holder = battle.live(0).filter(func(u): return u.id == id).front()
		var cmd: Dictionary = battle.choice("item", holder, item)
		battle.set_hp(holder, 0)
		check(not battle._execute_order({"unit": holder, "cmd": cmd}), name + " fallen before acting")
		check(party.bag_index(id, item) >= 0 and battle.timed_exit.is_empty(), name + " no effect or loss")


func manual_bag():
	prepare()
	party.rng.seed = 0xFC22A
	check(party.give(party.bag(3), Items.STRATAGEM_BAG), "Zhang Fei carries bag")
	field.begin_combat(42)
	for tick in 600:
		if field.current.id == "battle_text":
			key(KEY_Z)
		elif field.current.id in ["play", "siege"]:
			field.advance(.2)
		else:
			break
	check(field.current.id == "battle" and field.chosen.id == 2, "normal orders for Guan Yu")
	if failed:
		return
	await snap("fan_orders")
	choose(0)
	choose(0)
	check(field.current.id == "action" and field.chosen.id == 3, "second officer acts")
	if failed:
		return
	choose(3)
	check(field.current.id == "consume" and field.current.rows == ["锦囊"], "carrier's own menu")
	if failed:
		return
	await snap("fan_bag")
	key(KEY_X)
	check(field.current.id == "action" and not field.fight.timed_exit, "cancel without opening")
	choose(3)
	choose(0)
	check(field.current.id == "action" and field.chosen.id == 8, "bag waits for execution")
	choose(4)
	check(field.current.id == "play" and field.fight.ended == "", "manual command queued")
	for tick in 100:
		if field.current.id != "play":
			break
		field.advance(2.)
	check(field.current.id == "battle_text" and field.current.extra.event == "307", "lure starts")
	check(field.fight.message.begins_with("张飞打开锦囊"), "reader matches holder, not leader")
	check(party.bag_index(3, Items.STRATAGEM_BAG) >= 0, "kept through the ambush")
	await snap("fan_reader")


func run():
	shots = "--shots" in OS.get_cmdline_user_args()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			out_folder = arg.trim_prefix("--output=")
	if shots:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_folder))
	AudioServer.set_bus_mute(0, true)
	load_game()
	ui.change(ui.Mode.FIELD)
	ui.xuzhou()
	restrictions()
	await manual_bag()
	print("STORY ITEMS checks=", checks, " failures=", failed)
	app.queue_free()
	await process_frame
	await process_frame
	quit(int(failed > 0))
