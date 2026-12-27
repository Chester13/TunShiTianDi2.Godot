extends SceneTree
var host
var ui
var bad := 0
var count := 0


func _initialize():
	call_deferred("test")


func expect(ok: bool, why: String):
	count += 1
	if not ok:
		bad += 1
		print("FAIL ", why)


func update():
	ui.queue_redraw()
	for i in 2:
		await RenderingServer.frame_post_draw


# 检查本次动作送进音效总线的实际音频流，排除文字、按键和其他伴随声。
func played(since: int, id: int) -> int:
	var fx = host.sfx
	var n := 0
	while since != fx._turn:
		var player = fx.players[since]
		if player.stream == fx.clip(id) and player.bus == &"SFX":
			n += 1
		since = (since + 1) % fx.VOICES
	return n


func shot(label: String):
	if not "--shots" in OS.get_cmdline_user_args():
		return
	var dir := "res://build/chibi/"
	for option in OS.get_cmdline_user_args():
		if option.begins_with("--dir="):
			dir = "res://build/" + option.trim_prefix("--dir=") + "/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	expect(root.get_texture().get_image().save_png(dir + label + ".png") == OK, "capture " + label)


func test():
	host = load("res://game/main.tscn").instantiate()
	host.get_node("Music").settings_path = ""
	root.add_child(host)
	host.set_process(false)
	host.bgm.set_versions(false, "--enhanced-sfx" in OS.get_cmdline_user_args())
	host.front.xuzhou()
	host.front.change(host.front.Mode.FIELD)
	ui = host.front.field
	var stage = host.front.battlefield
	var b = ui.fight
	var army = ui.army
	army.rng.seed = 612
	army.reset()
	army.state.level = 45
	army.state.order = [8, 2, 3]
	army.state.advisor = 8
	for id in army.state.order:
		army.state.members[str(id)] = {"hp": army.maximum(id), "bag": []}
	for k in [84, 85, 86, 87, 106]:
		army.bag(8).append([k, 1, false])
	var packed: Array = army.bag(8).duplicate(true)
	expect(army.give(army.bag(8), 113) and army.used_slots(8) == 6, "two real books fill the pack")
	ui.clock = 3.
	ui.begin_combat(0x1c)
	await update()
	expect(stage.kind == 3 and not b.field_fire and not stage.burning.visible, "Chibi starts on water")
	expect(stage.deck.is_visible_in_tree() and stage.deck.ships.is_visible_in_tree(), "fleet before fire")
	expect(stage.light.get_shader_parameter("on_deck"), "plank floor")
	var deck = stage.deck
	expect(deck.rail.scale == Vector2(3, 3) and deck.boards.get_size() == Vector2(16, 16), "square FC pixels")
	# 两组兵器架逐格对照 0E 原图的 alpha，底座右方的透明边已裁掉。
	expect(
		deck.equipment.get_children().all(
			func(o): return o.texture.get_height() == 20 and o.texture.get_width() in [29, 45]
		),
		"only weapon racks and their shadows"
	)
	var tent: Image = preload("res://assets/maps/tiles/0e.png")
	var grid: Image = preload("res://assets/maps/grids/0e.png")
	for pair in [[Vector2i(11, 6), 3], [Vector2i(2, 4), 2]]:
		var width: int = pair[1] * 16 - 3
		var racks: Array = deck.equipment.get_children().filter(
			func(o): return o.texture.get_width() == width and o.scale.y > 0.
		)
		expect(not racks.is_empty(), "rack visible " + str(width))
		if racks.is_empty():
			continue
		var rack: Image = racks.back().texture.get_image()
		var exact := rack.get_height() == 20
		for y in rack.get_height():
			for x in rack.get_width():
				var id := grid.get_pixelv(pair[0] + Vector2i(x / 16, y / 16)).r8
				if rack.get_pixel(x, y).a != tent.get_pixel(id % 16 * 16 + x % 16, id / 16 * 16 + y % 16).a:
					exact = false
		expect(exact, "tent silhouette " + str(width))
	var raw: Image = preload("res://assets/battle/deck.png").get_region(Rect2i(0, 32, 16, 16))
	var rail: Image = deck.rail.texture.get_image()
	var same := rail.get_size() == Vector2i(80, 18)
	for y in rail.get_height():
		for x in rail.get_width():
			var sx: int = x if x < 4 else (4 + x % 4)
			if (rail.get_pixel(x, y).a == 0.) != (raw.get_pixel(sx, y + 3 if y < 6 else y - 2).r8 == 3):
				same = false
	expect(same, "post and crossbar silhouettes")
	expect(
		rail.get_pixel(1, 1).g > rail.get_pixel(1, 8).g and rail.get_pixel(1, 16).g > rail.get_pixel(1, 8).g,
		"brass cap and foot"
	)
	expect(
		deck.sill.texture.get_size() == Vector2(16, 4) and deck.stays.get_child_count() == 4, "sill and stays"
	)
	var link: Image = deck.stays.get_child(0).texture.get_image()
	var ship_art = preload("res://game/world/boat_frames.gd")
	var chain := ship_art.painted(ship_art.ANCHORED, 3)
	expect(link.get_data() == chain.get_data(), "original chain cutout")
	for extent in [480., 640., 840.]:
		deck.fit(extent)
		expect(
			(
				deck.rail.region_rect.size.x * deck.rail.scale.x >= extent * 2.
				and deck.rail.scale == Vector2(3, 3)
			),
			"tiles across resized viewport"
		)
	stage.fit()
	shot("deck")
	if "--preview" in OS.get_cmdline_user_args():
		stage.present(host, 3)
		await update()
		expect(not stage.deck.visible and not stage.light.get_shader_parameter("on_deck"), "ordinary water")
		shot("water")
		stage.present(host, stage.scene_for({}, b))
		b.field_fire = true
		await update()
		ui.clock += .7
		await update()
		shot("burning")
		print("PREVIEW ", count, " checks, failures ", bad)
		host.queue_free()
		await process_frame
		quit(bad)
		return
	expect(not b.story_item_allowed(b.sides[0][0], 113), "only Kongming")
	expect(army.bag(b.sides[0][0].id).is_empty(), "no shared book for other generals")
	expect(not b.story_item_allowed(b.sides[0].back(), 106), "wrong book")
	await book(113)
	expect(not b.field_fire and not stage.burning.visible, "Chibi book first")
	expect(army.state.key_items.is_empty() and army.bag(8) == packed, "secret book used, one free slot")
	expect(not b.story_item_allowed(b.sides[0].back(), 113), "secret book is consumed only once")
	expect(b.queue.size() == 15 + 15, "three volleys and 15 pages")
	await verify_pages("273", 5)
	for i in 15:
		if i == 5:
			await verify_pages("274", 6)
		var victim = b.sides[1][i % 5]
		var hp: int = victim.hp
		expect(b.step(), "battle wave")
		ui.timer = ui.action_duration() * .5
		ui.clock += .12
		await update()
		var arrow := i >= 5 and i < 10
		expect(
			b.cue == (0x25 if arrow else 0x30) and is_same(b.victim, victim) and victim.hp < hp, "wave %d" % i
		)
		expect(
			stage.fire.visible != arrow and stage.burning.visible and stage.deck.visible,
			"persistent flames %d" % i
		)
		if i == 0:
			var begin: float = ui.clock
			for tick in [0, 15, 16, 31, 32, 47, 48]:
				ui.clock = begin + tick / 60.
				await update()
				expect(stage.fire_phase == int(tick / 16) % 3, "palette %d" % tick)
				if tick == 31:
					shot("chibi_ignition")
		if arrow:
			expect(stage.weather.target == 5 + victim.slot, "arrow follows slot")
			if i == 7:
				shot("chibi_hit")
	await verify_pages("275", 4)
	expect(not b.step(), "round finished")
	ui.battle_root()
	await update()
	expect(stage.burning.visible and not stage.fire.visible, "field persists independently")
	expect(stage.deck.visible and stage.light.get_shader_parameter("on_deck"), "deck persists")
	shot("after_book")
	stage.present(host, 3)
	await update()
	expect(
		not stage.deck.visible and not stage.light.get_shader_parameter("on_deck"), "water resets after fire"
	)
	expect(
		not stage.weather.visible and stage.light.get_shader_parameter("east_wind") == Vector3.ZERO,
		"no wind after battle"
	)
	leave()
	host.hdr_enabled = false
	host.open_map(host.by_code["00"])
	host.place_test(200, 45)
	ui.begin_combat(0x70)
	await update()
	expect(
		b.field_fire and stage.kind == 0 and stage.burning.visible and not stage.deck.visible,
		"valley, no ships"
	)
	expect(not stage.rain_drops.visible, "dry before book")
	ui.clock += stage.KINDLE
	await update()
	shot("valley")
	expect(
		(
			not stage.burning.effect.get_shader_parameter("hdr")
			and not stage.light.get_shader_parameter("fire_hdr")
		),
		"HDR off"
	)
	await book(106)
	expect(b.field_fire, "fire before downpour")
	await verify_pages("722", 5)
	expect(not b.field_fire and stage.fire_phase == -1 and not stage.burning.visible, "book clears field")
	expect(not b.story_item_allowed(b.sides[0].back(), 106), "counter complete")
	expect(
		stage.units.all(func(unit): return unit.material.get_shader_parameter("fire_light") == 0.),
		"all reflected light ends with rain"
	)
	shot("valley_rain")
	expect(army.state.key_items.is_empty() and army.bag(8) == packed, "counter-book retained, pack unchanged")
	leave()
	# 博望坡单独准备未任命军师的孔明，使关羽留在伏兵预备队。
	army.state.advisor = 0
	ui.begin_combat(0x17)
	await update()
	expect(stage.kind == 2 and stage.fire_phase == -1, "Bowang starts in forest")
	for target in b.live(1):
		expect(
			b.step() and b.victim == target and b.changes.size() == 1 and b.large_fire,
			"Bowang individual fire"
		)
		expect(not b.field_fire, "no field fire during first wave")
	# 本测试的队伍已有两名伏兵。恢复关羽的候场状态，再验证第一次响应。
	b.sides[0].resize(1)
	var voice: int = host.sfx._turn
	expect(b.step() and b.story_page and not b.field_fire, "Bowang call before scenery")
	await update()
	expect(played(voice, 0x30) == 0, "no field fire sound over ambush speech")
	expect(not b.step() and b.field_fire, "Bowang after call")
	await update()
	await update()
	expect(played(voice, 0x30) == 1 and played(voice, 0x2f) == 1, "Bowang ignition and low drum once")
	expect(
		stage.burning.visible and stage.fire_phase == 0 and stage.light.get_shader_parameter("bowang_fire"),
		"Bowang original strip and distant flames"
	)
	expect(
		stage.burning.get_child_count() == stage.burning.fires.size() and not stage.deck.visible,
		"Bowang has no foreground embers or fleet"
	)
	for sprite in stage.burning.fires:
		if not sprite.visible:
			continue
		var half_height: float = 16. * sprite.scale.y
		expect(
			sprite.position.y - half_height >= 33. and sprite.position.y + half_height <= 105.,
			"Bowang within original fire band"
		)
	leave()
	ui.begin_combat(123)
	var u = b.sides[0][0]
	b.actor = u
	b.victim = b.sides[1][1]
	b.message = b.magic(u, b.victim, 5, true)
	play()
	await update()
	expect(
		stage.fire.visible and not b.field_fire and stage.fire_phase == -1 and not stage.burning.visible,
		"ordinary tactic only"
	)
	expect(stage.units[0].material.get_shader_parameter("fire_light") == 0., "no light leak")
	print("BATTLE FIELD FIRE ", count, " checks, failures ", bad)
	host.queue_free()
	await process_frame
	await process_frame
	quit(bad)


func verify_pages(code: String, total: int):
	var b = ui.fight
	var stage = host.front.battlefield
	for i in total:
		var page = b.queue[0]
		expect(page.get("story", "") == code and page.page == i, "page order")
		var voice: int = host.sfx._turn
		ui.timer = 0.
		ui.advance(.01)
		await update()
		await update()
		var water_sounds := int((code == "273" and i == 0) or (code == "722" and i in [0, 1]))
		var arrow_sounds := int((code == "273" and i == 3) or (code == "274" and i == 5))
		expect(
			played(voice, 0x31) == water_sounds and played(voice, 0x25) == arrow_sounds,
			"weather audio once " + code + "/" + str(i)
		)
		var translated: String = b.Dialogue.pages[code][i][2].replace("\n", "　")
		expect(b.story_page and b.message.ends_with(translated) and b.changes.is_empty(), "text " + code)
		var role: int = {
			"273": [0, 239, 239, 239, 239],
			"274": [135, 135, 135, 135, 135, 135],
			"275": [0, 0, 175, 135],
			"722": [0, 0, 135, 135, 135]
		}[code][i]
		expect(
			b.actor.get("id", 0) == role and (not role or b.actor.side == int(role != 239)), "speaker " + code
		)
		if translated.begins_with("："):
			expect(b.message.begins_with(b.army.who(role) + "："), "name " + code)
		var burning := code in ["274", "275"] or (code == "722" and i == 0)
		expect(b.field_fire == burning and not stage.fire.visible, "story field " + code)
		if code == "273" and i == 0:
			var rng: int = ui.army.rng.state
			ui.advance(.68)
			await update()
			expect(
				(
					stage.deck.crests.size() == 8
					and stage.deck.crests.all(
						func(wave): return wave.visible and wave.get_index() < stage.deck.rail.get_index()
					)
				),
				"waves behind rail"
			)
			var arrow := (
				preload("res://assets/characters/attack.png").get_region(Rect2i(874, 265, 7, 7)) as Image
			)
			expect(stage.weather.arrow.get_image().get_data() == arrow.get_data(), "arrow matches bow frame")
			for sample in [[8, 7, 29, 25, 0], [9, 13, 25, 31, 1], [9, 13, 41, 29, 2]]:
				var cut: Image = stage.weather.spray[sample[4]].get_image()
				var source: Dictionary = stage.tactics.clips[sample[0]]
				var water: Image = preload("res://tools/support/effect_reference.gd").pose(
					source.frames[1][sample[1]], source.moves[1][sample[1]], source.flip[1][sample[1]] != 0
				)
				for y in cut.get_height():
					for x in cut.get_width():
						expect(
							water.get_pixel(x + sample[2], y + sample[3]).a == cut.get_pixel(x, y).a,
							"water spray silhouette"
						)
			var drift: float = stage.weather.drift
			expect(stage.weather.gust > .85 and drift > 0. and not b.field_fire, "east wind before fire")
			expect(
				stage.weather.is_visible_in_tree() and stage.weather.get_index() < stage.units[0].get_index(),
				"spray behind units"
			)
			shot("chibi_wind")
			ui.clock = 0.
			await update()
			expect(is_equal_approx(stage.weather.drift, drift), "wind clock reset")
			ui.advance(.2)
			await update()
			expect(
				stage.weather.drift > drift and ui.army.rng.state == rng,
				"wind moves while awaiting input, no rolls"
			)
		if (code == "273" and i == 3) or (code == "274" and i == 5):
			ui.advance(.61)
			await update()
			expect(stage.weather.volley == code and stage.weather.visible, "volley on cue " + code)
			shot("chibi_arrows" if code == "273" else "chibi_ambush")
		if code == "273" and i == 4:
			expect(
				stage.weather.landings > .9 and not b.field_fire and b.changes.is_empty(),
				"ships light up before damage"
			)
			shot("chibi_ships")
		if code == "722" and i == 0:
			expect(
				b.rain_summoned and stage.fire_progress == 1. and stage.rain_strength == 0.,
				"rain starts from intact fire"
			)
			var rng_state: int = ui.army.rng.state
			ui.advance(.31)
			await update()
			expect(
				stage.light.get_shader_parameter("cloud_glint") > .95 and stage.rain_strength > 0.,
				"distant sky light"
			)
			var rain = stage.rain_drops
			expect(rain.is_visible_in_tree() and rain.modulate.a > 0. and rain.modulate.a < 1., "rain builds")
			expect(
				(
					rain.get_index() > stage.burning.get_index()
					and rain.get_index() < stage.units[0].get_index()
				),
				"rain behind units"
			)
			var wind: float = stage.light.get_shader_parameter("storm_drift")
			var time: float = rain.seconds
			shot("valley_cloud")
			ui.advance(.56)
			await update()
			expect(
				(
					stage.rain_strength == 1.
					and stage.burning.get_child_count() == stage.burning.fires.size()
					and b.field_fire
				),
				"no foreground embers in rain"
			)
			expect(
				(
					rain.modulate.a == 1.
					and rain.seconds > time
					and stage.light.get_shader_parameter("storm_drift") > wind
				),
				"rain and cloud motion during dialogue"
			)
			expect(ui.army.rng.state == rng_state, "rain cannot affect combat rolls")
			shot("valley_downpour")
		elif code == "722" and i == 1:
			expect(
				not b.field_fire and stage.burning.visible and stage.fire_progress == 1.,
				"damage ends before visual afterglow"
			)
			ui.advance(stage.DOUSE * .5)
			await update()
			expect(
				is_equal_approx(stage.fire_progress, .5) and stage.rain_strength > .95,
				"fire receding under clouds"
			)
			shot("valley_douse")
			ui.advance(stage.DOUSE * .65)
			await update()
			expect(
				not stage.burning.visible and stage.fire_progress == 0. and stage.rain_strength > 0.,
				"damp field before clearing"
			)
			expect(stage.rain_drops.visible and stage.rain_drops.modulate.a < 1., "rain thinning")
			shot("valley_wet")
			ui.advance(stage.CLEAR_SKY - stage.DOUSE)
			await update()
			expect(
				(
					stage.rain_strength == 0.
					and stage.fire_phase == -1
					and stage.light.get_shader_parameter("cloud_glint") == 0.
				),
				"natural light restored"
			)
			expect(not stage.rain_drops.visible, "rain stops without another key")
		expect(stage.burning.visible == burning, "settled fire " + code)
		var n: int = b.queue.size()
		ui.advance(10.)
		expect(n == b.queue.size() and ui.timer > 0., "manual page")
		var key := InputEventKey.new()
		key.keycode = KEY_Z
		key.pressed = true
		ui.input_event(key)
		expect(ui.timer == 0., "advance key")


func book(key: int):
	var b = ui.fight
	# 日版布阵把三人队中的军师放在末位，走真实的逐将指令，再单取用书行动。
	for unit in b.sides[0]:
		if unit.id == 8:
			break
		ui.combat_command(6)
	var reader = ui.chosen
	expect(reader.id == 8 and reader.slot == 2, "strategist deployment")
	ui.combat_command(4)
	var index: int = ui.army.bag_index(reader.id, key)
	expect(
		(
			ui.current.id == "consume"
			and ui.current.rows.size() == index + 1
			and ui.current.rows[index] == ui.army.item(key).name
		),
		"real book in last slot"
	)
	for button in [KEY_DOWN, KEY_DOWN, KEY_RIGHT] if index == 5 else [KEY_DOWN, KEY_DOWN]:
		var down := InputEventKey.new()
		down.keycode = button
		down.pressed = true
		ui.input_event(down)
	expect(ui.current.pos == index, "keyboard reaches carried book")
	await update()
	shot("chibi_carried" if key == 113 else "valley_carried")
	var voice: int = host.sfx._turn
	ui.accept()
	expect(played(voice, 0x34) == 0 and played(voice, 0x31) == 0, "no cast sound while choosing")
	expect(ui.army.bag_index(reader.id, key) == index, "choosing a command does not consume the book")
	var actions: Array = b.queue.filter(func(row): return is_same(row.unit, reader))
	expect(actions.size() == 1 and actions[0].cmd.k == key, "book via command")
	b.queue = actions
	voice = host.sfx._turn
	expect(ui.play_action(), "use item")
	expect(played(voice, 0x34) == 1, "one cast sound when reading")
	play()
	await update()
	ui.clock += .32
	await update()
	var stage = host.front.battlefield
	var illumination: Vector3 = stage.light.get_shader_parameter("book_light")
	expect(
		(
			stage.weather.caster == reader.slot
			and absf(illumination.z) > .9
			and (illumination.z > 0.) == (key == 113)
		),
		"book light follows user"
	)
	shot("chibi_book" if key == 113 else "valley_book")


func play():
	ui.pages.clear()
	ui.go("play", "", [], Callable())
	ui.timer = ui.action_duration() * .5


func leave():
	ui.combat = false
	host.front.change(host.front.Mode.FIELD)
