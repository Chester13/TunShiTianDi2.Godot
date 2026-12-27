extends "res://tools/check_wu_campaign.gd"
## 只走分支和实际的回合末火攻，胜败用结算入口，不重复打整场。


func run():
	app = load("res://game/main.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	root.add_child(app)
	attach(app)
	main = ui
	records = field.records
	folder = "user://wu_yiling_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	records.folder = folder
	main.wu.archive.enabled = true
	prepare_files(source())
	load_normal(15)
	drain()
	before = str(
		[JSON.stringify(main.field.s), app.index, app.pos, app.history, app.spots, main.field.army.rng.state]
	)
	depart()
	if not is_instance_valid(main.wu.session):
		check(false, "start expedition")
		await finish()
		return
	attach(main.wu.session)
	drain()
	wu.road.open("yiling")
	var city: Vector2i = wu.road.YILING
	var bank: Vector2i = wu.road.YILING_BANK
	go(city + Vector2i.RIGHT)
	host.gate_delay = 0.
	host.walk(Vector2.LEFT, 1. / 60., 1)
	check(ui.mode == ui.Mode.TALK and cell() == city + Vector2i.RIGHT, "city closed before lure")
	drain()
	go(bank + Vector2i.LEFT)
	host.gate_delay = 0.
	host.walk(Vector2.RIGHT, 1. / 60., 1)
	check(ui.mode == ui.Mode.TALK and ui.campaign.code == "00" and not field.combat, "river talk")
	press()
	check(wu.knocks_left == 2, "first knock")
	ui.advance(.24)
	check(wu.knocks_left == 1, "second knock")
	ui.advance(.24)
	check(wu.knocks_left == 0, "third knock")
	drain()
	select("否")
	drain()
	check(not wu.road.chasing_lu and ui.mode == ui.Mode.FIELD and cell() == bank + Vector2i.LEFT, "decline")
	close_book()
	await process_frame
	resume_book()
	check(cell() == bank + Vector2i.LEFT and wu.road.key == "yiling" and not field.combat, "resume outside")
	for side in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT]:
		if errors:
			break
		go(bank + side)
		host.gate_delay = 0.
		host.walk(-Vector2(side), 1. / 60., 1)
		check(
			ui.mode == ui.Mode.TALK and host.people.at_cell(wu.center(bank)).face == Vector2(side),
			"faces visitor"
		)
		drain()
		select("是")
		check(ui.mode == ui.Mode.APPROACH and not field.combat, "chase before encounter")
		var last: Vector2 = host.pos
		var lu = host.people.at_cell(wu.center(bank))
		for tick in 130:
			if ui.mode != ui.Mode.APPROACH:
				break
			ui.advance(1. / 60.)
			if ui.campaign.code != "00":
				break
			check(last.distance_to(host.pos) <= 2.001 and not field.combat, "walking at two pixels per tick")
			check(host.grid.get_pixelv(cell()).g8 != 10, "chase stays on land")
			if is_instance_valid(lu) and lu in host.people.active:
				check(lu.at.distance_to(host.pos) >= 15.99, "lure never overlaps leader")
				check(host.grid.get_pixelv(Vector2i(lu.at / 16.)).g8 != 10, "Lu takes the road")
			last = host.pos
		check(
			ui.campaign.code == "41" and cell() == Vector2i(9, 28) and ui.mode == ui.Mode.ENCOUNTER,
			"entered together"
		)
		check(not field.combat and not wu.speaking and not ui.box.visible, "no city speech before battle")
		check(
			not wu.voyage.ferryboat.visible and host.people.active.size() == 3,
			"no boat or civilians in ambush"
		)
		check(host.people.at_cell(wu.center(Vector2i(9, 25))).data.name == "陆逊", "Lu at end of alley")
		if errors:
			break
		ui.advance(1.2)
		check(field.combat and ui.siege.part == ui.siege.Part.OPENING, "encounter before any battle dialogue")
		ui.advance(2.)
		var opening := read_battle_speech("opening")
		check("两边一齐放火" in opening and "中计了" in opening, "commands on battlefield")
		check(ui.siege.part == ui.siege.Part.MUSTER, "battle speech before muster")
		ui.advance(8.)
		var b = field.fight
		check(field.combat and b.fixed == 127 and not b.city_siege and b.field_fire, "real city fire")
		check(ui.battlefield.kind == ui.battlefield.CITY and not ui.battlefield.deck.visible, "city panorama")
		var enemy: Array = b.sides[1].map(func(u): return u.hp)
		var seen := {}
		var losses := []
		var round_start: int = b.round_no
		for i in 12:
			var hp: Array = b.sides[0].map(func(u): return u.hp)
			if not b._finish_round():
				break
			check(
				b.tactic == 2 and b.victim.side == 0 and not seen.has(b.victim.slot),
				"one hit per allied slot"
			)
			seen[b.victim.slot] = true
			var index: int = b.sides[0].find(b.victim)
			check(hp[index] > b.victim.hp, "fire actually takes soldiers")
			losses.append(hp[index] - b.victim.hp)
		check(enemy == b.sides[1].map(func(u): return u.hp), "fire does not hit Wu troops")
		check(
			b.round_no == round_start + 1 and seen.size() == b.sides[0].size(),
			"all positions hit exactly once"
		)
		print("YILING ", side, " fire losses ", losses)
		var victory: bool = side == Vector2i.LEFT
		for unit in b.sides[1 if victory else 0]:
			b.set_hp(unit, 0)
		b._check_defeat()
		field.settle()
		check(wu.archive._valid(wu.progress) and not wu.archive.disk_error, "valid settlement checkpoint")
		var reply := read_battle_speech("victory" if victory else "loss")
		check(
			("半块木牌" in reply and "南郡" in reply) if victory else "退回江岸" in reply,
			"outcome dialogue on battlefield"
		)
		check(field.current.id == "result" and field.combat, "battle result after speech")
		press()
		check(
			not field.combat and ui.mode == ui.Mode.FIELD and not wu.speaking,
			"immediate control after result"
		)
		if not victory:
			check(
				ui.campaign.code == "00" and cell() == bank + side and not wu.progress.victory,
				"retry on riverbank"
			)
			check(host.people.active.size() == 1 and wu.voyage.ferryboat.visible, "one Lu, one ship on retry")
			host.walk(Vector2.ZERO, 1. / 60., 1)
	if not errors:
		check(wu.progress.victory and ui.campaign.code == "41" and ui.mode == ui.Mode.FIELD, "control inside")
		close_book()
		await process_frame
		resume_book()
		check(
			not wu.road.active and wu.progress.victory and ui.campaign.code == "41", "saved city after fire"
		)
		south_exit("41", Vector2i(9, 28), "nanjun")
		check(not wu.road.chasing_lu and wu.road.key == "nanjun", "leave for Nanjun")
		wu.cast.deploy(field.fight, field.army, "02")
		check(not field.fight.field_fire and not field.fight.round_fire(), "next campaign has no river fire")
	await finish()
