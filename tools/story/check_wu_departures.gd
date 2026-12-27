extends "res://tools/check_wu_campaign.gd"
## 不进战斗。四面接触白衣客和周鲂，查看伏兵从原位撤走，覆盖斥候在场与已派出两种村道。


func run():
	app = load("res://game/main.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	root.add_child(app)
	attach(app)
	main = ui
	records = field.records
	records.folder = "user://wu_exit_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	main.wu.archive.enabled = true
	prepare_files(source())
	resume_book()
	drain()
	for wave in ["01", "03", "04", "05", "JS", "06", "07A", "07B"]:
		check(wu.town.ambushers(wave).is_empty(), "no unrelated troops " + wave)
	for setup in [
		[Stage.NANJUN, Stage.Intel.NONE], [Stage.SHITING, Stage.Intel.NONE], [Stage.SHITING, Stage.Intel.SENT]
	]:
		await approach_from_each_side(setup[0], setup[1])
	await finish()


func approach_from_each_side(stage: int, intel: int):
	var village := stage == Stage.SHITING
	var wave := "ST" if village else "02"
	var tested := 0
	wu.progress.stage = stage
	host.open_map(host.by_code[wu.chapter.scene], true)
	var origin := Vector2i(wu.chapter.gate[0], wu.chapter.gate[1])
	for direction in STEPS:
		wu.progress.stage = stage
		wu.progress.intel = intel
		wu.progress.road = "east_in" if village else ""
		wu.progress.oath = village
		wu.progress.victory = false
		if village:
			wu.shiting.populate()
		else:
			wu.town.populate()
		var spot: Vector2i = origin + direction
		if not wu.town.can_resume(spot) or host.people.occupied(wu.center(spot)):
			continue
		host.pos = wu.center(spot)
		host.form_up(-Vector2(direction), true)
		host.refresh()
		wu.town.reveal_ambush()
		var before := {}
		for a in host.people.active:
			before[a.id] = [a.cell, a.face, a.data.name]
		var group: Array = wu.town.ambushers(wave)
		check(group.size() == 3, "all ambushers on map")
		if village:
			wu.progress.road = "east_back" if Stage.warned(wu.progress) else "east_guard"
			wu.progress.stage = Stage.PALACE if Stage.warned(wu.progress) else Stage.JIASHI
			wu.shiting.populate()
		else:
			wu.progress.victory = true
			wu.town.populate()
		wu.town.withdraw(group)
		await check_departure(wave, true, before)
		if village:
			check(
				(host.people.at_cell(wu.center(Vector2i(44, 9))) == null) == Stage.warned(wu.progress),
				"scout remains unless dispatched"
			)
		tested += 1
		if errors:
			return
	check(tested == 4, "all four approaches " + wave)
	print("WU EXIT SIDES ", wave, " intel=", intel, " tested=", tested)
