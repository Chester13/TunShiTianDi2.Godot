extends "res://game/wu/wu_stages.gd".Part
## 柴桑东村复用 26 号村落。军令由斥候带走，线索跟随这份东征记录，不占主线背包。
const Stage = preload("res://game/wu/wu_stages.gd")
const Paths = preload("res://game/world/story_exit.gd")
const WELL := Vector2i(29, 5)
const CARTER := 156
const ZHOU := 157
const SCOUT := 158
var script_data: Dictionary:
	get:
		return cast.village
var returning: bool:
	get:
		return progress.road == "east_back"
var intercepted: bool:
	get:
		return progress.road == "east_guard"


func reset():
	progress.intel = Stage.Intel.NONE
	progress.oath = false


func populate():
	host.people.clear_residents()
	for p in script_data.points:
		if p.actor == ZHOU and (returning or intercepted):
			continue
		if p.actor == SCOUT and Stage.warned(progress):
			continue
		if p.actor == ZHOU and progress.oath:
			wu.town.person(ZHOU, meeting(), p.who).face = Vector2.LEFT
		else:
			var costume := "fang_bound" if p.actor == ZHOU else ""
			wu.town.person(p.actor, Vector2i(p.xy[0], p.xy[1]), p.who, costume)
	if intercepted:
		var guard: Dictionary = wu.chapter.points.front()
		wu.town.person(guard.actor, meeting(), guard.who).face = Vector2.RIGHT


func meeting() -> Vector2i:
	return Vector2i(wu.chapter.gate[0], wu.chapter.gate[1])


func cut_hair():
	var actor = host.people.by_slot(ZHOU)
	if actor:
		actor.sheet = cast.sheet("fang")
		host.refresh()


func hint() -> String:
	if returning:
		return "西出村口　·　回柴桑"
	if intercepted:
		return "村西口　·　救粮车"
	var next := "村东见周鲂" if progress.oath else "井旁见周鲂"
	match progress.intel:
		Stage.Intel.TIP:
			return next + "　·　可查井沿"
		Stage.Intel.ORDER:
			return next + "　·　可送军令"
	return next + ("　·　空车诱敌" if progress.oath and Stage.warned(progress) else "")


func _move(slot: int):
	# 只让斥候出村。周鲂从井边走到青瓦屋前，走到以后仍能交谈。
	var walk = ui.campaign.walk_scene
	host.people.finish()
	walk.start()
	if slot == ZHOU:
		var actor = host.people.by_slot(slot)
		if actor:
			var steps := Paths.to_cell(host, actor, meeting())
			if not steps.is_empty():
				actor.home = wu.center(meeting())
				walk.add_person(actor, steps)
	else:
		walk.passage(host, [[slot, Vector2i(47, 7), "R"]])
	if walk.paths.is_empty():
		walk.active = false
		populate()
	else:
		ui.change(ui.Mode.APPROACH)
	host.refresh()
	wu.save_checkpoint()


func talk(id: int):
	if (id == ZHOU and progress.oath) or (intercepted and id == wu.chapter.intro_actor):
		wu.town.talk(id)
		return
	for p in script_data.points:
		if p.actor != id:
			continue
		if returning:
			wu.speak([[p.who, p.home]])
		elif intercepted:
			wu.speak([[p.who, p.urgent]])
		elif id == ZHOU:
			wu.speak(script_data.oath + [script_data.depart[progress.intel]], _swear)
		elif id == CARTER:
			_carter(p)
		elif id == SCOUT:
			_scout(p)
		elif id == 159 and progress.oath:
			wu.quote("村妇｜周太守往村东青瓦屋去了。屋后藏着好些人呢！")
		else:
			wu.speak([[p.who, p.again if wu.town.visited.has(id) else p.line]])
		wu.town.visited[id] = true
		return
	host.people.finish()


func _swear():
	progress.oath = true
	cut_hair()
	_move(ZHOU)
	wu.town.visited.erase(ZHOU)


func _carter(p: Dictionary):
	match progress.intel:
		Stage.Intel.NONE:
			wu.speak(
				script_data.tip,
				func():
					progress.intel = Stage.Intel.TIP
					wu.save_checkpoint()
			)
		Stage.Intel.TIP:
			wu.speak([[p.who, p.again]])
		Stage.Intel.ORDER:
			wu.quote("老车夫｜把木牍送给村东头那位军爷，别叫车队进了死胡同！")
		Stage.Intel.SENT:
			wu.quote("老车夫｜方才一个年轻军爷从这儿跑过去，一转眼就翻过了山梁。")


# 面向原图井口按确认。听过车夫的话才知道该揭哪块石片。
func investigate() -> bool:
	if returning or intercepted or Vector2i((host.pos + host.facing[0] * 16.) / 16.) != WELL:
		return false
	match progress.intel:
		Stage.Intel.NONE:
			wu.quote("旁白｜井边尽是车辙。西头赶车的老人正往这儿张望。")
		Stage.Intel.TIP:
			wu.speak(
				script_data.find,
				func():
					progress.intel = Stage.Intel.ORDER
					wu.save_checkpoint()
			)
		_:
			wu.quote("旁白｜石片下已经空了。")
	return true


func _scout(p: Dictionary):
	if progress.intel != Stage.Intel.ORDER:
		wu.speak([[p.who, p.again if wu.town.visited.has(SCOUT) else p.line]])
		return
	wu.speak(
		script_data.scout, func(): wu.ask("交出「夹石军令」？", _dispatch, func(): wu.quote("斥候｜小人就在这儿。趁车队还没停下，随时能走。"))
	)


func _dispatch():
	wu.speak(
		script_data.sent,
		func():
			progress.intel = Stage.Intel.SENT
			_move(SCOUT)
	)


func exit_village(cell: Vector2i):
	if cell.x == 15 and not intercepted:
		if returning:
			wu.road.open("huichai")
		else:
			wu.road.open("dongcun", [360, 222, 0, 1])
	else:
		host.sfx.play(host.sfx.WALL)


func enter_village(back := false):
	wu.road.open("east_back" if back else "east_in")


func resume(stage: int, won: bool, cell: Array):
	# 战果页关掉或从该页重新读档，都留在同一座村子、原来站立的格子。
	if stage == Stage.SHITING and not won:
		wu.road.open("east_in", cell)
	elif (stage == Stage.SHITING and not Stage.warned(progress)) or (stage == Stage.JIASHI and not won):
		wu.road.open("east_guard", cell)
	else:
		wu.road.open("east_back", cell)
