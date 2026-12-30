extends "res://tools/support/wu_journey.gd"
## 招降按实际战果、确认键和战后回调执行，收人不借用固定战剧情。可用 --shots 留存实拍。
const Former = preload("res://game/wu/returning_generals.gd")
const Enlist = preload("res://game/wu/enlistment.gd")
const Letters = preload("res://game/story/time_rift.gd")
const Results = preload("res://tools/support/result_pages.gd")
const Book = preload("res://game/state/enemy_book.gd")
var army
var fight
var captures := ""


func shot(tag: String):
	if not captures:
		return
	host.refresh()
	field.queue_redraw()
	for i in 3:
		await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(captures.path_join(tag + ".png")) == OK, tag)


func encounter_id(id: int, alone := true):
	var wanted := -1
	for trial in range(1, 2049):
		army.rng.seed = trial
		field._deploy_local(-1)
		if fight.sides[1][0].id == id and (not alone or not fight.sides[1][1].has("former_chapter")):
			wanted = trial
			break
	check(wanted > 0, "旧将出现 " + army.who(id))
	if wanted < 0:
		return
	army.rng.seed = wanted
	field.begin_combat(-1)
	check(fight.enemy_squad == null and fight.fixed == -1 and not fight.city_siege, "原版野战")
	check(fight.sides[1][0].id == id, "实际首将")
	for t in 150:
		if page() == "battle":
			break
		if page() == "battle_text":
			press()
		else:
			ui.advance(.5)


func win():
	for unit in fight.sides[1]:
		fight.set_hp(unit, 0)
	fight._check_defeat()
	field.settle()
	check(fight.ended == "win" and page() == "result", "正常战果")
	Results.read_all(field, press, check)
	check(page() == "confirm", "胜后招降")


func reply_seed(response: int) -> int:
	var test := RandomNumberGenerator.new()
	for seed_id in range(1, 4096):
		test.seed = seed_id
		var roll := test.randi()
		var alt := test.randi_range(0, 24) if (roll & 15) >= 6 and army.has_imperial_seal() else -1
		if Enlist.response(roll, alt) == response:
			return seed_id
	return 0


func results():
	place_world(Vector2i(287, 122), false, false)
	check(Enlist.price(army.officer(177), 6) == 90000, "司马懿九万金")
	for action in ["放走", "拒降", "拒付", "不足", "答应"]:
		encounter_id(177)
		if errors:
			return
		var foe: Dictionary = fight.sides[1][0]
		check(foe.iq == 250 and foe.strength == 205 and foe.speed == 210 and foe.hp == 9999, "司马懿基础属性")
		check(foe.enemyMagic == army.officer(177).enemyMagic and foe.sp == 310, "保留计策和谋略")
		if action == "放走":
			await shot("luoyang")
		win()
		if errors:
			return
		var old_gold: int = field.s.gold
		check("司马懿" in field.current.title, "询问的人名")
		if action == "放走":
			await shot("capture")
			press(KEY_X)
		elif action == "拒降":
			army.rng.seed = reply_seed(Enlist.Response.REFUSE)
			select("是")
			check("宁死不降" in drain(), "拒降")
		else:
			army.rng.seed = reply_seed(Enlist.Response.GOLD)
			select("是")
			check(page() == "confirm" and "90000" in field.current.title, "索金")
			if action == "不足":
				field.s.gold = 89999
				select("是")
				check("不足" in drain() and field.s.gold == 89999, "不足不扣金")
				field.s.gold = old_gold
			elif action == "拒付":
				select("否")
			else:
				await shot("price")
				select("是")
				await shot("pledge")
				check("加入了队伍" in drain(), "归队")
		check(not ui.busy(), "归还操作 " + action)
		check(field.s.gold == old_gold - (90000 if action == "答应" else 0), "只扣一次 " + action)
		check(field.s.members.has("177") == (action == "答应"), "入队时机")
		wu.enlist.after_battle(fight)
		check(not ui.busy(), "战果不可重复")
		if errors:
			return
	check(army.bag(177).is_empty() and army.loadout(177).is_empty(), "空装")
	var limit: int = army.maximum(177)
	check(army.member(177).hp == limit and limit == army.maximum(177, 60) and limit < 9999, "我方成长")
	check(army.maximum(177, 61) > limit, "下一级兵力")
	check(army.study_school(177) == 2 and army.skills(177) == army.skills(15), "智力 250 取庞统表")
	for k in [5, 20, 30, 32, 35, 48]:
		check(k in army.skills(177), "军师计策 " + str(k))
	check(33 not in army.skills(177) and 30 not in army.skills(177, true), "学习表与行军可用范围")
	for test in [[32, 41], [35, 47], [30, 48]]:
		check(test[0] not in army.skills(177, false, test[1] - 1), "等级未到")
		check(test[0] in army.skills(177, false, test[1]), "等级解锁")
	army.loadout(177).append(army.wear_row(army.MENGDE_BOOK, army.TREASURE))
	check(army.study_school(177) == 1 and army.skills(177) == army.skills(8), "装备达 255 切换到诸葛亮表")
	check(33 in army.skills(177) and 35 not in army.skills(177), "按装备智力调整")
	army.loadout(177).clear()
	check(army.study_school(177) == 2, "卸下后回到庞统表")
	check(Former.nearby(army, cell(), false).all(func(e): return e.id != 177), "不再出现")
	reload_here(3)
	field.s.advisor = 177
	field.open_commands()
	select("部将")
	field.current.pos = field.s.order.find(177)
	press()
	await shot("joined")
	field.close()
	place_world(Vector2i(280, 90), false, true)
	encounter_id(160)
	if errors:
		return
	check(ui.battlefield.deck.visible and ui.battlefield.kind == 3 and fight.terrain == 3, "赤壁甲板")
	check(not fight.field_fire and fight.near_water and not ui.battlefield.scenario, "无剧情火攻")
	await shot("deck")
	win()
	var gold: int = field.s.gold
	army.rng.seed = reply_seed(Enlist.Response.FREE)
	select("是")
	check("加入了队伍" in drain() and 160 in field.s.order, "船上招降")
	check(field.s.gold == gold and ui.campaign.ferry.canal.riding and cell() == Vector2i(280, 90), "船上续航")
	check(army.bag(160).is_empty() and army.loadout(160).is_empty(), "不带敌方行装")
	reload_here(4)
	place_world(Vector2i(321, 119), false, false)
	encounter_id(135)
	if errors:
		return
	win()
	army.rng.seed = reply_seed(Enlist.Response.FREE)
	select("是")
	check("编成所" in drain() and 135 in field.s.reserve and 135 not in field.s.order, "满员入编")
	reload_here(5)
	field.transfer_officer(160, false)
	var stock: Array = field.s.armory.duplicate(true)
	field.transfer_officer(135, true)
	check(army.bag(135).is_empty() and army.loadout(135).is_empty() and field.s.armory == stock, "首调不取装备")
	reload_here(6)


func multiple():
	place_world(Vector2i(287, 122), false, false)
	var seed_id := 0
	for trial in range(1, 2049):
		army.rng.seed = trial
		field._deploy_local(-1)
		if fight.sides[1][1].has("former_chapter"):
			seed_id = trial
			break
	check(seed_id > 0, "多将同场")
	army.rng.seed = seed_id
	field.begin_combat(-1)
	var names: Array = fight.sides[1].filter(func(u): return u.has("former_chapter")).map(func(u): return u.id)
	win()
	var old_gold: int = field.s.gold
	for i in names.size():
		check(page() == "confirm" and army.who(names[i]) in field.current.title, "按出场顺序逐个询问")
		if i == 0:
			select("否")
		else:
			army.rng.seed = reply_seed(Enlist.Response.FREE)
			select("是")
			drain()
	check(not ui.busy() and wu.enlist.waiting.is_empty(), "多名旧将流程完成")
	check(not Former.serving(army, names[0]) and Former.serving(army, names[1]) and field.s.gold == old_gold, "首将放行次将归队")
	for result in ["lose", "escape"]:
		fight.ended = result
		fight.patrol_area.erase("offered")
		wu.enlist.after_battle(fight)
		check(not ui.busy(), "败逃不招降")


func letters():
	var targets: Array = Letters.LETTERS.keys()
	check(targets.size() == 14, "书信名册")
	for flag in [false, true]:
		check(records.restore(1), "恢复通关档")
		field.s.flags.rift_letter = flag
		var count_before: int = _stock(88)
		for id in targets:
			var k := str(id)
			field.s.members[k] = {"hp": army.maximum(id), "bag": [[88, 2, false]], "wear": [[42, 1, true]]}
			if id in [234, 239]:
				field.s.order.append(id)
			else:
				field.s.reserve.append(id)
			if flag:
				field.s.flags["rift_join_%d" % id] = true
		field.s.advisor = 239
		check(records.write(9), "含书信武将的旧档")
		start_east()
		check(field.s.advisor == 0 and targets.all(func(id): return not field.s.members.has(str(id))), "清退随队和候补")
		check(not Letters.offer(ui.campaign, 56), "东征不再递信")
		check(_stock(88) == count_before + 28 and _stock(42) >= 14, "行装还给辎重")
		reload_here(8)
		check(_stock(88) == count_before + 28, "行装不重复归还")
		var prior: Dictionary = records.read(9)
		check(prior.state.order.has(239), "不改旧档")
		prior.state.flags.wu = Stage.START.duplicate(true)
		check(records.write_document(records.path(10), prior) and records.restore(10), "导入既有东征档")
		check(_stock(88) == count_before + 28 and not field.s.members.has("234") and 8 in field.s.order, "旧档放掉信武将")
		check(field.s.ally_book.has("239"), "保留图鉴")
		if errors:
			return


func _stock(id: int) -> int:
	var n := 0
	for row in field.s.armory:
		if row[0] == id:
			n += row[1]
	return n


func coverage():
	var pool := {}
	for team in army.db.battles + army.db.patrols:
		for id in team:
			if Former.eligible(id):
				pool[id] = true
	var sites := {}
	var names := {}
	for post in Former.sites(army.db):
		for id in post[1]:
			sites[id] = true
			names[army.who(id)] = id
			var foe := Former.officer(army, id, post[2], 8000)
			check(foe.hp >= 8000 and foe.hp <= 9999 and foe.gear.size() == 6, "后期装备兵力 " + str(id))
			check(army.item(foe.gear[0]).type == army.officer(id).weapon, "武器类别 " + str(id))
	check(pool == sites and sites.size() == 187 and names.size() == 173, "全表覆盖 " + str([sites.size(), names.size()]))
	var plain := [0, 0, 0]
	var seal := [0, 0, 0]
	for i in 16:
		plain[Enlist.response(i)] += 1
		for j in 25:
			seal[Enlist.response(i, j)] += 1
	check(plain == [3, 3, 10] and seal == [75, 195, 130], "招降分布")
	check(army.Deployment.office.capacity == 256, "编成所容量")
	for value in 256:
		var mentor := 0
		for id in Former.MENTORS:
			var raw: Dictionary = army.officer(id)
			if raw.iq <= value and (not mentor or raw.iq > army.officer(mentor).iq):
				mentor = id
		check(Former.school(army.db, value) == (army.officer(mentor).school if mentor else 0), "智力档 " + str(value))
	check(army.study_school(11) == 7 and army.study_school(7) == 9, "原版同智力武将仍用自己的表")
	check(not wu.active and not field.s.flags.has("wu"), "未领命")
	var old_side: int = field.s.order[0]
	place_world(Vector2i(287,122), false, false)
	for i in 80:
		field._deploy_local(-1)
		check(fight.sides[1].all(func(u): return u.id >= 251), "接诏前不出旧将")
	check(records.restore(1), "通关档")
	start_east()
	var leaders := 0
	var second := 0
	var calls := 16384
	var area := {"old_battle": Vector2i(287,122)}
	for n in calls:
		var sample: Array = Former.mix(army, area, [{"max_hp": 8000}, {}, {}, {}, {}], n)
		if sample[0].has("former_chapter"):
			leaders += 1
			if sample[1].has("former_chapter"):
				second += 1
			var ordinary := false
			var used := {}
			for u in sample:
				if not u.has("former_chapter"):
					ordinary = true
				else:
					check(not ordinary and not used.has(army.who(u.id)), "同场不得重名或混排")
					used[army.who(u.id)] = 1
	print("POOL ", sites.size(), " identities ", names.size(), " leaders ", leaders, " seconds ", second)
	check(leaders == 8192 and second in range(1750, 2350), "一代野战权重")
	if errors:
		return
	check(field.s.order.front() == old_side, "原队首")
	for id in names.values():
		if Former.serving(army, id):
			continue
		wu.enlist._accept(id, 0)
		drain()
		var key := str(id)
		check(field.s.members.has(key), "实际招将 " + str(id))
		check(army.bag(id).is_empty() and army.loadout(id).is_empty(), "空装 " + str(id))
		check(army.maximum(id, 99) >= army.maximum(id, 50), "成长 " + str(id))
		var school := Former.school(army.db, army.stats(id).iq)
		check(army.skills(id) == army.skills_for_school(school, false, field.s.level), "按智力学习")
	var n_crew: int = field.s.members.size()
	print("ALL JOINED ", n_crew, " reserve=", field.s.reserve.size())
	check(field.s.reserve.size() > 150 and n_crew == field.s.order.size() + field.s.reserve.size(), "超出旧上限")
	check(records.write(7) and records.restore(7), "大名册存读")
	check(field.s.members.size() == n_crew and field.s.members.has("171") and field.s.members.has("67"), "降将与书信身份独立")
	for post in Former.sites(army.db):
		check(Former.nearby(army, post[0], false).is_empty(), "收齐后恢复当地巡逻队")
	check(records.shared.collection(records, true).size() >= 201, "大图鉴")
	check(records.restore(1), "切回普通档")
	check(not wu.active and not field.s.members.has("177"), "不串档")


func run():
	AudioServer.set_bus_mute(0, true)
	for option in OS.get_cmdline_user_args():
		if option.begins_with("--output="):
			captures = option.trim_prefix("--output=")
			DirAccess.make_dir_recursive_absolute(captures)
	ready_game()
	army = field.army
	fight = field.fight
	coverage()
	if not errors:
		letters()
	if not errors and records.restore(1):
		start_east()
		await results()
	if not errors and records.restore(1):
		start_east()
		multiple()
	finish()
