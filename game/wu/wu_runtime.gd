extends RefCounted
## 灭吴只在独立的 MapBrowser 内行走。原界面的地图、引擎随机序列、剧情栈和未保存队伍都留在原处。
const Stage = preload("res://game/wu/wu_stages.gd")
const Cast = preload("res://game/wu/wu_cast.gd")
const Archive = preload("res://game/wu/wu_archive.gd")
const Army = preload("res://game/state/army.gd")
const Battle = preload("res://game/battle/battle.gd")
# 夷陵、南郡和行宫使用城池背景。只有江夏、柴桑的城门战计算城防。
const SCENERY := {"01": 5, "02": 5, "04": 8, "ST": 0, "JS": 0, "06": 5, "07A": 0, "07B": 3}
const FRIENDS := {"刘备": 1, "诸葛亮": 8, "关羽": 2}
var ui
var host
var field
var parent_ui
var session
var active: bool:
	get:
		return parent_ui != null
var archive := Archive.new()
var cast := Cast.new()
var menu := preload("res://game/wu/wu_menu.gd").new()
var road := preload("res://game/wu/wu_march.gd").new()
var shiting := preload("res://game/wu/wu_shiting.gd").new()
var voyage := preload("res://game/wu/wu_voyage.gd").new()
var town := preload("res://game/wu/wu_town.gd").new()
var progress: Dictionary:
	get:
		return archive.progress
var chapter: Dictionary:
	get:
		return cast.chapters[progress.stage - 1]
var encounter_text: Dictionary:
	get:
		if progress.stage == Stage.SHITING and Stage.warned(progress):
			return chapter.counter
		return chapter
var between := false
var wave := ""
var _speakers := []
var knocks_left := 0
var _knock_wait := 0.
var _after := Callable()
var _visible_layers := []
var _process_mode := 0
var _loaded_state := {}
var _saved_party := {}
var _loaded_party := {}
var speaking: bool:
	get:
		return not _speakers.is_empty()


func setup(front):
	ui = front
	host = ui.host
	field = ui.field
	if not active:
		archive.setup(field)
	for part in [menu, shiting, road, town, voyage]:
		part.ui = front


# 唯一入口是玩家确认读取成功的普通存档。原结局、返回现场、测试还原都不触发。
func from_slot(slot: int):
	if active or is_instance_valid(session):
		return
	_loaded_state = {}
	if not Archive.complete(field.s):
		return
	var saved: Dictionary = archive.records.read(slot)
	if not Archive.complete(saved.get("state", {})):
		return
	archive.bind(slot, saved)
	_audience()
	_loaded_state = field.s
	_saved_party = _formation(saved.state)
	_loaded_party = _formation(field.s)
	cast.prepare()
	_report(_saved_party)


func _formation(s: Dictionary) -> Dictionary:
	return {"order": s.order.duplicate(), "advisor": s.advisor, "form": s.form}


func _report(original: Dictionary):
	if progress.party.is_empty():
		speak(cast.opening, _propose.bind(original))
	else:
		speak([["刘备", _last_report()]], _propose.bind(original))


func _last_report() -> String:
	if progress.road == "homeward":
		return "船还在柴桑渡等着。丞相，早日回洛阳吧。"
	var settled: bool = progress.rain if progress.stage == Stage.MARKET else progress.victory
	var reached_bridge: bool = progress.stage == Stage.CHAISANG and settled and Stage.passed_east(progress)
	if reached_bridge or progress.road in ["east_back", "huichai"]:
		return cast.reports[Stage.JIASHI - 1][1]
	if progress.stage == Stage.SHITING:
		if not progress.oath:
			return "周鲂在东村候着。去见一见他，听听他怎么说。"
		if Stage.warned(progress):
			return cast.reports[Stage.JIASHI - 1][1] if settled else "前军已往夹石。芦苇装上车，就去村东会会周鲂。"
		if not settled and progress.intel == Stage.Intel.ORDER:
			return "夹石的军令还在你手里。要不要遣人送信，丞相斟酌吧。"
	return cast.reports[progress.stage - 1][int(settled)]


func _propose(original: Dictionary):
	var question := "即刻出征，平定东吴？"
	if not progress.party.is_empty():
		question = (
			"回访柴桑吗？"
			if progress.stage == Stage.MARKET or (progress.stage == Stage.PALACE and progress.victory)
			else "继续东征吗？"
		)
	ask(question, _unroll.bind(original), func(): speak([["刘备", "待你准备妥当，再来找殿东的军士传令。"]]))


# 只在已绑定的通关档开放传令。刘备自己的结局重播和未通关的普通对白保持原样。
func messenger(slot: int) -> bool:
	if slot != 479 or ui.campaign.code != "9A" or active or is_instance_valid(session):
		return false
	if not is_same(_loaded_state, field.s) or not Archive.complete(field.s):
		return false
	# 旧通关档可能因留守判定暂时隐藏姜维。若玩家重新排过队，就采用新的编成。
	_report(_saved_party if _formation(field.s) == _loaded_party else _formation(field.s))
	return true


# 结局的 9A 殿、(7,6) 朝北。别处留下的旧档也要能正常出殿、出城。
func _audience():
	# 同在洛阳殿内的旧记录也可能从其他城池转入。按原结局重建两级回程点。
	ui.campaign.ferry.sailing = false
	host.bgm.finale = false
	host.bgm.set_aboard(false)
	host.history.clear()
	host.append_world_return("8C")
	host.history.append([host.by_code["8C"], center(Vector2i(23, 9)), Vector2.DOWN])
	if host.index != host.by_code["9A"]:
		host.open_map(host.by_code["9A"], true)
	host.pos = center(Vector2i(7, 6))
	host.form_up(Vector2.UP, true)
	host.refresh()


# 回朝后在主线重新存档时，把这支队伍的独立进度一并带过去。
func saved_to(slot: int) -> bool:
	if active or not is_same(_loaded_state, field.s) or not Archive.complete(field.s):
		return true
	var saved: Dictionary = archive.records.read(slot)
	if not Archive.complete(saved.get("state", {})):
		return false
	var previous := progress
	archive.bind(slot, saved)
	if previous.party.is_empty():
		return true
	archive.progress = previous
	return archive.save()


func _unroll(original := {}):
	if active or is_instance_valid(session) or not is_same(_loaded_state, field.s):
		return
	var resume: bool = not progress.party.is_empty()
	var record: Dictionary = progress.party if resume else archive.records.snapshot().duplicate(true)
	var removed := []
	if not resume:
		var s: Dictionary = record.state
		# 读档迁移可能把留守的姜维移回编成所。只在东征队中还原存档队列，装备仍用迁移后的数据。
		var pool: Array = s.order + s.reserve
		if (
			original.order.size() <= Army.Deployment.limit(s)
			and original.order.all(func(k): return k in pool)
		):
			s.order = original.order.duplicate()
			s.reserve = pool.filter(func(k): return k not in s.order)
			s.form = original.form
			s.advisor = original.advisor
		for id in s.order.duplicate():
			if id in Archive.GUESTS or id == Army.LADY:
				removed.append(field.army.who(id))
				s.order.erase(id)
				s.reserve.append(id)
		if s.order.is_empty() and menu.available(s).is_empty():
			speak([["刘备", "眼下无人领兵。待调齐部将，再来复命。"]])
			return
		if s.order.is_empty():
			var id: int = menu.available(s).front()
			s.reserve.erase(id)
			s.order.append(id)
	session = load("res://game/maps.tscn").instantiate()
	session.home_enabled = true
	session.map_library = host.MapLibrary.new(session.game_data, host.map_library)
	session.get_node("Music").settings_path = ""
	var other = session.front.wu
	other.parent_ui = ui
	other.archive = archive
	other.cast = cast
	ui.refresh_touch()
	_process_mode = host.process_mode
	host.process_mode = Node.PROCESS_MODE_DISABLED
	_visible_layers.clear()
	for layer in [host, ui, host.overlay, field.crt]:
		if layer.visible:
			_visible_layers.append(layer)
			layer.hide()
	host.bgm.stop()
	host.get_parent().add_child(session)
	other.start(record, resume, removed)


func start(record: Dictionary, resume: bool, removed: Array):
	host.bgm.inherit_audio(parent_ui.host.bgm)
	host.bgm.song(host.bgm.WU_BATTLE)
	host.bgm.late_chapter = true
	host.bgm.finale = false
	if resume:
		restore()
		return
	field.army.state = record.state.duplicate(true)
	for id in field.s.order + field.s.reserve:
		if id not in Archive.GUESTS:
			field.army.replenish(id)
	field.s.spent = 0
	field.s.form = 0 if field.s.form >= 7 else field.s.form
	if not field.s.advisor in field.s.order:
		field.s.advisor = 0
	field.s.erase("march_slots")
	progress.party = record
	# 殿东军士传令和初次接旨都从主队站立的格子起步。
	var origin := Vector2i(parent_ui.host.pos / 16.)
	var facing: Vector2 = parent_ui.host.facing[0]
	road.open("hall", [origin.x, origin.y, int(facing.x), int(facing.y)])
	if not archive.disk_error:
		var rows := []
		if not removed.is_empty():
			rows.append(["诸葛亮", "、".join(removed) + "暂留营中。随身装备，仍由本人保管。"])
		if field.s.order.size() < Army.Deployment.FRONT and not menu.available(field.s).is_empty():
			rows.append(["诸葛亮", "营中尚有将士候命。出战之前，可往编成所调遣。"])
		if not rows.is_empty():
			speak(rows)


func leave():
	if not active or host.is_queued_for_deletion():
		return
	host.bgm.stop()
	host.process_mode = Node.PROCESS_MODE_DISABLED
	ui.hide()
	host.hide()
	field.crt.hide()
	host.overlay.hide()
	ui.siege.start(ui.siege.Part.IDLE)
	var parent = parent_ui.wu
	parent.session = null
	for layer in parent._visible_layers:
		layer.show()
	parent._visible_layers.clear()
	parent_ui.host.process_mode = parent._process_mode
	host.queue_free()
	ui.refresh_touch()
	parent_ui.host.gate_delay = .12
	parent_ui.change(ui.Mode.FIELD)
	parent_ui.host.bgm.return_to_map()


func close_story():
	if wave == "06":
		town.end_confession()
		speak(cast.after_wu)


func report_home():
	# 抵达孟津渡后才回殿复命。日后重访从旧市开始，避免再次自动上船。
	var home = parent_ui.wu
	progress.road = ""
	progress.cell = [24, 43, 0, -1]
	var saved := archive.save()
	# 日版开场点名出征队首。回到主界面之前取名，避免读到留守的队伍。
	var rows: Array = cast.epilogue.duplicate(true)
	var leader: String = field.army.speaker_name()
	if leader in ["", "刘备"]:
		rows[0][1] = "诸位，都辛苦了！"
	else:
		var welcome: String = ui.campaign.FieldDialogue.with_leader("刘备：" + rows[0][1], leader)
		rows[0][1] = welcome.trim_prefix("刘备：")
	ui.change(ui.Mode.FIELD)
	leave()
	home._audience()
	parent_ui.soften_travel()
	if not saved:
		rows = rows + [["旁白", "灭吴进度写入失败。请检查存档目录和可用空间。"]]
	# 返程后由主界面继续片尾，东征地图会在本帧结束时释放。
	home.speak(rows, parent_ui.ending.start.bind(true))


# 整备记录、撤退和战败都从最近的安全格恢复。中断在赤壁的记录另接上拦截或续航。
func restore(from_battle := false):
	field.army.state = progress.party.state.duplicate(true)
	if road.active:
		road.open(progress.road, progress.cell.duplicate())
		if from_battle:
			host.blocked_direction = host.facing[0]
	elif not from_battle and not progress.victory and progress.stage in road.GATES:
		road.open(road.GATES[progress.stage], [], true)
	elif not from_battle and progress.stage == Stage.CHIBI:
		enter(Stage.CHIBI, progress.victory)
		if not archive.disk_error:
			voyage.action()
	else:
		enter(progress.stage, progress.victory, progress.cell.duplicate())


func checkpoint() -> bool:
	if between or field.combat or host.pos != host.dest or ui.mode == ui.Mode.SAIL:
		return false
	var xy := Vector2i(host.pos / 16.)
	var dir: Vector2 = host.facing[0]
	progress.cell = [xy.x, xy.y, int(dir.x), int(dir.y)]
	progress.party.state = field.s.duplicate(true)
	return archive.save()


# 进城、走陆路和赤壁水战都从这里装入同一份队伍。只有城内重进需要重置居民。
func prepare_site(stage: int, victory: bool, route := "") -> bool:
	between = false
	progress.road = route
	progress.stage = stage
	progress.victory = victory
	road.directions.clear()
	town.visited.clear()
	voyage.reset()
	field.update_walk()
	var scene: String = road.leg.get("scene", "00") if road.active else chapter.scene
	if (road.active or stage == Stage.CHIBI) and host.grid and host.index == host.by_code[scene]:
		return false
	host.open_map(host.by_code[scene], true)
	return true


func position_party(point: Vector2i, dir: Vector2, saved: Array, at_gate := false) -> Vector2i:
	if saved.size() == 4:
		var cell := Vector2i(saved[0], saved[1])
		var site = road if road.active else town
		if site.can_resume(cell):
			point = cell
			dir = Vector2(saved[2], saved[3])
	if road.active and (at_gate or road.guarded(point)):
		point = road.before_gate()
		dir = Vector2(road.directions.get(point, Vector2i(dir)))
	host.pos = center(point)
	host.form_up(dir, road.active)
	return point


func enter(stage: int, victory := false, cell := []):
	if stage in [Stage.SHITING, Stage.JIASHI]:
		shiting.resume(stage, victory, cell)
		return
	var changed := prepare_site(stage, victory)
	position_party(Vector2i(chapter.entry[0], chapter.entry[1]), Vector2.UP, cell)
	if stage == Stage.CHIBI:
		voyage.aboard(host.facing[0])
	else:
		town.populate()
	ready_to_walk(changed)


func ready_to_walk(transition: bool) -> bool:
	host.fly = false
	host.blocked_direction = Vector2.ZERO
	host.gate_delay = .12
	field.pages.clear()
	field.home_load = false
	field.combat = false
	ui.change(ui.Mode.FIELD)
	if transition:
		ui.soften_travel()
	return save_checkpoint()


func save_checkpoint() -> bool:
	if checkpoint():
		return true
	speak([["旁白", "灭吴进度写入失败。请检查存档目录和可用空间，在营中重新记录。"]])
	return false


static func center(cell: Vector2i) -> Vector2:
	return Vector2(cell) * 16. + Vector2(8, 8)


# 东征城镇和东村只开放脚本指定的出口，不触发主线传送。
static func can_walk(flag: int, link: Array) -> bool:
	return flag >= 0 and flag < 8 and link.is_empty()


func step(point: Vector2, cell: Vector2i, d: Vector2, flag: int, link: Array):
	if road.active:
		road.step(point, cell, d, flag, link)
	elif progress.stage != Stage.CHIBI:
		town.step(point, cell, d, flag, link)


func landed():
	if road.active and road.landed():
		return
	ui.finish_step(false)


func area_title() -> String:
	if road.key == "east_in":
		return cast.village.title
	if road.key in ["east_back", "huichai"]:
		return "柴桑东村 · 护粮回城"
	return chapter.title


func objective() -> String:
	if road.in_village():
		return shiting.hint()
	if road.active:
		return road.hint()
	return voyage.hint() if progress.stage == Stage.CHIBI else town.hint()


func action(accept: bool):
	if accept:
		if not road.active and progress.stage == Stage.CHIBI:
			voyage.action()
			return
		if road.guarded(Vector2i(host.pos / 16.) + Vector2i(host.facing[0])):
			road.challenge_gate()
			return
		if road.in_village() and shiting.investigate():
			return
		var id: int = host.people.begin(host)
		if id >= 0:
			if road.active:
				road.talk(id)
			else:
				town.talk(id)
			return
	menu.camp()


func quote(pair: String, next := Callable()):
	speak([[pair.get_slice("｜", 0), pair.get_slice("｜", 1)]], next)


func speak(rows: Array, next := Callable()):
	ui.talking = -1
	_speakers.clear()
	_after = next
	var pages := PackedStringArray()
	for page in _dialogue_pages(rows):
		pages.append(page.line.replace("　", "\n"))
		_speakers.append(page.speaker)
	if pages.is_empty():
		after_talk()
		return
	ui.begin_pages(pages)


# 地图和战场共用说话人、关羽在队分支和断行规则。战场由 battle_text 接手翻页。
func _dialogue_pages(rows: Array) -> Array:
	var pages := []
	for index in rows.size():
		var row: Array = rows[index]
		var mark: String = row[0]
		if mark.begins_with("关羽"):
			var ids := Army.Deployment.battle_ids(field.s, Cast.GROUP)
			if ("不在" in mark) == (2 in ids):
				continue
		var who: String = mark.split(" · ")[-1]
		var content: String = row[1]
		var enemy: bool = who in cast.names
		var image: Texture2D
		var actor := {}
		if enemy:
			var person: String = "fang_bound" if mark == "束发 · 周鲂" else cast.names[who]
			image = cast.portrait(person)
			actor = {"side": 1, "wu_id": person}
			if who != cast.officers[cast.names[who]].name:
				content = who + "：" + content
		elif who in FRIENDS:
			image = field.army.face(FRIENDS[who])
			actor = {"side": 0, "id": FRIENDS[who]}
		if not image and who not in ["", "旁白"]:
			content = who + "：" + content
		for body in ui.dialogue_pages(content, true):
			var page := {
				"speaker": [who, image, enemy, mark],
				"actor": actor,
				"index": index,
				"line": body.replace("\n", "　")
			}
			if "通鼓" in mark:
				page.sfx = 0x2f
			pages.append(page)
	return pages


func present_page():
	var who: Array = _speakers[ui.page]
	match who[3]:
		"剑落 · 旁白":
			town.end_confession()
		"断发 · 旁白":
			shiting.cut_hair()
		"伏兵 · 周鲂", "伏兵 · 旁白":
			town.reveal_ambush()
	knocks_left = 3 if who[3] == "敲舱 · 旁白" else 0
	var cue: int = 0x2f if "通鼓" in who[3] else host.sfx.CONFIRM
	if knocks_left:
		_knock_wait = 0.
		advance_knocks(0.)
		cue = -1
	ui.present_dialogue(ui.pages[ui.page], who[0], who[1], who[2], cue)


func advance_knocks(dt: float):
	# 沿用原卡短促的碰撞声，随本页对白计时，翻页即止。
	_knock_wait -= dt
	while knocks_left > 0 and _knock_wait <= 0.:
		host.sfx.play(host.sfx.WALL)
		knocks_left -= 1
		_knock_wait += .23


func after_talk():
	knocks_left = 0
	ui.box.right_side = false
	_speakers.clear()
	var next := _after
	_after = Callable()
	if next.is_valid():
		next.call()


func ask(question: String, yes: Callable, no := Callable()):
	ui.field.story_question(
		question,
		func(i):
			var reply := yes if i == 0 else no
			if reply.is_valid():
				reply.call()
	)


func challenge():
	ask(encounter_text.prompt, accept_battle, func(): quote(chapter.no))


func accept_battle():
	if between:
		wave = "07B"
		encounter()
		return
	if not save_checkpoint():
		return
	wave = chapter.waves[0]
	if wave == "01":
		road.chase_lu()
		return
	if wave == "02":
		town.reveal_ambush()
	# 挑开米袋、石亭伏兵现身、殿上对质在地图上演。军令和交锋留到战场亮起。
	if encounter_text.has("prelude"):
		speak(encounter_text.prelude, encounter)
	else:
		encounter()


func encounter():
	ui.encounter(Cast.GROUP)


func deploy() -> int:
	cast.deploy(field.fight, field.army, wave)
	return ui.battlefield.CITY if field.fight.city_siege else SCENERY[wave]


func opening_lines() -> Array:
	return _dialogue_pages(chapter.second.lines if wave == "07B" else encounter_text.lines)


func first_move() -> int:
	if wave == "ST" and Stage.warned(progress):
		return Battle.Opening.ALLIES
	return Battle.Opening.ENEMIES if cast.waves[wave].ambush else Battle.Opening.NORMAL


func _victory() -> bool:
	return field.fight.ended == "win" and field.fight.live(1).is_empty()


func settle():
	var fight = field.fight
	if fight.done:
		return
	# 沿用剧情战收兵和临时阵形清理，不进入主线经验、金钱、掉落结算。
	fight.finish(true)
	if fight.ended == "escape":
		ui.siege.retreat(false)
		return
	var victory := _victory()
	if victory and wave != "07A":
		# 只记录东征战绩和整备快照。没有经验、掉落和主线图鉴写入。
		for unit in fight.sides[1]:
			if unit.wu_id not in progress.seen:
				progress.seen.append(unit.wu_id)
		if wave == "07B":
			progress.rain = true
			fight.result = "柴桑甘霖"
		else:
			# 斥候先取夹石，车队安全通过，不把未交手的守将计入图鉴。
			var passed: int = Stage.JIASHI if wave == "ST" and Stage.warned(progress) else progress.stage
			progress.won = maxi(progress.won, passed)
			progress.victory = true
			if road.active:
				# 结算页也能退出。落盘时胜利与城内入口必须同时生效。
				progress.road = ""
				if wave not in ["ST", "JS"]:
					progress.cell = []
			fight.result = chapter.victory
		archive.save()
	elif victory:
		fight.result = "四影散尽，灯火忽灭。"
	else:
		fight.result = "全军败退"
	host.bgm.settle_battle(victory)
	# 战后交代与原有战果共用战场，确认战果后才将控制权交还地图。
	var rows := []
	if not victory:
		var pair: String = encounter_text.loss
		rows = [[pair.get_slice("｜", 0), pair.get_slice("｜", 1)]]
	elif wave == "05" and Stage.passed_east(progress):
		rows = chapter.return_win
	elif wave == "07B":
		rows = chapter.second.win
	else:
		rows = encounter_text.win
	field.show_battle_lines("victory" if victory else "loss", _dialogue_pages(rows), field.open_result)


func after_battle():
	var won := _victory()
	if won and wave == "07A":
		# 两阵之间不重建 Army。允许走访，不能休整、编队、补给或从中间一阵读档。
		between = true
		field.update_walk()
		town.begin_rain()
		return
	# 重建居民之前只记下同一张地图上的伏兵。攻城、水战、败北和我方撤退不带人回城。
	var defeated := town.ambushers(wave) if won else []
	restore(true)
	if archive.disk_error or not won:
		return
	if not defeated.is_empty():
		town.withdraw(defeated)
	elif wave == "04":
		voyage.sail_south()
	elif wave == "06":
		town.begin_confession()
		speak(chapter.aftermath, close_story)
	elif wave == "07B":
		speak(chapter.aftermath)
