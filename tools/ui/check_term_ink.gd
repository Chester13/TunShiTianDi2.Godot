extends "res://tools/check_system.gd"
## 两套字库、同名物品、战报命中页和固定三行结算。
const Ink = preload("res://game/ui/term_ink.gd")
const MarkedText = preload("res://game/ui/marked_text.gd")
const ReadResults = preload("res://tools/support/result_pages.gd")
var terms: Ink


func marked_line(value: String, item_id := 0) -> MarkedText.Line:
	return terms.page(PackedStringArray([value]), item_id).lines[0]


func expect_one(raw: String, word: String, color: Color, item_id := 0):
	var source: String = field.chinese.display(raw)
	var name_text: String = field.chinese.display(word)
	var line := marked_line(source, item_id)
	var hits := line.parts.filter(func(part): return part.marked)
	check(line.label == source.replace(name_text, "「" + name_text + "」"), "mark " + source)
	check(hits.size() == 1 and hits[0].color == color, "color " + source)
	check(line.length == source.length(), "original length " + source)


func check_names():
	for k in range(8, party.db.items.size()) + party.EnemyGear.ITEMS.keys():
		var name_text: String = party.item(k).name
		var ink := Ink.SUPPLY
		if party.slot(k) >= 0:
			ink = Ink.GEAR
		elif party.important(k) or k in [0x6a, 0x71, 0x77]:
			ink = Ink.KEY_ITEM
		expect_one("获得" + name_text, name_text, ink, k)
	for k in range(1, party.db.spells.size()):
		var name_text: String = party.spell(k).name
		expect_one("使用了" + name_text + "。", name_text, Ink.spell_color(k))
	expect_one("找到了养由弓。", "养由弓", Ink.KEY_ITEM, 120)
	expect_one("找到了养由弓。", "养由弓", Ink.GEAR, 70)
	expect_one("关羽中了离间计。", "离间计", Ink.AFFLICTION)
	expect_one("关羽解除了离间计。", "离间计", Ink.CONTROL)
	expect_one("布下白马阵。", "白马阵", Ink.TACTIC)
	expect_one("施展火神计。", "火神计", Ink.DAMAGE)
	expect_one("施展落雷计。", "落雷计", Ink.DAMAGE)
	expect_one("拿出火药壶。", "火药壶", Ink.KEY_ITEM)
	expect_one("使用西蜀地图。", "西蜀地图", Ink.KEY_ITEM)
	expect_one("得到了青铜剑。", "青铜剑", Ink.GEAR)
	expect_one("是否使用信？", "信", Ink.KEY_ITEM)
	expect_one("得到酒。", "酒", Ink.KEY_ITEM)
	expect_one("收下了茶。", "茶", Ink.KEY_ITEM)
	expect_one("若能寻得养由弓，便可了却心愿。", "养由弓", Ink.KEY_ITEM)
	expect_one("带上张松的信。", "信", Ink.KEY_ITEM)
	expect_one("茶还没拿来吗？", "茶", Ink.KEY_ITEM)
	expect_one("备齐一百万支箭。", "一百万支箭", Ink.KEY_ITEM)
	expect_one("找到了夹石军令。", "夹石军令", Ink.KEY_ITEM)
	var order: String = field.chinese.display("交出「夹石军令」？")
	var label := marked_line(order)
	check(label.label == order and label.parts[1].color == Ink.KEY_ITEM, "Wu order preserves quotes")
	for raw in [
		"相信主公。",
		"我的信仰",
		"获得信任",
		"使用信物",
		"信使送信",
		"找到了酒店",
		"去酒馆取酒",
		"好茶叶",
		"找到茶商",
		"白马坡",
		"解白马之围",
		"在白马斩颜良",
		"得到 300 金",
		"倒戈了。",
		"疑神疑鬼起来。",
		"无法行动了。",
		"计策未中",
		"什么也没有发现。"
	]:
		var value: String = field.chinese.display(raw)
		check(not marked_line(value).marked, "no false match " + value)
	for raw in ["「六甲天书」", "《六甲天书》", "『六甲天书』"]:
		var line := marked_line(field.chinese.display(raw))
		check(line.label == field.chinese.display("「六甲天书」"), "single quotes " + raw)
	var mixed := marked_line(field.chinese.display("获得青龙甲、赤心丹和兵符。"))
	var marks := mixed.parts.filter(func(part): return part.marked)
	check(marks.map(func(part): return part.color) == [Ink.GEAR, Ink.SUPPLY, Ink.KEY_ITEM], "mixed items")
	var single := marked_line(field.chinese.display("赤心丹")).parts[0]
	for i in 4:
		check(single.visible(i) == field.chinese.display(["", "「赤", "「赤心", "「赤心丹」"][i]), "typewriter %d" % i)
	check(terms.wrap_at("一二三四五六七八九十找到了西蜀地图。", 14) == 13, "wrap before long term")
	var page := terms.page(field.chinese.display("找到了西蜀地\n图。").split("\n"))
	check("".join(page.labels) == field.chinese.display("找到了「西蜀地图」。"), "match across old line break")
	for row in page.labels:
		check(row.count("「") == row.count("」"), "balanced quotes")
	var font: Font = field.chinese.pixel_font()
	check(font.has_char(0x300c) and font.has_char(0x300d), "pixel font corner brackets")


func check_control_reports():
	var fight = field.fight
	fight.start(party, 0, 0)
	for side in 2:
		for k in [36, 37, 38, 39]:
			fight._clear_action()
			fight.actor = fight.sides[side][0]
			fight.victim = fight.sides[1 - side][0]
			fight.tactic = k
			var play = fight.playback
			play.report(fight, 15, 0x7c)
			play.report(fight, 120, 0xc6 + 2 * (k - 36) + side, 0, true)
			var term: String = party.spell(k).name
			var intro: String = fight.actor.title + "使用了" + term + "。"
			var hit: String = fight.victim.title + "中了" + term + "。"
			check(play.pages[1][1] == intro + "　" + hit, "control report " + term)
			check(play.pages[1][3] == intro.length() + 1, "prior row is not retyped")
			expect_one(intro, term, Ink.CONTROL)
			expect_one(hit, term, Ink.AFFLICTION)
			play.report(fight, 210, 0xaf, 0, false, k)
			expect_one(play.pages.back()[1], term, Ink.CONTROL)
			play.report(fight, 225, 0xa9)
			check(not marked_line(play.pages.back()[1]).marked, "miss never presented as a hit")


func check_pages():
	var base := "胜利　经验 +12345　金钱 +67890"
	for instant in [false, true]:
		field.fast_text = instant
		for extra in ["", "　升至 31 级", "　获得青龙甲", "　升至 31 级　获得孟德新书（辎重）"]:
			field.begin_combat(0)
			field.fight.ended = "win"
			field.fight.result = base + extra
			field.pages.clear()
			field.go("result", "", [], Callable())
			check(field.current.title == base, "first page keeps experience and money on separate rows")
			check(field.visible_letters() == (-1 if instant else 0), "reveal mode")
			ReadResults.read_all(field, key, check)
			check(not field.combat, "left final page")


func run():
	AudioServer.set_bus_mute(0, true)
	load_game()
	await process_frame
	party.reset()
	field.update_walk()
	ui.xuzhou()
	ui.change(ui.Mode.FIELD)
	terms = field.paint.terms
	for lang in ["hans", "hant"]:
		field.chinese.select(lang)
		check_names()
		check_control_reports()
		field.fast_text = true
		ui.open_pages("关羽：收好这封信。\n得到了青龙甲和兵符。")
		var expected: String = field.chinese.display("收好这封信。\n得到了青龙甲和兵符。")
		check(
			ui.words.text == expected and ui.words.visible_characters == expected.length(),
			"unmodified source"
		)
		check(ui.box._page.marked and ui.box._page.lines.size() == 2, "marked speaker dialogue")
		ui.open_pages("关羽：前方便是白马坡。")
		check(not ui.box._page.marked, "no color carried to next dialogue")
		ui.change(ui.Mode.FIELD)
	field.chinese.select("hans")
	check_pages()
	print("TERM INK ", checks, " checks, ", failed, " failures")
	app.queue_free()
	await process_frame
	quit(int(failed > 0))
