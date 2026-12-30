extends "res://tools/support/wu_journey.gd"
## 各渡口和驿站的往返、跨海、下船与水上读档，覆盖未接令和出征两种进度。


func run():
	ready_game()
	# 可以暂缓，通关档直接乘船再回洛阳。
	wu.from_slot()
	drain()
	select("否")
	drain()
	prepare_boat()
	verify_shore()
	var cities := {
		"洛阳孟津": "1B", "冀州驿": "10", "汉中驿": "4C", "天水驿": "8E", "鲁城驿": "90", "高老庄驿": "83", "洛阳驿": "8C"
	}
	for name in wu.voyage.POSTS:
		var gate: Vector2i = wu.voyage.POSTS[name]
		from_port(name)
		check(host.tile_flag(cell()) in range(8), "驿站落脚点")
		reload_here()
		enter(gate.x, gate.y, cities[name])
		visit(wu.voyage.COURIER)
		pilot("洛阳孟津", false)
		check(cell() == Vector2i(280, 90), "驿站换船")
		if errors:
			finish()
			return
	for name in wu.voyage.HARBORS:
		pilot(name)
		check(cell() == wu.voyage.HARBORS[name] and host.tile_flag(cell()) == 10, "水路落脚点")
		reload_here()
		var landing: Vector2 = host.facing[0]
		step(landing)
		check(not ui.campaign.ferry.canal.riding and not ui.busy(), "靠岸 " + name)
		reload_here()
		step(-landing)
		drain()
		check(ui.campaign.ferry.canal.riding and cell() == wu.voyage.HARBORS[name], "原渡口方向键登船 " + name)
		step(landing)
		host.gate_delay = 0.
		host.facing[0] = -landing
		press()
		host.walk(Vector2.ZERO, 8. / 60., 1)
		drain()
		check(ui.campaign.ferry.canal.riding and cell() == wu.voyage.HARBORS[name], "渡口确认登船 " + name)
		if errors:
			finish()
			return
	go(58, 335, false, true)
	check(host.island_view and not wu.active, "未出征也能出海")
	step(Vector2.DOWN)
	check(not host.island_view and cell() == wu.voyage.MAINLAND, "横渡回大陆")
	reload_here()
	step(Vector2.DOWN)
	check(host.island_view and cell() == wu.voyage.ISLAND, "原路返岛")
	reload_here()
	go(48, 255, false, true)
	step(Vector2.UP)
	check(not host.island_view and cell() == wu.voyage.MAINLAND, "远洋返回大陆")
	pilot("洛阳驿")
	enter(287, 121, "8C")
	enter(23, 9, "9A")
	visit(479)
	select("是")
	drain()
	check(wu.active, "东征军议")
	leave()
	visit(wu.voyage.COURIER)
	pilot("柴桑", false)
	check(cell() == Vector2i(304, 215) and wu.voyage.patrol(), "柴桑正面航道")
	reload_here()
	wu.progress["02"] = true
	pilot("柴桑")
	check(wu.progress.has("ferried") and cell() == Vector2i(309, 214), "芦苇绕路")
	reload_here()
	verify_shore()
	finish()


func verify_shore():
	# 洛阳孟津附近找普通水岸，模拟旧档留船，按键和走路都不应上下船。
	var canal = ui.campaign.ferry.canal
	var start := Vector2i(280, 90)
	for x in range(270, 291):
		for y in range(80, 101):
			var water := Vector2i(x, y)
			if host.tile_flag(water) != 10 or water in wu.voyage.HARBORS.values():
				continue
			for d in STEPS:
				var shore: Vector2i = water + d
				if host.tile_flag(shore) not in range(8) or ui.campaign.ferry.outward.has(shore):
					continue
				wu.voyage.land(water, false, true)
				step(Vector2(d))
				check(canal.riding and cell() == water, "普通岸禁止下船")
				wu.voyage.land(shore, false, false)
				canal.moored = wu.center(water)
				step(-Vector2(d))
				check(not canal.riding and cell() == shore, "旧泊位不能走上船")
				host.facing[0] = -Vector2(d)
				check(not wu.voyage.action() and host.dest == host.pos, "普通岸不能确认唤船")
				wu.voyage.land(start, false, true)
				return
	check(false, "未找到普通水岸")
