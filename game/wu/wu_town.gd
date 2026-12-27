extends "res://game/wu/wu_stages.gd".Part
## 城镇保留原地图与通行格。仅本卷有戏份的居民入场，不执行主线房门、宝箱或战后脚本。
const Stage = preload("res://game/wu/wu_stages.gd")
const Exit = preload("res://game/world/story_exit.gd")
# 只让玩家在南郡、东村当面识破的伏兵撤走。夷陵追入火阵，战后直接还给玩家操作。
const AMBUSH_EXITS := {
	"02": [[271, Vector2i(16, 0), "U"], [269, Vector2i(17, 0), "U"], [272, Vector2i(17, 0), "U"]],
	"ST": [[157, Vector2i(47, 7), "R"], [272, Vector2i(47, 7), "R"], [271, Vector2i(47, 7), "R"]],
}
const BRIDGE := Vector2i(22, 8)
const POND := Vector2i(30, 29)
const AFTER := {
	262: "吴兵把我们都赶出了南街。幸亏你们冲破火阵，没让火烧到民房。",
	265: "出南门往东，沿山绕到南郡。见到白衣人，先看看他的手。",
	263: "哪有不败的将军？能把弟兄们带回来，我就服他。",
	268: "出南门，折往西北，去樊城渡。过了江，向北便是江夏。",
	273: "白衣客临走还把灯油添满了。他若不想叫人发现，何必点这盏灯？",
	270: "江夏有人瞧见那艘寿字船了。劳烦将军告诉孩儿，娘等着他回来。",
	214: "出南门往西南走。到江夏渡上船，我送诸位去赤壁。",
	215: "寿字船吃水深，追得上。出南门往西南找渡口。",
	216: "席上多摆的那一双筷子，是鲁大夫留给孙伯符的。",
	217: "公瑾念旧。若是见了寿字船，千万叫他看看船板上的字。",
	210: "周将军进殿去了，还嘱咐我莫忘了给受伤的人送药。",
	211: "老船家说，等把当年的事讲完，就带儿子回南郡去。",
	213: "鲁大夫在北桥西头。过桥入殿，便能见到孙权。",
	232: "伯符，我替你守了这么多年的江东，竟也替凶手守了这么多年。",
	233: "回洛阳的船就泊在柴桑渡。出殿过桥，穿过南门，往西北走便是。",
	234: "当年替人顶罪的几家，我已遣人一一去寻。",
	235: "兵符已经交了。将军，出殿过桥，去城里看看吧。"
}
const WET := {
	209: "雨下得好急！方才那位老先生往池东去了。",
	210: "我刚给娘送了水。先生就在池塘东岸，等你去看水里的影子。",
	212: "灯早灭了，影子却还在。瞧，池东又站着一个！",
	213: "自从孙将军那一日，我再没见过这么大的雨。"
}
var visited := {}
var rain
var wet_time := 0.


func needs_east() -> bool:
	return progress.stage == Stage.CHAISANG and progress.victory and not Stage.passed_east(progress)


func hint() -> String:
	if wu.between:
		return "雨中寻人　·　循池岸向东"
	if progress.stage == Stage.MARKET:
		return "出南门去柴桑渡回洛阳" if progress.rain else "南门乘船回朝　·　西市" + ("赴约" if progress.clues == 3 else "访雨")
	if needs_east():
		return "出南门往柴桑东村"
	match progress.stage:
		Stage.YILING:
			return "出南门往南郡" if progress.victory else "去城东江岸救人"
		Stage.NANJUN:
			return "出南门往樊城渡" if progress.victory else "衙前询问白衣客"
		Stage.JIANGXIA:
			return "出南门去江夏渡"
		Stage.CHAISANG:
			return "过北桥入殿"
		Stage.PALACE:
			return "出殿往南门　·　柴桑渡回朝" if progress.victory else "进殿向孙权问责"
	return ""


func present(p: Dictionary) -> bool:
	if p.get("after", false):
		return progress.victory and not needs_east()
	# 战败撤走的陆逊、白衣客也不能在读档或折返时占住原格。
	return not (progress.victory and p.actor in [266, 269, 209, 231])


func can_resume(cell: Vector2i) -> bool:
	var flag: int = host.tile_flag(cell)
	if flag < 0:
		return false
	if progress.stage == Stage.CHIBI:
		return flag == 10 and cell == Vector2i(wu.chapter.entry[0], wu.chapter.entry[1])
	if flag >= 8 or (progress.stage == Stage.PALACE and cell == Vector2i(7, 5)):
		return false
	var origin: Array = host.maps[host.index].origin
	if host.doors.has(cell + Vector2i(origin[0], origin[1])):
		return false
	for p in wu.chapter.points:
		if present(p) and cell == Vector2i(p.xy[0], p.xy[1]):
			return false
	return true


func populate():
	host.people.clear_residents()
	for p in wu.chapter.points:
		var who: String = p.who
		var cell := Vector2i(p.xy[0], p.xy[1])
		if not present(p):
			continue
		if progress.stage == Stage.MARKET and p.actor == 211:
			if progress.clues != 3:
				who = "补网人"
			elif wu.between:
				cell = POND
		person(p.actor, cell, who)


func person(slot: int, cell: Vector2i, who: String, costume := ""):
	var outfit := {}
	if who == "白衣客":
		outfit = cast.merchant(host.people)
	elif who in cast.names:
		outfit = cast.sheet(cast.names[who] if costume.is_empty() else costume)
	return host.people.spawn(
		host,
		slot,
		wu.center(cell),
		{"name": who, "wander": false, "counter": false, "resting": false},
		outfit
	)


func ambushers(wave: String) -> Array:
	var group := []
	for route in AMBUSH_EXITS.get(wave, []):
		var actor = host.people.by_slot(route[0])
		if actor and not actor.offstage:
			group.append([route, Vector2i(actor.cell / 16.), actor.data.name, actor.face])
	return group


func withdraw(group: Array):
	# 结算会重新布置本城居民。按开战时的真实位置还原伏兵，不能用固定左右格盖住玩家。
	const SPEED := 4
	const STRIDE := 16 / SPEED
	const GAP := STRIDE + STRIDE / 2
	var walk = ui.campaign.walk_scene
	walk.start()
	var actors := {}
	for item in group:
		var slot: int = item[0][0]
		var resident = person(slot, item[1], item[2])
		resident.face = item[3]
		actors[slot] = resident
	var occupied := {}
	var wait := 12
	for item in group:
		var route: Array = item[0]
		var cell: Vector2i = item[1]
		var actor = actors[route[0]]
		var steps := Exit.plan(host, actor, route[1], route[2])
		# 到镜头外就退场。村东巷口及南郡北门的路线会合流，跟随者留出一格半。
		var path := [cell]
		for letter in steps:
			cell += Exit.DELTA[letter]
			wait = maxi(wait, occupied.get(cell, -GAP) + GAP - path.size() * STRIDE)
			path.append(cell)
			if Exit.outside(host, cell):
				break
		if path.size() == 1:
			host.people.remove_actor(actor)
			continue
		for i in path.size():
			occupied[path[i]] = wait + i * STRIDE
		walk.depart(actor, steps.left(path.size() - 1), wait, SPEED, 1)
		wait += 4
	walk.active = not walk.paths.is_empty()
	if walk.active:
		ui.change(ui.Mode.APPROACH)
	host.refresh()


func begin_confession():
	# 胜利节点已写入，孙权只在临终对白期间留在殿上。
	var cell := Vector2i(wu.chapter.gate[0], wu.chapter.gate[1])
	person(231, cell, "孙权").face = -host.facing[0]


func end_confession():
	# 直接跳过整段对白也要撤下孙权。
	var actor = host.people.by_slot(231)
	if actor:
		host.people.remove_actor(actor)
		host.refresh()


func reveal_ambush():
	var origin := Vector2i(wu.chapter.gate[0], wu.chapter.gate[1])
	var lead = host.people.at_cell(wu.center(origin))
	var shiting: bool = progress.stage == Stage.SHITING
	if lead and not shiting:
		var d: Vector2 = lead.face
		host.people.remove_actor(lead)
		person(269, origin, "吕蒙").face = d
	# 南郡、石亭复用两个临时站位。分行显示伏兵台词时，不能把同一队叫出来两次。
	var officers := ["陆逊", "甘宁"] if shiting else ["韩当", "丁奉"]
	for side in [-1, 1]:
		var slot := 271 if side < 0 else 272
		if host.people.by_slot(slot):
			continue
		_place_flank(origin, side, slot, officers[0 if side < 0 else 1])
	host.refresh()


func _place_flank(origin: Vector2i, side: int, slot: int, who: String):
	# 村道和衙前都要避开同伴、居民、房门和不可通行格。
	for distance in range(1, 6):
		for row in [0, -1, 1, -2, 2]:
			var cell := origin + Vector2i(side * distance, row)
			var point: Vector2 = wu.center(cell)
			if point in host.spots or host.people.occupied(point) or not can_resume(cell):
				continue
			person(slot, cell, who).face = Vector2(-side, 0)
			return


func step(point: Vector2, cell: Vector2i, d: Vector2, flag: int, link: Array):
	if host.people.occupied(point):
		return
	if progress.stage in [Stage.CHAISANG, Stage.MARKET] and cell == BRIDGE:
		if not host.first_contact(d):
			return
		if wu.between or needs_east():
			host.sfx.play(host.sfx.WALL)
		elif progress.stage == Stage.MARKET:
			wu.enter(Stage.PALACE, true)
		elif progress.victory:
			wu.enter(Stage.PALACE)
		return
	if flag == 9 or flag < 0:
		if not host.first_contact(d):
			return
		if progress.stage == Stage.PALACE and cell.y >= host.grid.get_height():
			if progress.victory:
				return_market()
			else:
				wu.enter(Stage.CHAISANG, true, [22, 9, 0, 1])
		elif needs_east() and cell.y >= host.grid.get_height() - 1:
			wu.road.open("dongcun")
		elif progress.stage == Stage.MARKET and cell.y >= host.grid.get_height() - 1 and not wu.between:
			wu.road.open("homeward")
		elif progress.victory and progress.stage in [1, 2, 3] and cell.y >= host.grid.get_height() - 1:
			wu.road.open(["nanjun", "fan", "chibi"][progress.stage - 1])
		else:
			wu.menu.camp()
		return
	var throne: bool = progress.stage == Stage.PALACE and cell == Vector2i(7, 5)
	host.try_step(point, d, not throne and wu.can_walk(flag, link))


func talk(id: int):
	var p: Dictionary
	for point in wu.chapter.points:
		if point.actor == id:
			p = point
			break
	if p.is_empty():
		host.people.finish()
		return
	var again: bool = visited.has(id)
	visited[id] = true
	if progress.stage == Stage.MARKET:
		market(p, again)
		return
	if progress.victory:
		if needs_east():
			wu.speak([[p.who, p.east]])
			return
		if p.get("after", false):
			wu.speak([[p.who, p.again if again else p.line]])
		else:
			wu.speak([[p.who, AFTER.get(id, p.again)]])
		return
	var boss: bool = p.xy == wu.chapter.gate
	var rows := []
	if not again and id == wu.chapter.get("intro_actor", -1):
		rows.append_array(wu.chapter.intro)
	rows.append([p.who, p.again if again else p.line])
	wu.speak(rows, wu.challenge if boss else Callable())


func return_market():
	wu.enter(Stage.MARKET, false, [22, 9, 0, 1])


func market(p: Dictionary, again: bool):
	var id: int = p.actor
	if wu.between:
		if id == 211:
			wu.quote(
				"于吉｜将军且看池里。这碗水，可还端得稳？",
				func(): wu.ask("迎战雨中五影？", wu.accept_battle, func(): wu.quote("于吉｜老道在此相候。"))
			)
		else:
			wu.speak([[p.who, WET[id]]])
		return
	if id == 211:
		if progress.clues != 3:
			var clue := "东市有个人，提着半碗水到处找人。" if not (progress.clues & 1) else "北街掌灯的一个劲儿数影子，你去问问。"
			wu.speak([["补网人", clue]])
		elif progress.rain:
			wu.speak([["于吉", "将军还要再数一回影子么？这两阵之间，仍旧不得休整。"]], wu.challenge)
		else:
			wu.speak(wu.chapter.intro, wu.challenge)
		return
	if id == 213 and again:
		wu.quote("老军｜昔日沿江各处战场，我还认得路。将军想去看看么？", func(): wu.ask("随老军重访旧战场？", wu.menu.revisit))
		return
	if id == 210 and progress.rain:
		wu.quote("送水人｜先生走了。碗里还有水哩。")
		return
	var bit: int = {210: 1, 212: 2}.get(id, 0)
	var learned: bool = (progress.clues & bit) != 0
	wu.speak(
		[[p.who, p.again if again or learned else p.line]],
		func():
			if bit and not learned:
				progress.clues |= bit
				if progress.clues == 3:
					populate()
					host.refresh()
				wu.save_checkpoint()
	)


func begin_rain():
	populate()
	host.form_up(host.facing[0])
	host.refresh()
	if not rain:
		rain = preload("res://game/battle/battle_rain.gd").new()
		ui.screen.add_child(rain)
		ui.screen.move_child(rain, ui.box.get_index())
	wet_time = 0.
	wu.speak(wu.chapter.interlude)


func update_rain(dt: float):
	if not rain:
		return
	if not wu.between or ui.mode not in [ui.Mode.FIELD, ui.Mode.TALK]:
		rain.hide()
		return
	wet_time += dt
	rain.extent = maxf(640., ui.get_viewport().get_visible_rect().size.x / ui.screen.scale.x / 2.)
	rain.advance(wet_time, smoothstep(0., 1.1, wet_time) * .64)
