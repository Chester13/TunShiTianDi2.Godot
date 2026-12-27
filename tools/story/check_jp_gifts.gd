extends "res://tools/story/check_chapter_audit.gd"
## 以日版程序执行的交付结果为期望值。只在测试场景布置满包，逐次打开正式菜单。
const Gifts = preload("res://game/story/story_gifts.gd")
const Choices = preload("res://game/story/story_choices.gd")
const SOURCE = "res://build/fc2-run/source/"
var cases := 0
var outcomes := {}


func bag_ids() -> Array:
	var ids: Array = army.bag(1).map(func(row): return int(row[0]))
	ids.sort()
	return ids


func verify_gift(name: String, mode: String, source: Dictionary, expected: Dictionary):
	if failed:
		return
	var label := name + " " + mode
	var item := int(source.item)
	reset(Step.AUDIENCE)
	place("03", 29, 2)
	f.s.gold = 999 if mode == "short" else 1000
	var bag: Array = army.bag(1)
	bag.clear()
	if name == "755":
		c.roster.give(0x6b)
	if name == "258":
		c.roster.give(0x72)
		c.roster.give(0x73)
	bag.append([0x59, 1, false])
	if mode != "space" and mode != "short":
		while bag.size() < 6:
			bag.append([0x58, 1, false])
	var before := bag_ids()
	var event := ["gift", name, [["flag", "test_finished"]]]
	if name in ["752", "778"]:
		c.run([["ask", "收下吗", [event], name]])
		key(KEY_X if mode == "refuse" else KEY_Z)
	else:
		c.run([event])
	var notified := false
	for i in 24:
		if ui.mode == ui.Mode.APPROACH:
			ui.advance(2.)
		elif ui.mode == ui.Mode.TALK:
			notified = notified or ui.words.text.contains("辎重")
			if ui.page_delay > 0:
				ui.advance(2.)
			else:
				key()
		else:
			break
	var gear: bool = army.slot(item) >= 0
	var shared: bool = army.important(item)
	var battle_item: bool = item in army.Items.STORY_ITEMS
	check(f.current.get("id", "") != "confirm", label + " no discard prompt on overflow")
	check(int(f.s.gold) == int(expected.gold), label + " gold")
	check(not ui.busy() and c.actions.is_empty(), label + " return to field")
	# 原卡满包会询问是否舍弃。此版本入辎重后应与日版有空位时的后续剧情一致。
	var result: Dictionary = source.tests.space if expected.pages.has("008") else expected
	var wanted: Array = result.bag.map(func(i): return int(i))
	wanted.sort()
	if shared:
		check(before == bag_ids(), label + " no personal slot used")
		check(f.s.key_items.count(item) == int(wanted.has(item)), label + " shared delivery")
		if name == "755":
			check(not c.roster.carries(0x6b), label + " tea exchanged")
		if name == "258":
			check(not c.roster.carries(0x72) and not c.roster.carries(0x73), label + " both materials used")
		if name == "5ef":
			c.run([event])
			pages()
			check(f.s.key_items.count(item) == 1 and bag_ids() == before, label + " Shu map remains unique")
	elif gear:
		# 玩家要求装备与普通行囊分开。蛇戟直接进装备栏，无需丢弃普通道具。
		check(c.roster.carries(item) and bag_ids() == before, label + " separate gear")
	elif before.size() == 6 and wanted.has(item):
		check(
			before == bag_ids() and f.s.armory.count([item, 1, false]) == 1,
			label + " fallback to stock without replacing anything"
		)
		check(notified, label + " informs player about stock")
	else:
		if battle_item:
			check(item not in f.s.key_items, label + " physical battle item")
		check(wanted == bag_ids(), label + " contents " + str(bag_ids()) + " vs " + str(wanted))
	var took: bool = wanted.has(item) or gear
	check(c.roster.carries(item) == took, label + " ownership")
	check(f.s.flags.get("test_finished", false) == (took or name == "6f1"), label + " continuation")
	cases += 1
	outcomes[label] = [false, false, false, took, int(f.s.gold)]


func verify_choices():
	var repeats := 0
	for name in Choices.data:
		var record: Dictionary = Choices.data[name]
		for i in 2:
			var cmd := ["ask", "test", name, name]
			var result := Choices.answer(cmd, i)
			var side := "yes" if i == 0 else "no"
			for page in record[side]:
				check(result.pop_front() == ["say", page], name + " page " + str(page))
			if record.has(side + "Battle"):
				check(result.pop_front() == ["battle", int(record[side + "Battle"])], name + " battle")
			if record.get("repeat", "") == side:
				repeats += 1
				check(result.pop_front() == cmd, name + " repeat")
			check(result.is_empty(), name + " no additional command")
		if record.has("join"):
			var response := Choices.recruit(name, "test")
			check(
				(
					response[2][0] == ["join", int(record.join)]
					and response[2][1] == ["say", record.yes[0], true]
				),
				name + " order"
			)
	check(repeats == 23 and Choices.data.size() == 54, "54 prompts / 23 returning edges")


func run():
	app = load("res://game/main.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	root.add_child(app)
	app.set_process(false)
	ui = app.front
	f = ui.field
	c = ui.campaign
	army = f.army
	f.records.folder = "user://jp_gifts"
	var rows: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SOURCE + "gifts.json"))
	verify_choices()
	for name in rows:
		var row: Dictionary = rows[name]
		for variant in row.tests:
			verify_gift(name, variant, row, row.tests[variant])
	check(cases == 48, "all 15 locations")
	if not failed:
		var report := FileAccess.open(SOURCE + "gifts-game.json", FileAccess.WRITE)
		report.store_string(JSON.stringify(outcomes))
		report.close()
	print("JP CHOICES + GIFTS ", cases, " cases, ", checks, " checks, ", failed, " failures")
	app.queue_free()
	await process_frame
	quit(int(failed != 0))
