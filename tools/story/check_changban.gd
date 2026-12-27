extends "res://tools/check_chapter_four.gd"
## 继承实际按键、走图、战斗和存档检查。与正序通关分开，覆盖逆序、撤退和旧档。
const Rescue = Four.Changban
const Party = Rescue.Party
const DefeatProbe = preload("res://tools/support/defeat_probe.gd")
var seen: Array[String] = []


func pages():
	approach()
	for i in 240:
		if ui.mode == ui.Mode.APPROACH:
			approach()
		if ui.mode != ui.Mode.TALK:
			return
		var line: String = ui.pages[ui.page]
		if seen.is_empty() or seen.back() != line:
			seen.append(line)
			check(ui.words.get_line_count() <= 3, "dialogue layout " + line)
			if line.begins_with("甘夫人：") or line.begins_with("糜夫人："):
				check(not ui.portrait.visible and not ui.box.portrait_frame.visible, "no borrowed portraits")
		key(KEY_Z)
		ui.advance(1. / 60.)
	check(false, "conversation ends")


func enter_xinye():
	if DefeatProbe.enabled():
		army.rng.seed = 20261224
	inject([2, 3, 7, 9, 11, 12], 22)
	f.s.chapter = 4
	f.s.flags.chapter_four = Step.YIELD
	f.s.flags.death_done = true
	f.s.flags.xu_left = true
	c.roster.sync_story()
	f.s.advisor = 1
	f.s.form = 3
	f.s.spent = 4
	f.s.tp = 35
	army.set_troops(11, 0)
	army.set_troops(3, 123)
	army.stash(20)
	army.equip_stock(11, 20)
	army.stash(19)
	army.equip_stock(3, 19)
	warp("3F", 7, 10)
	record(10)
	talk(6, 6)
	check(
		not ui.busy() and not app.people.by_role(256) and seen.any(func(t): return t.contains("伪造的")),
		"Xu Shu approaches and gives warning"
	)
	check(c.code == "3B" and f.s.order == [11] and army.standing(11), "injured Zhao can play")
	var child = app.people.by_role(Rescue.CHILD)
	check(child != null and Rescue.MI_AT.x > 20 and Rescue.MI_AT.y >= 20, "child in southeast clearing")
	var mi = app.people.at_cell(Vector2(Rescue.MI_AT) * 16 + Vector2(8, 8))
	check(
		mi != null and mi.id == Rescue.MI and Rescue.MI_AT == Rescue.WELL.CELL + Vector2i.DOWN,
		"Mi stands in front of well"
	)
	check(Vector2i(child.cell / 16) == Rescue.CHILD_AT, "Adou next to Mi")
	for map in [app.grid, app.visual_grid]:
		check(map.get_pixelv(Rescue.WELL.CELL) == Color8(Rescue.WELL.TILE, 12, 0), "visible solid well")
	verify_well()
	if child:
		var source := int(app.people.cast[60].sheet)
		check(int(app.people.book.sheets[source][0]) == 0x80, "FC2 village child")
		check(child.sheet.flat == app.people.frame_set(source).flat, "child uses the village sprite")
		check(not child.data.wander and app.people.cast[60].wander, "only the rescued child stays put")
	for id in [Rescue.CHILD, Rescue.MI, Rescue.GAN]:
		check(app.people.portrait(id) == null, "no portrait on rescue NPC")
	check(c.goal().contains("新野"), "initial goal")
	record(11)


func verify_well():
	var lib = app.map_library
	var images = lib.images
	var town = app.maps[app.by_code["3B"]]
	var village = app.maps[app.by_code["0F"]]
	var tiles = lib.tile_set(town, app.display_art)
	var well = Rescue.WELL
	for pair in [[tiles.atlas, "0F"], [tiles.painted, "tiles/0f.png"], [tiles.mask, village.layers]]:
		var original: Image = (images.tags("0F") if pair[1] == "0F" else images.image(pair[1])).get_region(
			well.SOURCE
		)
		var target: Image = pair[0]
		if target == tiles.mask:
			var ground: Image = images.image(town.layers)
			for y in 16:
				for x in 16:
					var part := original.get_pixel(x, y)
					part.g8 = ground.get_pixel(12 * 16 + x, 2 * 16 + y).g8
					check(part.g8 == 0x2f, "transparent well pixels use Xinye grass")
					original.set_pixel(x, y, part)
		if original.get_format() != target.get_format():
			original.convert(target.get_format())
		var dest := Rect2i(well.DEST, Vector2i(16, 16))
		check(target.get_region(dest).get_data() == original.get_data(), "original well " + pair[1])
	var ordinary = lib.tile_set(town, town)
	check(ordinary.atlas.get_data() == images.tags("3B").get_data(), "unmodified town atlas")
	check(ordinary.mask.get_data() == images.image(town.layers).get_data(), "unmodified town layers")
	check(images.image("grids/3b.png").get_pixelv(well.CELL).g8 < 8, "well only on Changban page")


func check_exits():
	for gate in [
		Vector2i(-1, 17),
		Vector2i(-1, 18),
		Vector2i(31, 17),
		Vector2i(31, 18),
		Vector2i(13, 29),
		Vector2i(14, 29),
		Vector2i(15, 29),
		Vector2i(16, 29)
	]:
		if failures:
			return
		go(gate.x, gate.y)
		check(c.code == "00" and not ui.busy() and cell() == Rescue.XINYE, "free exit " + str(gate))
		check(not f.s.flags.changban.gan and not f.s.flags.changban.child, "exit never rescues")
		if gate == Vector2i(-1, 17):
			go(240, 140, true)
			walk(Vector2i.RIGHT)
			check(not ui.busy(), "walking into the bridge cannot trigger dialogue")
			key(KEY_Z)
			pages()
			check(cell() == Vector2i(239, 140) and seen.any(func(t): return t.contains("投曹")), "rumor")
			check(c.before_step(Vector2i(241, 140), Vector2.RIGHT), "second bridge cell protected")
			pages()
			record(12)
			check(
				app.people.by_role(3) != null and app.people.by_role(3).face == Vector2.LEFT,
				"guard faces west after reload"
			)
			go(233, 140)
		else:
			walk(Vector2i.DOWN)
			walk(Vector2i.UP)
		check(c.code == "3B" and not ui.busy() and app.people.by_role(Rescue.CHILD) != null, "reentry")


func fail_fight(group: int, outcome: String):
	pages()
	check(ui.mode == ui.Mode.ENCOUNTER and ui.wipe.group == group, "encounter before " + outcome)
	if failures:
		return
	for i in 400:
		if f.combat and f.current.get("id", "") in ["battle", "battle_text"]:
			break
		ui.advance(1. / 60.)
	var b = f.fight
	var before := cell()
	var site: String = c.code
	var zhao = b.sides[0].filter(func(u): return u.id == Party.ZHAO).front()
	check(b.fixed == group and zhao != null, "actual encounter")
	var canvas = ui.battlefield
	check(
		canvas.kind == (canvas.PLAINS if group == Party.BRIDGE else canvas.CITY),
		"rescue panorama " + str(group)
	)
	check(not canvas.deck.visible and not b.city_siege, "rescue stays a land encounter " + str(group))
	b._roll_critical(zhao)
	check(zhao.crit == 5 and b.rules.critical[5] == 768, "tier five critical")
	if outcome == "lose" and DefeatProbe.enabled():
		check(DefeatProbe.play(f, ui, key), "defeat by enemy actions " + str(group))
		if failures:
			return
	elif outcome == "lose":
		b.set_hp(b.sides[1][0], 37)
		b.set_hp(b.sides[1][1], 0)
		for u in b.sides[0]:
			b.set_hp(u, 0)
		b._check_defeat()
		check(b.ended == "lose", "actual loss " + str(group))
		f.show_result()
	else:
		b.ended = outcome
		f.show_result()
	var remaining: Array = b.sides[1].map(func(u): return [u.max_hp, u.hp])
	if outcome == "escape":
		for tick in 300:
			if not f.combat:
				break
			ui.advance(1. / 60.)
	else:
		preload("res://tools/support/result_pages.gd").read_all(f, key, check)
	pages()
	var expected := [11]
	check(f.s.order == expected and army.standing(11) and not ui.busy(), "retry on site " + outcome)
	check(not f.s.flags.changban.crossed and c.actions.is_empty(), "no victory events on failure")
	check(
		c.code == site and cell() == before and app.pos == app.dest and not app.people.occupied(app.pos),
		"safe recovery " + str(group)
	)
	check(expected.all(func(id): return army.standing(id)), "active pair after loss")
	if outcome == "lose":
		record(13)
		check(
			c.code == site and cell() == before and f.s.order == expected and not ui.busy(),
			"save at recovery " + str(group)
		)
		check(f.s.flags.changban.remnants[str(group)] == remaining, "casualties survive reload")
	print("CHANGBAN RECOVERY ", group, " ", outcome, " ", site, " ", before, " ", f.s.order)


func wounded_victory(fallen: int):
	# 从桥西的复归档进入实战，只构造一人倒下的结算状态。
	go(240, 140, true)
	key(KEY_Z)
	pages()
	for i in 400:
		if f.combat and f.current.get("id", "") in ["battle", "battle_text"]:
			break
		ui.advance(1. / 60.)
	var b = f.fight
	check(b.fixed == Party.BRIDGE and b.sides[0].size() == 2, "pair vs Wen Ping")
	if failures:
		return
	for u in b.sides[0]:
		if u.id == fallen:
			b.set_hp(u, 0)
	for u in b.sides[1]:
		b.set_hp(u, 0)
	b._check_defeat()
	check(b.ended == "win", "one survivor is a victory")
	f.show_result()
	preload("res://tools/support/result_pages.gd").read_all(f, key, check)
	check(ui.mode == ui.Mode.APPROACH and c.walk_scene.active, "bridge sequence starts immediately")
	var frames := 0
	var captions: Array[String] = []
	var breaking := 0
	var first_crossed := -1
	var first_bank := -1
	var voice: int = app.sfx._turn
	var roar := 0
	var crack := 0
	while ui.mode == ui.Mode.APPROACH and frames < 700:
		while voice != app.sfx._turn:
			var player = app.sfx.players[voice]
			if player.stream == app.sfx.clip(0x2f) and ui.box.visible and "张翼德" in ui.words.text:
				roar += 1
			if player.stream == app.sfx.clip(0x32):
				check(c.walk_scene.shake, "bridge crack coincides with shake")
				crack += 1
			voice = (voice + 1) % app.sfx.VOICES
		if ui.box.visible and ui.words.text not in captions:
			captions.append(ui.words.text)
			check(not ui.box.arrow.visible and ui.words.get_line_count() <= 3, "timed caption has no prompt")
		if app.spots[1].x == 242 * 16 + 8 and first_bank < 0:
			first_bank = frames
		if f.s.flags.changban.crossed and first_crossed < 0:
			first_crossed = frames
			check(
				app.facing[1] == Vector2.LEFT and first_bank >= 0 and first_bank < first_crossed,
				"look back and break bridge only after both have crossed"
			)
		if c.walk_scene.shake:
			breaking += 1
		if fallen == 3 and frames % 5 == 0:
			key(KEY_Z)
			key(KEY_ESCAPE)
		ui.advance(1. / 60.)
		frames += 1
	check(
		frames == 496 and breaking == 18 and app.position.x == 0,
		"bridge duration, shake and reset " + str(frames)
	)
	check(roar == 2 and crack == 1, "one accented shout and one bridge collapse")
	check(
		captions.size() == 4 and "张翼德" in captions[1] and "拆" in captions[2],
		"bridge captions " + str(captions)
	)
	check(not ui.busy() and not ui.box.visible and c.actions.is_empty(), "free movement after bridge")
	check(not army.standing(fallen) and army.active().size() == 1, "keep casualties")
	check(army.marching() == [11, 3] and app.walk_count == 2, "escort wounded ally " + str(fallen))
	if failures:
		return
	check(
		cell() == Rescue.EAST_BANK and f.s.flags.changban.crossed and app.walk_count == 2,
		"escort both ashore"
	)
	record(13)
	check(
		cell() == Rescue.EAST_BANK and army.marching() == [11, 3] and not army.standing(fallen),
		"east bank save"
	)
	print("CHANGBAN WOUNDED ", fallen, " -> ", c.code, " ", cell(), " ", army.active(), " ", army.marching())
	go(247, 202)
	check(
		c.code == "38" and not ui.busy() and not app.people.by_role(2) and not army.standing(fallen),
		"escort to Jiangxia"
	)
	go(15, 23, true)
	record(13)
	check(
		army.marching() == [11, 3] and not army.standing(fallen) and app.walk_count == 2,
		"wait together by Liu Bei"
	)
	go(15, 23, true)
	key(KEY_Z)
	pages()
	check(not ui.busy() and f.current.get("id", "") != "confirm", "wounded escort reports without a choice")
	check(c.code == "38" and not Party.active(f.s) and f.s.advisor == 1, "actual reunion after injury")
	check(army.member(11).hp == 0 and army.member(3).hp == 123, "main troops restored after injury")


func flow():
	enter_xinye()
	check_exits()
	if failures:
		return
	go(Rescue.CHILD_AT.x, Rescue.CHILD_AT.y, true)
	key(KEY_Z)
	check(ui.mode == ui.Mode.TALK and "枯井" in ui.pages[0], "child starts dialogue before battle")
	fail_fight(Party.EAST, "lose")
	check(not f.s.flags.changban.child and app.people.by_role(Rescue.CHILD) != null, "Mi can retry")
	go(Rescue.MI_AT.x, Rescue.MI_AT.y, true)
	key(KEY_Z)
	battle(Party.EAST)
	check(not f.s.flags.changban.remnants.has("-3"), "no lingering battle after rescue")
	check(f.s.flags.changban.child and not f.s.flags.changban.gan, "child first")
	check(not app.people.by_role(Rescue.CHILD) and c.goal().contains("甘夫人"), "no second child")
	go(31, 18)
	go(240, 140, true)
	key(KEY_Z)
	no()
	check(not f.s.flags.changban.handed and not ui.busy(), "keep the child")
	key(KEY_Z)
	yes()
	check(f.s.flags.changban.handed and not f.s.flags.changban.gan, "Zhang escorts child")
	record(12)
	go(240, 140, true)
	key(KEY_Z)
	pages()
	check(seen.any(func(t): return t.contains("阿斗已送往江夏")), "repeat guard dialogue")
	go(233, 140)
	check(not app.people.by_role(Rescue.CHILD), "child stays away on return")
	go(8, 23, true)
	key(KEY_Z)
	check(ui.mode == ui.Mode.TALK and "甘夫人" in ui.pages[0], "Gan starts dialogue before battle")
	fail_fight(Party.WEST, "lose")
	check(
		f.s.flags.changban.child and f.s.flags.changban.handed and not f.s.flags.changban.gan,
		"handoff survives west loss"
	)
	go(8, 23, true)
	key(KEY_Z)
	battle(Party.WEST)
	check(c.goal().contains("张飞"), "bridge objective")
	go(14, 29)
	army.Deployment.appoint(army, 11)
	var spent: int = f.s.spent
	check(f.s.advisor == 11, "Zhao Yun appointed before meeting Zhang Fei")
	go(240, 140, true)
	record(14)
	key(KEY_Z)
	pages()
	check(
		f.s.order == [11, 3] and ui.mode == ui.Mode.ENCOUNTER and not app.people.by_role(3),
		"pair goes straight to battle"
	)
	check(f.s.advisor == 11 and f.s.spent == spent, "preserve Zhao and spent TP on joining")
	army.Deployment.appoint(army, 3)
	check(f.s.advisor == 11, "Zhang Fei cannot displace Zhao")
	fail_fight(Party.BRIDGE, "escape")
	check(
		app.grid.get_pixel(240, 140).r8 == 64 and app.people.by_role(3) != null and f.s.advisor == 11,
		"Zhang guards the intact bridge after retreat"
	)
	go(240, 140, true)
	key(KEY_Z)
	fail_fight(Party.BRIDGE, "lose")
	check(f.s.flags.changban.handed and f.s.flags.changban.gan, "rescues survive losses")
	record(14)
	for fallen in [11, 3]:
		wounded_victory(fallen)
		if failures:
			return
		check(
			f.records.restore(14) and app.people.by_role(3) and not f.s.flags.changban.crossed,
			"reload prior to injured outcome"
		)
	go(240, 140, true)
	key(KEY_Z)
	battle(Party.BRIDGE)
	if failures:
		return
	check(
		f.s.order == [11, 3] and not ui.busy() and f.s.flags.changban.crossed, "free together after the film"
	)
	check(cell() == Vector2i(243, 140) and int(app.spots[1].x / 16) == 242, "both feet clear")
	walk(Vector2i.RIGHT)
	check(cell() == Vector2i(244, 140), "manual movement on the east bank")
	record(15)
	for grid in [app.grid, app.visual_grid]:
		for x in [240, 241]:
			check(grid.get_pixel(x, 140).g8 == 10, "water persists after reload")
	check(f.s.order == [11, 3] and c.goal().contains("江夏"), "no Liu Bei at bridge")
	go(247, 202)
	check(c.code == "38" and Party.active(f.s) and not ui.busy(), "can explore Jiangxia")
	check(
		not app.people.by_role(2) and not f.s.flags.changban.has("hanjin"), "no separate Guan Yu at the gates"
	)
	go(16, 23)
	check(
		cell() == Vector2i(16, 23) and not ui.busy() and Party.active(f.s), "east of Liu Bei stays walkable"
	)
	go(13, 25)
	record(15)
	check(
		app.people.by_role(1) != null and app.people.by_role(Rescue.CHILD) != null,
		"family waits after loading"
	)
	go(15, 29)
	check(c.code == "00" and Party.active(f.s), "leave town")
	walk(Vector2i.DOWN)
	walk(Vector2i.UP)
	check(c.code == "38" and Party.active(f.s), "return to town")
	go(15, 23, true)
	seen.clear()
	key(KEY_Z)
	pages()
	check(not ui.busy() and f.current.get("id", "") != "confirm", "rejoin without a choice")
	check(
		seen.size() >= 2 and seen[0].contains("平安到了就好") and seen[1].contains("云未能救出糜夫人"),
		"Zhao answers Liu Bei immediately"
	)
	check(c.code == "38" and not Party.active(f.s), "reunion inside town")
	check(seen.any(func(t): return t.contains("亲兵送来了阿斗")), "early handoff remembered")
	check(not seen.any(func(t): return t.contains("往地下一掷")), "no duplicate handoff")
	check(f.s.advisor == 1 and f.s.form == 3 and f.s.spent == 4, "advisor, form and TP")
	check(army.member(11).hp == 0 and army.member(3).hp == 123, "original HP including KO")
	check(army.worn(11, 0) == 20 and army.worn(3, 0) == 19, "weapons preserved")
	check(not f.fight.forced_critical(11, 0) and not f.s.flags.has("done_26"), "no temporary effects")
	record(9)
	go(14, 14)
	talk(10, 4)
	no()
	yes()
	check(c.step == Step.SEEK, "original refusal and acceptance")


func defeat_flow():
	if failures:
		return
	# 旧档直接处在刘琦让印之前，没有长坂标记，不能倒推、强行拆队。
	inject([2, 3, 8, 9, 11, 12], 22)
	f.s.chapter = 4
	f.s.flags.chapter_four = Step.YIELD
	f.s.flags.military_back = true
	warp("00", 247, 201)
	record(8)
	walk(Vector2i.DOWN)
	check(c.code == "38" and not ui.busy() and 1 in f.s.order, "legacy arrival")
	go(14, 14)
	talk(10, 4)
	yes()
	check(c.step == Step.SEEK and not Party.active(f.s), "legacy offer")
	check(f.records.restore(12) and Party.active(f.s) and f.s.flags.changban.handed, "resume early handoff")
	check(
		f.records.restore(8) and not Party.active(f.s) and not f.fight.forced_critical(11, 0),
		"load older slot clears boost"
	)
	print("CHANGBAN reverse, exits, retry, saves and legacy checks = ", checks)
