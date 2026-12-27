extends "res://tools/ui/check_inn.gd"
## 从门表逐个进入共用宿屋。关口的 1F 另测未付钱、交信后和胜利后的分支。
const MORNING := {
	0x4e: "chengdu_rest", 0x4c: "hanzhong_returned", 0x8e: "tianshui_entered", 0x8c: "luoyang_rest"
}
var towns := {}


func prepare(city: String, stage: int):
	army.reset()
	var s: Dictionary = army.state
	s.chapter = 6
	s.flags = {"chapter_six": stage}
	if stage >= c.Six.Step.BEIFA:
		s.flags.cao_done = true
	if stage == c.Six.Step.EPILOG:
		s.flags.ferry_east = true
	s.level = 25
	s.tp = 10
	s.spent = 6
	s.gold = 2000
	s.order = [1, 2, 3]
	s.reserve = [7]
	s.members["7"] = {"hp": 1, "bag": []}
	s.advisor = 1
	army.set_troops(1, 17)
	army.set_troops(2, 0, true)
	army.set_troops(3, 0)
	field.update_walk()
	app.open_map(app.by_code[city])


func through_door(city: String, pos: Vector2i, room: String):
	app.place_test(pos.x, pos.y + 1)
	app.walk(Vector2.UP, app.step_seconds(), 1)
	check(c.code == room, "enter %s %s -> %s" % [city, pos, c.code])
	if failures:
		return
	if room == "1F":
		app.place_test(12, 5)
	else:
		for step in 5:
			app.route_step(Vector2.UP, room)
	check(app.people.town == int(app.maps[app.by_code[city]].source), "keep town " + city)
	check(not ui.busy() and not field.combat, "approaching the counter does not start a battle")


func check_payment(tag: String, outcome: int, fire: bool):
	var inn = field.inn
	var s: Dictionary = army.state
	var prior: Dictionary = s.flags.duplicate(true)
	var fee: int = field.town_data().inn * 2
	s.gold = fee - int(outcome == inn.SHORT)
	var money: int = s.gold
	key(KEY_Z)
	check(inn.line == inn.OFFER and inn.ready and inn.price == fee and fee > 0, tag + " quote")
	check(inn.burning == fire and not field.combat, tag + " fire gate")
	if failures:
		return
	if outcome == inn.REFUSE:
		key(KEY_X)
	else:
		key(KEY_Z)
	for tick in 420:
		if inn.ready and inn.line in [inn.REFUSE, inn.SHORT, inn.MORNING]:
			break
		ui.advance(dt)
		if inn.line != inn.MORNING or not inn.ready:
			check(s.flags == prior, tag + " no premature morning flags")
	check(inn.ready and inn.line == outcome, tag + " response " + str(inn.line))
	if failures:
		return
	key(KEY_Z)
	for tick in 26:
		ui.advance(dt)
	check(not ui.busy() and not field.combat and not inn.active, tag + " field restored")
	check(
		not army.standing(3) and army.member(7).hp == 1 and s.advisor == 1, tag + " fallen, reserve, adviser"
	)
	if outcome == inn.MORNING:
		check(s.gold == 0 and s.spent == 0, tag + " charged once, refunded TP")
		check(
			army.member(1).hp == army.maximum(1) and army.member(2).hp == army.maximum(2),
			tag + " both active including zero"
		)
		var town: int = app.people.town
		if town in MORNING and (town not in [0x4c, 0x8c] or s.flags.get("cao_done", false)):
			prior[MORNING[town]] = true
			if town == 0x8c:
				prior.erase("ferry_east")
	else:
		check(s.gold == money and s.spent == 6 and army.member(1).hp == 17, tag + " no charge or recovery")
		check(army.standing(2) and army.member(2).hp == 0, tag + " zero active preserved")
	check(s.flags == prior, tag + " morning flags " + str(s.flags))


func ordinary(city: String, pos: Vector2i, stage: int):
	prepare(city, stage)
	through_door(city, pos, "S41-6")
	if failures:
		return
	for line in [field.inn.REFUSE, field.inn.SHORT, field.inn.MORNING]:
		check_payment(city, line, false)
		if failures:
			return
	for n in 6:
		app.gate_delay = 0.
		app.walk(Vector2.DOWN, app.step_seconds(), 1)
	check(c.code == city and Vector2i(app.pos / 16) == pos, "same street after waking " + city)
	print("INN ", city, " door=", pos, " stage=", stage, " flags=", army.state.flags)


func all_doors():
	var count := 0
	var doors: Array = preload("res://data/maps/doors.json").data.duplicate(true)
	for row in doors:
		if row[2] != "S41-6":
			continue
		var tile := Vector2i(row[0], row[1])
		var matches := []
		for entry in app.maps:
			var at := tile - Vector2i(entry.origin[0], entry.origin[1])
			if at.x < 0 or at.y < 0 or at.x >= 64 or at.y >= 64:
				continue
			var size: Vector2i = app.map_library.images.image(entry.grid).get_size()
			if at.x < size.x and at.y < size.y:
				matches.append([entry.code, at])
		# 阳平关同一张底图有两个城镇编号，实际门表通向分区。两种来源都检查。
		check(
			matches.size() == 1 or (tile == Vector2i(475, 859) and matches.size() == 2),
			"town %s %s" % [tile, matches]
		)
		if failures:
			return
		for source in matches:
			var city: String = source[0]
			var pos: Vector2i = source[1]
			var stage: int = c.Six.Step.YAN
			match city:
				"4E":
					stage = c.Six.Step.HANZHONG
				"4C":
					stage = c.Six.Step.BEIFA
				"8E":
					stage = c.Six.Step.JIETING
				"8C":
					stage = c.Six.Step.EPILOG
			ordinary(city, pos, stage)
			if failures:
				return
			towns[city] = pos
		count += 1
	check(count == 40, "ordinary inn doors " + str(count))
	ordinary("4C", towns["4C"], c.Six.Step.SHU)
	ordinary("8C", towns["8C"], c.Six.Step.SHU)
	ordinary("8C", towns["8C"], c.Six.Step.BEIFA)
	prepare("8C", c.Six.Step.YAN)
	army.state.chapter = 2
	army.state.flags = {"chapter_two": c.Two.Step.XINGYANG, "chapter_two_view": "guan"}
	app.open_map(app.by_code["8C"])
	through_door("8C", towns["8C"], "S41-6")
	check_payment("Luoyang before the northern campaign", field.inn.MORNING, false)


func fire_rejections():
	for handed in [false, true]:
		prepare("1B", c.Six.Step.YAN)
		var s: Dictionary = army.state
		s.chapter = 2
		s.flags = {"chapter_two": c.Two.Step.XINGYANG, "chapter_two_view": "guan", "hu_invited": true}
		if handed:
			s.flags.hu_letter_used = true
		app.open_map(app.by_code["1B"])
		through_door("1B", Vector2i(5, 4), "1F")
		for line in [field.inn.REFUSE, field.inn.SHORT]:
			check_payment("1F", line, true)
			check(c.code == "1F" and c.inn_ambush() and c.battle_allowed(12), "refusal keeps fire available")
			if failures:
				return
		s.flags.done_12 = true
		s.flags.chapter_two = c.Two.Step.QIN_QI
		check_payment("resolved", field.inn.MORNING, false)


func camp():
	for item in [0x5c, 0x5d]:
		prepare("00", c.Six.Step.YAN)
		app.place_test(119, 161)
		var bag: Array = army.bag(1)
		bag.assign([[item, 1, false]])
		var flags: Dictionary = field.s.flags.duplicate(true)
		field.start()
		field.packs.use({"id": 1, "list": bag, "index": 0, "k": item})
		check(field.inn.active and not field.inn.burning and bag.is_empty(), "camp gets a single free night")
		for tick in 300:
			if not field.inn.active:
				break
			ui.advance(dt)
		check(not ui.busy() and not field.combat and c.code == "00", "camp returns to the field")
		check(
			field.s.gold == 2000 and field.s.spent == 0 and field.s.flags == flags,
			"no city morning while camping"
		)
		check(
			army.member(1).hp == army.maximum(1) and army.member(2).hp == army.maximum(2),
			"camp restores active"
		)
		check(not army.standing(3) and army.member(7).hp == 1, "camp cannot revive or heal reserve")


func run():
	AudioServer.set_bus_mute(0, true)
	app = load("res://game/main.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	root.add_child(app)
	app.set_process(false)
	ui = app.front
	field = ui.field
	army = field.army
	c = ui.campaign
	field.records.folder = "user://qa_lodging_paths"
	field.fast_text = true
	field.encounters = false
	key(KEY_ENTER)
	key(KEY_ENTER)
	preload("res://tools/support/dialogue_steps.gd").opening(ui, true)
	ui.xuzhou()
	all_doors()
	if not failures:
		fire_rejections()
	if not failures:
		camp()
	print("LODGING towns=", towns.size(), " ", checks, " checks, ", failures, " failures")
	quit(int(failures != 0))
