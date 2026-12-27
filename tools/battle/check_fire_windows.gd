extends "res://tools/battle/check_battle_field_fire.gd"
## 使用真实出战阵列、战斗队列和窗口。剧情入场及援军对白另见 check_fire_scenes。
var stage
var b
var casts := 0
var strikes := 0


func prepare(group: int):
	var army = ui.army
	army.reset()
	army.state.level = 55
	army.state.chapter = 6
	army.state.order = [8, 2, 3, 11, 87]
	army.state.advisor = 0
	match group:
		12:
			army.state.chapter = 2
			army.state.order = [2, army.LADY]
		23:
			army.state.chapter = 3
			army.state.order = [8, 11]
		28:
			army.state.chapter = 4
		67:
			army.state.order = [3, 87, 124, 123]
		71:
			army.state.order = [3, 87, 124, 123, 11]
		80:
			army.state.order = [3, 102, 87, 123, 11]
		95:
			army.state.order = [102, 87, 123, 11, 4]
		112, 117:
			army.state.order = [8, 11, 123, 102, 5]
	for id in army.state.order:
		army.state.members[str(id)] = {"hp": army.maximum(id), "wear": [], "bag": []}
	ui.clock = 3.
	ui.begin_combat(group)
	ui.pages.clear()
	ui.go("play", "", [], Callable())
	b.queue.clear()


func verify_flame(slot: int, large: bool, label: String):
	await update()
	expect(stage.fire.is_visible_in_tree(), label + " visible")
	var lit := []
	for i in stage.fire.flames.size():
		var sprite: Sprite2D = stage.fire.flames[i]
		if not sprite.is_visible_in_tree():
			continue
		lit.append(i)
		var frame: int = stage.fire.frames.find(sprite.texture, 10 if large else 0)
		expect(frame >= 0 and (frame >= 10) == large, label + " original frames " + str(frame))
	expect(lit == [slot], label + " fire slots " + str(lit))


func field(group: int, side: int):
	prepare(group)
	await update()
	ui.clock += 2.
	await update()
	var expected: Array = b.live(side).map(func(u): return u.slot + side * 5)
	expect(not expected.is_empty() and b.ended == "", "roster " + str(group))
	var first := true
	for slot in expected:
		var label := "field_%03d_%d" % [group, slot]
		expect(ui.play_action(), label + " turn")
		expect(b.actor.is_empty() and b.cue == 0x30 and b.effect_id() == 2, label + " large fire")
		expect(b.changes.keys() == [slot] and b.changes[slot] < 0, label + " loss")
		expect(is_equal_approx(ui.timer, ui._clip_duration(79. / 60.)), label + " clip")
		ui.timer *= .5
		ui.clock += .66
		await verify_flame(slot, true, label)
		expect(stage.burning.visible == (group not in [23, 67]), label + " scene")
		if first:
			shot(label)
			first = false
		strikes += 1
		if b.ended:
			break
	leave()


func ordinary(side: int, k: int):
	prepare(28)
	var u: Dictionary = b.sides[side][0]
	var v: Dictionary = b.sides[1 - side][0]
	var label := "cast_%d_%d" % [side, k]
	# 让双方在相同条件下走实战命中判定。此处只核对成功演出的阵位和原画帧。
	u.iq = 255
	v.iq = 20
	var cmd: Dictionary = b.choice("spell", v, k)
	cmd.prepaid = true
	for attempt in 8:
		b.queue = [{"unit": u, "cmd": cmd}]
		expect(ui.play_action(), label + " cast")
		if b.spell_success:
			break
	expect(b.spell_success and b.playback.effect_begin >= 0, label + " hit")
	var middle: int = (b.playback.effect_begin + b.playback.effect_end) / 2
	for tick in range(1, b.playback.ticks + 1):
		ui.timer = ui.action_duration() * (1. - float(tick) / b.playback.ticks)
		if ui.playback_tick() >= middle:
			break
	await verify_flame(v.slot + v.side * 5, k >= 3, label)
	expect(not b.field_fire and not stage.burning.visible and stage.deck.visible, label + " no book effect")
	shot(label)
	casts += 1
	leave()


func empty_chibi():
	prepare(28)
	var caster: Dictionary = b.sides[0][0]
	expect(caster.id == 8 and ui.army.give(ui.army.bag(8), 113), "holder")
	for enemy in b.sides[1]:
		enemy.hp = 1
	b.queue = [{"unit": caster, "cmd": b.choice("item", {}, 113)}]
	var n := 0
	for step in 40:
		if b.ended or not b.step():
			break
		if b.cue not in [0x30, 0x25]:
			continue
		play()
		ui.clock += .35
		var slot := 5 + n % 5
		if n < 5 or n >= 10:
			await verify_flame(slot, true, "chibi " + str(n))
			if n == 10:
				shot("chibi_empty")
		else:
			await update()
			expect(not stage.fire.visible and stage.weather.target == slot, "empty arrow " + str(n))
		n += 1
	expect(n == 15 and b.ended == "pursuit" and b.live(1).is_empty(), "complete volleys")
	leave()


func test():
	host = load("res://game/main.tscn").instantiate()
	host.get_node("Music").settings_path = ""
	root.add_child(host)
	host.set_process(false)
	host.front.xuzhou()
	host.front.change(host.front.Mode.FIELD)
	ui = host.front.field
	stage = host.front.battlefield
	b = ui.fight
	ui.army.rng.seed = 612
	for group in [12, 23, 67, 71, 80, 95, 112, 117]:
		await field(group, 0 if group in [12, 71, 95, 112] else 1)
	for side in 2:
		for k in range(1, 6):
			await ordinary(side, k)
	await empty_chibi()
	print("FIRE WINDOWS ", count, " checks, hits ", strikes, ", spells ", casts, ", failures ", bad)
	host.queue_free()
	await process_frame
	quit(int(bad > 0))
