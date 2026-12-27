extends "res://tools/check_system.gd"
## 逐表对照真实结算，再从战斗指令选人。传 -- --shots --output=目录 可留图。
const Battle = preload("res://game/battle/battle.gd")
const Six = preload("res://game/story/chapter_six.gd")


class Probe:
	extends "res://game/battle/battle.gd"
	var ticket := 0
	var roll := 0

	func rand(n: int) -> int:
		return ticket if n == 256 else roll


class Columns:
	extends "res://game/ui/field_paint.gd"
	var panels: Array[Rect2] = []
	var labels: Array[String] = []
	var areas: Array[Rect2] = []

	func frame(x: float, y: float, w: float, h: float, portrait := false):
		panels.append(Rect2(x, y, w, h))

	func line(x: float, y: float, w: float):
		pass

	func text(x: float, y: float, w: float, value, pt := 30, color := WHITE, align := 0, offset_y := 0):
		labels.append(str(value))
		areas.append(Rect2(x, y - 16, w, 32))


func check_columns() -> void:
	var expected := [Rect2(79, 385, 336, 291), Rect2(431, 385, 380, 291), Rect2(825, 385, 375, 291)]
	var fight := Probe.new()
	fight.start(party, 0, 0)
	var count := 0
	for id in party.db.generals.size():
		var raw: Dictionary = party.db.generals[id]
		if not raw.has("loot"):
			continue
		count += 1
		fight.sides[1] = [{"id": id}]
		var preview := fight.preview_drops()
		for mode in ["ordinary", "extra", "story"]:
			var sheet := Columns.new()
			sheet.army = party
			sheet.p = {"id": "inspect", "pos": 0, "rows": [id], "extra": {}}
			if mode != "story":
				preview.late_rate = .015 if mode == "extra" else 0.
				sheet.p.extra.drops = preview
			sheet._detail_skills(id, {}, raw, true, false)
			var tag := "%d %s" % [id, mode]
			check(sheet.panels == expected, "fixed three columns " + tag)
			check(sheet.labels.has("本战无掉落") == (mode == "story"), "no drops " + tag)
			check(sheet.labels.has("全队额外掉落") == (mode == "extra"), "team footer " + tag)
			check(not sheet.labels.has("的卢马"), "story gift excluded " + tag)
			var occupied: Array[Rect2] = []
			for rect in sheet.areas:
				check(Rect2(0, 0, 1280, 720).encloses(rect), "on screen " + tag)
				check(not occupied.any(func(other): return rect.intersects(other)), "no overlap " + tag)
				occupied.append(rect)
			if mode != "story":
				for item in preview.by_slot[0].items:
					check(sheet.labels.has(party.item(item).name), "item visible " + tag)
	print("INSPECT COLUMNS ", count, " officers, ordinary, extra and story")


func check_tables() -> void:
	var probe := Probe.new()
	probe.start(party, 0, 0)
	probe.ended = "win"
	probe.sides[1] = [{"id": 25}]
	probe.rules = probe.rules.duplicate(true)
	var key_id: int = party.officer(25).loot
	# 含未被现役武将使用的表，另造一行重复物品与空栏，仅替换探针自己的副本。
	var tables: Array = party.db.rules.drops + [[84, 0, 0, 84, 0, 84]]
	for row in tables:
		probe.rules.drops[key_id] = row
		var counts := {}
		for ticket in 256:
			probe.ticket = ticket
			for roll in 64:
				probe.roll = roll
				var item := probe._roll_drop_item()
				counts[item] = counts.get(item, 0) + 1
		var drops := probe.preview_drops().by_slot[0]
		var miss := 1.
		for rate in drops.items.values():
			miss -= rate
		check(miss == counts[0] / 16384., "empty rolls " + str(row))
		counts.erase(0)
		check(drops.items.size() == counts.size(), "nonempty items " + str(row))
		for item in counts:
			check(drops.items.get(item, -1.) == counts[item] / 16384., "item %d" % item)
	print("DROP TABLES ", tables.size(), " cases, ", tables.size() * 16384, " tickets")


func open_enemy(group: int, ids: Array = []) -> void:
	var fight: Battle = field.fight
	fight.start(party, group, 0)
	if ids:
		fight.sides[1].clear()
		for id in ids:
			var unit := fight.unit(id, 1, fight.sides[1].size())
			unit.sp = unit.enemyTP
			fight.sides[1].append(unit)
	field.battle_root()
	field.combat_command(3)
	field.accept()
	check(field.current.id == "inspect" and field.current.pos == 0, "enemy tab %d" % group)


func check_navigation() -> void:
	open_enemy(0)
	var preview: Battle.DropPreview = field.current.extra.drops
	var first := preview.by_slot[0]
	check(field.paint._drop_percent(first.items[84]) == "4.10%", "rounded item percentage")
	check(field.paint._drop_percent(.03) == "3.00%", "consistent decimal places")
	check(first.items.size() == 4 and first.items[84] == 21. / 512., "Ji Ling first item")
	check(not preview.late_rate, "no extra team drops")
	await snap("ordinary")
	field.back()
	var fight: Battle = field.fight
	fight.sides[1][0].hp = 0
	var saved_rng: int = party.rng.state
	var state: Dictionary = party.state.duplicate(true)
	var plans := fight.plans.duplicate(true)
	field.current.pos += 3
	field.accept()
	preview = field.current.extra.drops
	check(field.current.pos == 3 and preview.by_slot[0].items == first.items, "fallen enemy still counts")
	var miss := 1. - 60. * 21 / 16384
	var rate := (1. - 54. * 21 / 16384) * miss * miss * 21 / 512
	check(is_equal_approx(preview.by_slot[3].items[36], rate), "fourth position")
	key(KEY_RIGHT)
	check(field.current.pos == 4 and field.current.extra.drops == preview, "switch same-name soldiers")
	check(is_equal_approx(preview.by_slot[4].items[36], rate * miss), "fifth position")
	check(
		field.paint._drop_percent(preview.by_slot[4].items[36]) == "%.2f%%" % (rate * miss * 100.),
		"rear item"
	)
	await snap("soldier")
	key(KEY_X)
	check(field.current.id == "target" and field.current.pos == fight.sides[0].size() + 4, "return target")
	key(KEY_LEFT)
	field.accept()
	check(field.current.id == "inspect" and not field.current.extra.has("drops"), "allied page unchanged")
	await snap("ally")
	check(party.rng.state == saved_rng and party.state == state and fight.plans == plans, "read only")


func check_specials() -> void:
	party.state.chapter = 3
	open_enemy(21)
	var camp: Battle.DropPreview = field.current.extra.drops
	check(camp.by_slot.size() == 5 and not camp.late_rate, "ordinary camp drops only")
	for enemy in camp.by_slot:
		check(not enemy.items.has(party.DILU), "Dilu belongs to the story")
	await snap("dilu")
	for group in [29, 30, 31]:
		field.fight.fixed = group
		check(not field.fight.preview_drops().by_slot.is_empty(), "early pursuit win %d" % group)
		field.fight.timed_exit = "pursuit"
		check(field.fight.preview_drops().by_slot.is_empty(), "timed pursuit %d" % group)
		field.fight.timed_exit = ""
	field.fight.fixed = 50
	check(field.fight.preview_drops().by_slot.is_empty(), "no duel rewards")
	party.state.chapter = 6
	for pair in [
		[66, Six.Step.LUOFENG],
		[67, Six.Step.LUOFENG],
		[69, Six.Step.YAN],
		[72, Six.Step.YAN],
		[124, Six.Step.LAST]
	]:
		party.state.flags.chapter_six = pair[1]
		open_enemy(pair[0])
		check(not field.current.extra.has("drops"), "story victory skips rewards %d" % pair[0])
		if pair[0] == 66:
			await snap("story")
	party.state.flags.chapter_six = Six.Step.BEIFA
	open_enemy(66)
	check(field.current.extra.has("drops"), "same formation outside story")
	open_enemy(-1, [151, 252, 252, 252, 252])
	var preview: Battle.DropPreview = field.current.extra.drops
	var miss := 1. - 60. * 21 / 16384
	check(preview.by_slot[0].items.size() == 6, "all six slots")
	# 日版模式没有移植版的北伐额外掉落。
	var officer_rate := 0. if field.fight.jp_orders else 6. / 256 * pow(miss, 4)
	check(is_equal_approx(preview.late_rate, officer_rate), "officer-led patrol")
	await snap("beifa")
	field.chinese.select("hant")
	field.queue_redraw()
	await snap("traditional")
	field.chinese.select("hans")
	field.pixel = false
	field.queue_redraw()
	await snap("system_font")
	field.pixel = true
	open_enemy(-1, [247, 252])
	await snap("skills")
	open_enemy(-1, [186, 252])
	await snap("formations")
	open_enemy(0, [30, 19, 217])
	await snap("short")
	key(KEY_RIGHT)
	await snap("four")
	key(KEY_RIGHT)
	await snap("six")
	open_enemy(0, [52, 252])
	await snap("mixed")
	open_enemy(-1, [252, 151])
	var troop_rate := 0. if field.fight.jp_orders else (1. - 21. / 256) / 256
	check(field.current.extra.drops.late_rate == troop_rate, "troop-led patrol")
	party.state.flags.chapter_six = Six.Step.HANZHONG
	check(not field.fight.preview_drops().late_rate, "before northern campaign")


func run():
	shots = DisplayServer.get_name() != "headless" and "--shots" in OS.get_cmdline_user_args()
	out_folder = "res://build/battle_drops/"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			out_folder = arg.trim_prefix("--output=")
	if shots:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_folder))
	AudioServer.set_bus_mute(0, true)
	load_game()
	await process_frame
	ui.xuzhou()
	ui.change(ui.Mode.FIELD)
	party.reset()
	field.update_walk()
	field.pixel = true
	field.chinese.select("hans")
	check_columns()
	check_tables()
	field.begin_combat(0)
	await check_navigation()
	await check_specials()
	for lang in ["hans", "hant"]:
		field.chinese.select(lang)
		var font: Font = field.chinese.pixel_font()
		for c in field.chinese.display("敌军习得计策阵法暂未本将掉落全队额外每件普通全空时才判定本战无0123456789.%/"):
			check(font.has_char(c.unicode_at(0)), lang + " glyph " + c)
	print("BATTLE DROPS ", checks, " checks, ", failed, " failures")
	app.queue_free()
	await process_frame
	quit(int(failed > 0))
