extends "res://game/wu/wu_stages.gd".Part
## 陆路只给方向，不代替玩家走路。城门、渡口与大地图上的实际落脚点一一对应。
const Stage = preload("res://game/wu/wu_stages.gd")
const Ferry = preload("res://game/world/ferry.gd")
const Pages = preload("res://game/world/story_pages.gd")
const LUOYANG := Vector2i(287, 121)
const YILING := Vector2i(189, 262)
const YILING_BANK := Vector2i(197, 259)
const LU_XUN := 266
const NANJUN := Vector2i(247, 247)
const JIANGXIA := Vector2i(247, 202)
const CHAISANG := Vector2i(311, 228)
const EAST_VILLAGE := Vector2i(360, 222)
const PALACE_GATE := Vector2i(23, 9)
# 夷陵在城东岸边遇见陆逊，随他进城后才交战。江夏、柴桑则在城门外交战。
const GATES := {Stage.YILING: "yiling", Stage.JIANGXIA: "jiangxia", Stage.CHAISANG: "chaisang"}
# 荥阳关和博望坡早已打通，自由绕行时不重开主线的守关事件。
const OPEN_PASSES := [Vector2i(279, 108), Vector2i(217, 161), Vector2i(217, 162)]
const LEGS := {
	"hall":
	{stage = Stage.YILING, scene = "9A", start = Vector2i(7, 6), goal = Vector2i(7, 29), label = "出殿南行"},
	"luoyang":
	{
		stage = Stage.YILING,
		scene = "8C",
		start = Vector2i(23, 10),
		goal = Vector2i(23, 43),
		label = "从洛阳南门出城"
	},
	"mengjin":
	{stage = Stage.YILING, start = LUOYANG, goal = Ferry.MENGJIN, label = "孟津渡", port = 3, land = "yiling"},
	"yiling": {stage = Stage.YILING, start = Pages.YILING_PIER, goal = YILING_BANK, label = "夷陵城东江岸"},
	"nanjun": {stage = Stage.NANJUN, start = YILING, goal = NANJUN, label = "南郡"},
	"fan":
	{stage = Stage.JIANGXIA, start = NANJUN, goal = Ferry.FAN, label = "樊城渡", port = 8, land = "jiangxia"},
	"jiangxia": {stage = Stage.JIANGXIA, start = Ferry.JIANGXIA, goal = JIANGXIA, label = "江夏"},
	"chibi": {stage = Stage.CHIBI, start = JIANGXIA, goal = Ferry.JIANGXIA, label = "江夏渡", port = 4},
	"chaisang": {stage = Stage.CHAISANG, start = Ferry.PORTS[0], goal = CHAISANG, label = "柴桑"},
	"dongcun": {stage = Stage.SHITING, start = CHAISANG, goal = EAST_VILLAGE, label = "柴桑东村"},
	"east_in": {stage = Stage.SHITING, scene = "26", start = Vector2i(16, 7), label = "村中井旁"},
	"east_guard": {stage = Stage.JIASHI, scene = "26", start = Vector2i(21, 7), label = "村西粮车"},
	"east_back": {stage = Stage.PALACE, scene = "26", start = Vector2i(16, 7), label = "村西出口"},
	"huichai": {stage = Stage.PALACE, start = EAST_VILLAGE, goal = CHAISANG, label = "柴桑北桥"},
	"homeward": {stage = Stage.MARKET, start = CHAISANG, goal = Ferry.PORTS[0], label = "柴桑渡回洛阳", port = 5}
}
const HEADINGS := {Vector2i.RIGHT: "东", Vector2i.LEFT: "西", Vector2i.UP: "北", Vector2i.DOWN: "南"}
var key: String:
	get:
		return progress.road
var active: bool:
	get:
		return not key.is_empty()
var leg: Dictionary:
	get:
		return LEGS[key]
var directions: Dictionary[Vector2i, Vector2i] = {}
var chasing_lu := false


static func valid(value, stage: int, victory: bool) -> bool:
	return (
		value is String
		and (value.is_empty() or (not victory and LEGS.has(value) and LEGS[value].stage == stage))
	)


func in_village() -> bool:
	return key in ["east_in", "east_guard", "east_back"]


func moored_port() -> int:
	return leg.get("port", -1) if active else -1


func open(route: String, saved := [], at_gate := false):
	chasing_lu = false
	if key == "yiling":
		var old = host.people.at_cell(wu.center(YILING_BANK))
		if old and old.id == LU_XUN:
			host.people.remove_actor(old)
	var change_map: bool = wu.prepare_site(LEGS[route].stage, false, route)
	var scene: String = ui.campaign.code
	if scene == "00":
		_build_directions()
		if key == "yiling":
			guard_boat()
	elif in_village():
		wu.shiting.populate()
	else:
		_residents(scene)
	var facing := Vector2.DOWN
	if key == "east_in":
		facing = Vector2.RIGHT
	elif key in ["east_back", "east_guard", "yiling"]:
		facing = Vector2.LEFT
	var point: Vector2i = wu.position_party(leg.start, facing, saved, at_gate)
	if not wu.ready_to_walk(change_map):
		return
	# 在上船前中断的记录从岸边接上原航线，绝不把船停在江心。
	if moored_port() >= 0 and point == leg.goal:
		wu.voyage.depart()


func guard_boat():
	# 航行中就能看见陆逊。下船继续用同一个人，读档时才需要重新安置。
	if not host.people.at_cell(wu.center(YILING_BANK)):
		wu.town.person(LU_XUN, YILING_BANK, "陆逊").face = Vector2.LEFT


func _residents(scene: String):
	for slot in host.people.book.rooms[scene]:
		var row: Dictionary = host.people.cast[int(slot)]
		var at: Vector2 = host.people.home_point(row)
		host.people.spawn(host, int(slot), at, {"wander": false})


func can_resume(cell: Vector2i) -> bool:
	if not leg.has("scene"):
		return directions.has(cell)
	var flag: int = host.tile_flag(cell)
	return flag >= 0 and flag < 8 and not host.people.occupied(wu.center(cell))


# 仅在到达一段陆路时从目标反向寻路。只取下一步提示，绕道或折返无需重新计算。
func _build_directions():
	var grid: Image = host.grid
	var bounds := Rect2i(Vector2i.ZERO, grid.get_size())
	var queue: Array[Vector2i] = [leg.goal]
	directions[leg.goal] = Vector2i.ZERO
	var head := 0
	while head < queue.size():
		var cell := queue[head]
		head += 1
		for step_dir: Vector2i in HEADINGS:
			var candidate := cell - step_dir
			if directions.has(candidate) or not bounds.has_point(candidate):
				continue
			# 必须先遇到陆逊，不能从另一侧穿城抄近路。
			if key == "yiling" and candidate == YILING:
				continue
			if grid.get_pixelv(candidate).g8 >= 8 and candidate not in OPEN_PASSES and candidate != leg.start:
				continue
			directions[candidate] = step_dir
			queue.append(candidate)


func hint() -> String:
	if leg.has("scene"):
		return leg.label
	var cell := Vector2i(host.dest / 16.)
	var next: Vector2i = directions.get(cell, Vector2i.ZERO)
	if next == Vector2i.ZERO:
		return leg.label
	return "往%s　·　向%s走" % [leg.label, HEADINGS[next]]


func guarded(cell: Vector2i) -> bool:
	return active and GATES.get(leg.stage) == key and cell == leg.goal


# 旧存档里可能已经站在尚未攻克的城内，沿本段原有路线退回城门前一格。
func before_gate() -> Vector2i:
	var point: Vector2i = leg.start
	while directions.has(point) and point != leg.goal:
		var following: Vector2i = point + directions[point]
		if following == leg.goal:
			break
		point = following
	return point


func challenge_gate():
	# 进城前依次播放原先的进城引子、守将对白和出战选择。
	if key == "yiling":
		var lu = host.people.at_cell(wu.center(YILING_BANK))
		if lu:
			lu.face = -host.facing[0]
	var rows: Array = wu.chapter.intro.duplicate()
	for guard in wu.chapter.points:
		if guard.xy == wu.chapter.gate:
			rows.append([guard.who, guard.line])
			break
	wu.speak(rows, wu.challenge)


func chase_lu():
	# 从陆逊占据的岸格起步。南侧来人时先西行，避免迎面穿过队首。
	var lu = host.people.at_cell(wu.center(YILING_BANK))
	var step := YILING_BANK - Vector2i(host.pos / 16.)
	var route := "LLLLLLLLDDD" if step == Vector2i.UP else "DDLLLLLLLLD"
	var walk = ui.campaign.walk_scene
	walk.start()
	walk.add_person(lu, route, 0, 2, true)
	walk.party = {Vector2i.RIGHT: "R", Vector2i.UP: "U", Vector2i.DOWN: "D"}[step] + route
	walk.delay = 16
	walk.end_tick = walk.delay + walk.party.length() * walk.party_frames
	chasing_lu = true
	host.people.finish()
	ui.change(ui.Mode.APPROACH)
	host.refresh()


func spring_ambush():
	# 战前检查点仍在江岸。火场内没有可自由移动、存档或绕过伏兵的空帧。
	chasing_lu = false
	wu.voyage.reset()
	host.open_map(host.by_code[wu.chapter.scene], true)
	host.pos = wu.center(Vector2i(wu.chapter.entry[0], wu.chapter.entry[1]))
	host.form_up(Vector2.UP, true)
	wu.town.person(LU_XUN, Vector2i(9, 25), "陆逊")
	wu.town.person(267, Vector2i(7, 26), "韩当").face = Vector2.RIGHT
	wu.town.person(268, Vector2i(11, 26), "周泰").face = Vector2.LEFT
	# 城内只走遇敌转场，军令在城战背景亮起之后说。
	wu.encounter()


func step(point: Vector2, cell: Vector2i, d: Vector2, flag: int, link: Array):
	if guarded(cell):
		if host.first_contact(d):
			challenge_gate()
		return
	if key == "yiling" and cell == YILING:
		if host.first_contact(d):
			wu.quote("军士｜城门紧闭！陆逊在城东江边，先去截住他！")
		return
	if host.people.occupied(point):
		return
	if in_village() and flag == 9:
		if host.first_contact(d):
			wu.shiting.exit_village(cell)
		return
	if key == "hall" and cell.y == host.grid.get_height() and d == Vector2.DOWN:
		open("luoyang")
		return
	if key == "luoyang":
		if cell == PALACE_GATE:
			open("hall", [7, 29, 0, -1])
			return
		if flag == 9 and cell.y == host.grid.get_height() - 1 and d == Vector2.DOWN:
			open("mengjin")
			return
	var passable: bool = wu.can_walk(flag, link) if leg.has("scene") else directions.has(cell)
	host.try_step(point, d, passable)


func landed() -> bool:
	if leg.has("scene"):
		return false
	var cell := Vector2i(host.pos / 16.)
	if cell == leg.goal:
		if moored_port() >= 0:
			wu.voyage.depart()
		elif key == "dongcun":
			wu.shiting.enter_village()
		elif key == "huichai":
			wu.enter(Stage.CHAISANG, true)
		else:
			wu.enter(leg.stage)
		return true
	if cell == leg.start:
		if key == "homeward":
			wu.enter(Stage.MARKET, false, [24, 43, 0, -1])
			return true
		if key == "dongcun":
			wu.enter(Stage.CHAISANG, true)
			return true
		if key == "huichai":
			wu.shiting.enter_village(true)
			return true
		if cell == LUOYANG:
			open("luoyang", [23, 43, 0, -1])
			return true
		if cell in [YILING, NANJUN, JIANGXIA]:
			wu.enter(leg.stage - 1, true)
			return true
	return false


func talk(slot: int):
	if in_village():
		wu.shiting.talk(slot)
	elif slot == 475:
		wu.quote("刘备｜到了夷陵，先救百姓。孙家的旧案，须得找到当年在场的人。")
	elif slot == 479:
		wu.quote("军士｜孟津的船直达夷陵渡。上岸后沿江往南走几步，便是夷陵城东。")
	elif key == "hall":
		wu.quote("军士｜出城往西北，过荥阳关，便是孟津渡。船家已奉命在那里等候。")
	elif slot == 412 or slot == 414:
		wu.quote("居民｜南门出去，沿山往西北去。看见关口了么？穿过去往北便是孟津。")
	else:
		wu.quote("居民｜听说江东要拿船家问罪。可怜人家不过替人捎了封信。")
