extends "res://tools/ui/check_fc_commands.gd"

var pad
const Options = preload("res://game/ui/field_options.gd")
const STYLE = Options.Option.TOUCH_STYLE
const DIRS = [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT]


func point(i: int) -> Vector2:
	if i >= 4:
		return pad._center(pad._keys[i])
	return pad._center(pad._pad) + DIRS[i] * pad._pad_unit * 125.


func finger(i: int, down: bool, id := 0):
	var e := InputEventScreenTouch.new()
	e.index = id
	e.position = point(i)
	e.pressed = down
	app._input(e)


func tap(i: int):
	finger(i, true)
	finger(i, false)


func screen_tap(at: Vector2):
	for down in [true, false]:
		var event := InputEventScreenTouch.new()
		event.pressed = down
		event.position = at
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await process_frame


func check_style(label: String):
	check(field.option(STYLE) == ["虚拟摇杆样式", label], "menu style " + label)
	check(pad.visible == (label != "隐藏"), "visibility " + label)
	if pad.visible:
		check(pad._pad.cross == (label == "十字键"), "control shape " + label)


func geometry() -> Array:
	var result := [pad._unit, pad._pad_unit]
	for node in [pad._pad, pad._keys[4], pad._keys[5]]:
		result.append([node.position, node.size, node.scale])
	return result


func check_full_size(expected: Array, label: String):
	if geometry() != expected:
		print(label, " expected ", expected, " got ", geometry())
	check(geometry() == expected, label + " same scale, center, touch radius as field")
	for i in 6:
		check(pad._hit(point(i)) == i, label + " hit " + str(i))
		var ink: Color = pad.IDLE_COLOR
		var reading: bool = ui.mode in [ui.Mode.COMMAND, ui.Mode.BOOK] and not field.combat
		if i >= pad.A and reading:
			ink.a *= pad.MENU_OPACITY
		check(pad._keys[i].modulate.is_equal_approx(ink), label + " idle " + str(i))
	check(
		is_equal_approx(
			pad._pad.modulate.a,
			pad.MENU_OPACITY if ui.mode in [ui.Mode.COMMAND, ui.Mode.BOOK] and not field.combat else 1.
		),
		label + " overlay opacity"
	)


func check_drop_controls():
	var original := geometry()
	field.combat_command(3)
	tap(pad.A)
	check(field.current.id == "inspect" and field.current.extra.has("drops"), "inspect from touch")
	check(geometry() == original and pad._pad.modulate.a < 1., "read enemy without moving controls")
	for i in 6:
		check(pad._hit(point(i)) == i, "inspect hit " + str(i))
	for i in [pad.A, pad.B]:
		check(pad._keys[i].modulate.a < pad.IDLE_COLOR.a, "dim button " + str(i))
	tap(1)
	await wait_release()
	check(field.current.pos == 1, "inspect next enemy")
	tap(pad.B)
	check(field.current.id == "target" and pad._pad.modulate.a == 1., "leave enemy detail")
	check_full_size(original, "restore after enemy detail")
	tap(pad.B)
	check(field.current.id == "battle", "return from inspecting enemies")


func check_shop_taps():
	if DisplayServer.get_name() == "headless":
		return
	var original := geometry()
	var style: int = field.touch_style
	var swap: bool = field.swap_touch_ab
	var snapshot: Dictionary = party.state.duplicate(true)
	for preset in [[Options.TouchStyle.DISC, false], [Options.TouchStyle.CROSS, true]]:
		field.touch_style = preset[0]
		field.swap_touch_ab = preset[1]
		ui.refresh_touch()
		var before := geometry()
		party.state = snapshot.duplicate(true)
		field.s.gold = 16000
		field.service({"lines": [0x49]})
		await RenderingServer.frame_post_draw
		check_full_size(before, "shop")
		var tabs := [Vector2.ZERO, Vector2.ZERO]
		for area in field.areas:
			if area[1] == field.MenuInput.Hit.MARKET_TAB:
				tabs[area[2]] = field.get_global_transform() * area[0].get_center()
		check(not Vector2.ZERO in tabs, "market buttons drawn")
		if Vector2.ZERO in tabs:
			field.close()
			break
		for i in [1, 0]:
			check(pad._hit(tabs[i]) == pad.NONE, "shop label clear of virtual button " + str(i))
			await screen_tap(tabs[i])
			await RenderingServer.frame_post_draw
			check(field.current.get("id") == ("packs" if i else "offers"), "tap shop label " + str(i))
		if field.current.get("id") == "offers":
			var gold: int = field.s.gold
			var k: int = field.current.extra.goods[0]
			var price: int = party.item(k).price
			var id: int = field.s.order[0]
			var stock: Array = field.s.armory.duplicate(true)
			var previous: int = party.worn(id, party.slot(k))
			var count: int = party.bag(id).size()
			tap(4)
			check(field.current.id == "members", "shop A still selects product")
			choose(0)
			await RenderingServer.frame_post_draw
			check(
				field.current.id == "confirm" and field.current.rows == ["是", "否"] and field.current.pos == 0,
				"confirm defaults to buy"
			)
			check(pad._hit(tabs[1]) == pad.NONE, "second choice clear of touch controls")
			tap(5)
			check(
				field.current.get("id") == "members" and field.s.gold == gold,
				"touch cancel returns exactly one level"
			)
			tap(5)
			check(field.current.get("id") == "offers", "shop B still goes back")
			tap(4)
			tap(4)
			await RenderingServer.frame_post_draw
			await screen_tap(tabs[1])
			check(field.current.id == "offers" and field.s.gold == gold - price, "tap no buys once")
			check(
				(
					party.worn(id, party.slot(k)) == previous
					and party.bag(id).size() == count + 1
					and party.bag(id).back()[0] == k
				),
				"tap no carries purchased gear"
			)
			tap(4)
			tap(4)
			await RenderingServer.frame_post_draw
			check(
				field.current.id == "confirm" and field.current.pos == 0,
				"reopen after no still defaults to yes"
			)
			field.advance(2.)
			await snap("shop_confirm_" + str(field.touch_style))
			await screen_tap(tabs[0])
			check(
				(
					field.current.id == "offers"
					and field.s.gold == gold - 2 * price
					and party.worn(id, party.slot(k)) == k
				),
				"tap yes equips once"
			)
			check(field.s.armory == stock, "touch transactions leave stock alone")
		field.close()
		check(pad._down == 0 and pad._fingers.is_empty(), "shop touch released")
	party.state = snapshot
	field.touch_style = style
	field.swap_touch_ab = swap
	ui.refresh_touch()
	check(geometry() == original, "restore controls after shop")


func tap_inventory_area(code: int, index: int):
	await RenderingServer.frame_post_draw
	for area in field.areas:
		if area[1] != code or area[2] != index:
			continue
		var r: Rect2 = area[0]
		# 实际发出一对原生按下和松开事件。
		for factor in [.73, .23, .89, .11, .5]:
			var pt: Vector2 = (
				field.get_global_transform() * Vector2(r.position.x + factor * r.size.x, r.get_center().y)
			)
			if pad._captures(pt, pad._hit(pt)):
				continue
			await screen_tap(pt)
			return
	check(false, "no direct inventory touch point " + str([code, index]))


func check_list_taps():
	if DisplayServer.get_name() == "headless":
		return
	var previous: Dictionary = party.state.duplicate(true)
	var command: int = field.command
	for k in range(8, 43):
		party.stash(k, 2)
	var stock: int = party.state.order.size() + 1
	for style in [Options.TouchStyle.DISC, Options.TouchStyle.CROSS]:
		field.touch_style = style
		field.open_commands()
		choose(1)
		choose(0)
		await RenderingServer.frame_post_draw
		var second: Rect2 = field.areas[1][0]
		var pt: Vector2 = field.get_global_transform() * second.get_center()
		check(not pad._captures(pt, pad._hit(pt)), "second member reachable at center")
		var saved_order: Array = field.s.order.duplicate()
		await screen_tap(pt)
		check(
			field.current.extra.placed == [saved_order[1]] and field.s.order == saved_order,
			"tap stages exactly one member"
		)
		tap(5)
		check(
			field.current.id == "order" and field.current.extra.waiting == saved_order, "cancel undoes pick"
		)
		field.close()
		field.open_commands()
		choose(3)
		await tap_inventory_area(field.MenuInput.Hit.BAG_GROUP, stock)
		check(field.current.id == "bag" and field.current.pos == 0, "tap stock once without turning page")
		tap(1)
		tap(2)
		tap(5)
		check(field.current.id == "packs" and field.current.pos == stock, "back to stock")
		await tap_inventory_area(field.MenuInput.Hit.BAG_GROUP, stock)
		check(field.current.id == "bag" and field.current.pos == 11, "one touch restores exact page and row")
		field.close()
		field.service({"lines": [0x49]})
		key(KEY_RIGHT)
		await tap_inventory_area(field.MenuInput.Hit.BAG_GROUP, stock)
		check(field.current.id == "bag" and field.current.pos == 0, "shop inventory starts at top")
		await RenderingServer.frame_post_draw
		for area in field.areas:
			if area[1] != field.MenuInput.Hit.BAG_PAGE:
				continue
			var arrow: Vector2 = (
				field.get_global_transform() * Vector2(560 if area[2] == 1 else 411, area[0].get_center().y)
			)
			check(not pad._captures(arrow, pad._hit(arrow)), "shop page arrow outside B and pad")
		await tap_inventory_area(field.MenuInput.Hit.BAG_PAGE, 1)
		check(field.current.id == "bag" and field.current.pos == 10, "tap sale pager once, no B press")
		field.close()
	party.state = previous
	field.command = command
	field.touch_style = Options.TouchStyle.DISC
	ui.refresh_touch()


func check_fixed_dialogue_layout():
	var original := geometry()
	ui.box.present("请问，可否同行？", "", null)
	ui.box.show()
	check(geometry() == original, "controls stay fixed when dialogue opens")
	ui.box.layout()
	check(geometry() == original, "controls stay fixed during dialogue layout")
	ui.box.offer_choice()
	check(geometry() == original, "controls stay fixed when choices appear")
	for i in [pad.A, pad.B]:
		check(pad._hit(point(i)) == i, "dialogue key " + str(i))
	ui.box.hide()
	check(geometry() == original, "controls stay fixed after conversation")


func wait_release():
	# 轻触方向保留一次采样。截图有时在帧尾返回，等下一帧的 _process 确实跑完。
	await process_frame
	await process_frame
	check(pad._down == 0 and pad._fingers.is_empty(), "all released after pulse")


func directions(cross: bool):
	check_style("十字键" if cross else "圆盘")
	# 截图回调在绘制后，先对齐到主场景采样前再注入轻触。
	await process_frame
	for i in 4:
		tap(i)
		check(app.walking_direction() == DIRS[i], "direction " + str(i))
		await process_frame
		check(app.walking_direction() == Vector2.ZERO, "one tick")
	var origin: Vector2 = pad._center(pad._pad)
	var emulated := InputEventScreenTouch.new()
	emulated.device = InputEvent.DEVICE_ID_EMULATION
	emulated.position = origin
	emulated.pressed = true
	check(not pad.capture(emulated) and pad._down == 0, "only native touches")
	var corner: Vector2 = origin + Vector2(110, -100) * pad._pad_unit
	check(pad._hit(corner) == (-1 if cross else 1), "direct press respects empty corners")
	check(pad._hit(corner, 0) == 1, "can slide across adjacent keys")
	check(
		pad._hit(origin) == -1 and pad._hit(origin + Vector2.UP * pad._pad_unit * 250., 0) == -1,
		"neutral and outside"
	)
	check(
		pad._button(12, origin, true, false) and app.walking_direction() == Vector2.ZERO,
		"thumb resting in center"
	)
	pad._drag(12, point(0))
	check(app.walking_direction() == Vector2.UP, "slide out of center")
	pad._drag(12, origin)
	check(app.walking_direction() == Vector2.ZERO, "return to center")
	pad._release(12)
	finger(3, true)
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = point(1)
	app._input(drag)
	check(app.walking_direction() == Vector2.RIGHT, "slide right")
	await process_frame
	check(app.walking_direction() == Vector2.RIGHT, "hold right")
	if cross:
		await snap("cross_held")
	finger(1, false)
	check(app.walking_direction() == Vector2.ZERO, "stop")
	finger(2, true)
	key(KEY_F1)
	check(not pad.visible and pad._down == 0 and pad._fingers.is_empty(), "hide releases held direction")
	finger(2, false)
	key(KEY_F1)
	check(app.walking_direction() == Vector2.ZERO and pad._pad.cross == cross, "restore same layout at rest")


func check_attract(opening: Array):
	var title = ui.title_screen
	var initial = field.touch_style
	var former_a := point(4)
	for at in [former_a, pad._center(pad._pad), Vector2(root.size) * .5]:
		title.cursor = 1
		ui.advance((title.IDLE_TICKS + 800.) / 60.)
		check(ui.mode == ui.Mode.ATTRACT and not pad.visible, "idle roll clears controls")
		check(field.touch_style == initial, "idle keeps control preference")
		if at == former_a:
			await snap("title_roll")
		await screen_tap(at)
		check(ui.mode == ui.Mode.MENU and title.cursor == 1, "single tap only returns from roll " + str(at))
		check(pad.visible and pad._fingers.is_empty() and geometry() == opening, "restore original controls")
	title.cursor = 0
	ui.advance((title.IDLE_TICKS + 800.) / 60.)
	var stick := InputEventJoypadMotion.new()
	stick.axis = JOY_AXIS_LEFT_X
	stick.axis_value = .95
	app._input(stick)
	check(ui.mode == ui.Mode.MENU and title.cursor == 0, "stick returns from roll")
	stick.axis_value = 0.
	app._input(stick)
	check_full_size(opening, "return from idle")


func run():
	shots = "--shots" in OS.get_cmdline_user_args()
	out_folder = "res://build/touch_style/"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			out_folder = arg.trim_prefix("--output=")
	if shots:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_folder))
	AudioServer.set_bus_mute(0, true)
	load_game()
	await process_frame
	pad = ui.touch
	if "--touch-controls" in OS.get_cmdline_user_args():
		check(pad.visible, "force visible on launch")
	if not pad.visible:
		key(KEY_F1)
	check_style("圆盘")
	var phone := preload("res://game/rendering/mobile_surface.gd").enabled()
	var opening := geometry()
	await screen_tap(point(4))
	check(ui.mode == ui.Mode.MENU, "touch confirm only once")
	check_full_size(opening, "main menu")
	await check_attract(opening)
	await screen_tap(point(4))
	check(ui.mode == ui.Mode.PROLOGUE, "A starts opening directly")
	check_full_size(opening, "prologue")
	tap(5)
	check(ui.mode == ui.Mode.PROLOGUE and ui.title_screen.opening.row == 0, "B keeps prologue")
	preload("res://tools/support/dialogue_steps.gd").opening(ui)
	tap(5)
	check(
		ui.mode == ui.Mode.TALK and ui.page == 0 and ui.portrait.accessibility_name == "皇帝",
		"B keeps audience"
	)
	preload("res://tools/support/dialogue_steps.gd").talk(ui)
	check(ui.mode == ui.Mode.FIELD and not ui.box.visible, "A finishes audience")
	ui.xuzhou()
	ui.change(ui.Mode.FIELD)
	party.reset()
	await snap("field")
	await directions(false)
	var full_size := geometry()
	await check_shop_taps()
	await check_list_taps()
	check_fixed_dialogue_layout()
	if phone:
		check(full_size == opening, "phone field unchanged since title")
		var view := Vector2(root.size)
		var span: float = pad.DESIGN * pad._unit
		check(span >= minf(view.x * .25, view.y * .45), "enlarged mobile controls")
		check(point(4).distance_to(point(5)) > 2. * pad.KEY_RADIUS * 1.22 * pad._unit, "separate A/B hits")
		for i in [4, 5]:
			var radius: float = pad.KEY_RADIUS * 1.22 * pad._unit
			check(Rect2(Vector2.ZERO, view).grow(-radius).has_point(point(i)), "A/B on screen")
		var rim: float = pad.PAD_RADIUS * 1.12 * pad._pad_unit
		check(Rect2(Vector2.ZERO, view).grow(-rim).has_point(pad._center(pad._pad)), "whole pad on screen")
	field.mapping = field.mapping.duplicate()
	field.mapping[5] = KEY_V
	tap(5)
	check(field.current.get("id") == "root", "B after remap")
	choose(7)
	choose(1)
	check(pad.layout == pad.Layout.MENU, "settings navigation")
	check_full_size(full_size, "settings")
	pad.configure(field.touch_style, field.swap_touch_ab, pad.Layout.FIELD)
	pad.configure(field.touch_style, field.swap_touch_ab, pad.Layout.MENU)
	check_full_size(full_size, "return to dialogue layout")
	field.prefs = "user://test_controls_%d.cfg" % OS.get_process_id()
	check(
		field.current.rows.slice(-3) == [STYLE, Options.Option.SWAP_TOUCH, Options.Option.TOUCH_LAYOUT],
		"touch settings grouped together"
	)
	field.current.pos = field.current.rows.find(STYLE)
	field.queue_redraw()
	await snap("options_disc")
	var anchor := point(4)
	await screen_tap(point(1))
	check_style("十字键")
	check(
		pad._down == 0 and pad._fingers.is_empty() and point(4) == anchor,
		"switch on press clears hold, keeps A"
	)
	await snap("options_cross")
	await screen_tap(point(4))
	check_style("隐藏")
	await snap("options_hidden")
	key(KEY_LEFT)
	check_style("十字键")
	key(KEY_RIGHT)
	check_style("隐藏")
	key(KEY_RIGHT)
	check_style("圆盘")
	key(KEY_LEFT)
	check_style("隐藏")
	key(KEY_LEFT)
	check_style("十字键")
	var device := InputEventJoypadButton.new()
	device.pressed = true
	device.button_index = JOY_BUTTON_DPAD_LEFT
	app._input(device)
	check_style("圆盘")
	device.button_index = JOY_BUTTON_DPAD_RIGHT
	app._input(device)
	check_style("十字键")
	field.current.pos = field.current.rows.find(18)
	field.queue_redraw()
	await snap("options")
	var a := point(4)
	choose(field.current.rows.find(18))
	check(point(5) == a and field.swap_touch_ab, "swap")
	var cfg := ConfigFile.new()
	check(
		(
			cfg.load(field.prefs) == OK
			and cfg.get_value("ui", "swap_touch_ab", false)
			and cfg.get_value("ui", "virtual_buttons", false)
		),
		"preferences saved"
	)
	check(cfg.get_value("ui", "touch_style", -1) == Options.TouchStyle.CROSS, "cross saved")
	choose(field.current.rows.find(18))
	key(KEY_F1)
	check(not pad.visible, "hide")
	check(
		(
			cfg.load(field.prefs) == OK
			and not cfg.get_value("ui", "virtual_buttons", true)
			and cfg.get_value("ui", "touch_style", -1) == Options.TouchStyle.CROSS
		),
		"hidden remembers cross"
	)
	field.touch_style = Options.TouchStyle.DISC
	field.load_prefs()
	ui.refresh_touch()
	check_style("隐藏")
	finger(0, true)
	finger(1, true, 1)
	check(pad.visible and app.walking_direction() == Vector2.ZERO, "two fingers restore without stepping")
	check_style("十字键")
	finger(0, false)
	finger(1, false, 1)
	key(KEY_F1)
	check(not pad.visible, "F1 disable")
	key(KEY_F1)
	check(pad.visible, "F1 enable")
	check_style("十字键")
	for old in [true, false]:
		cfg.clear()
		cfg.set_value("ui", "virtual_buttons", old)
		check(cfg.save(field.prefs) == OK, "legacy fixture")
		field.load_prefs()
		ui.refresh_touch()
		check_style("圆盘" if old else "隐藏")
	cfg.set_value("ui", "virtual_buttons", true)
	cfg.set_value("ui", "touch_style", "invalid")
	check(cfg.save(field.prefs) == OK, "unknown style fixture")
	field.load_prefs()
	ui.refresh_touch()
	check_style("圆盘")
	choose(field.current.rows.find(STYLE))
	check_style("十字键")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(field.prefs))
	field.prefs = ""
	field.listening = 2
	tap(4)
	check(field.listening == 2, "A cannot bind")
	tap(5)
	check(field.listening == -1, "B exits binding")
	tap(5)
	tap(5)
	tap(5)
	check(ui.mode == ui.Mode.FIELD, "close menus")
	await snap("cross")
	await directions(true)
	check_full_size(full_size, "cross field")
	check_fixed_dialogue_layout()
	for id in [8, 7]:
		ui.campaign.roster.join(id)
	b = field.fight
	ui.campaign.step = -1
	field.begin_combat(7)
	rush_fixture()
	check(pad.layout == pad.Layout.BATTLE, "battle navigation")
	check_full_size(full_size, "cross battle")
	await check_drop_controls()
	await snap("battle")
	finger(2, true)
	check(field.current.pos == 2, "battle down")
	pad._process(0.37)
	check(field.current.pos == 4, "full-size battle repeat")
	finger(2, false)
	tap(2)
	await process_frame
	check(field.current.pos == 0, "wrap back to attack")
	key(KEY_F1)
	check_style("隐藏")
	key(KEY_F1)
	check_style("十字键")
	check_full_size(full_size, "battle restore")
	finger(1, true)
	check(field.current.pos == 1, "right selects rush")
	finger(4, true, 1)
	check(field.rush, "second finger A")
	finger(4, false, 1)
	finger(1, false)
	tap(5)
	check(field.stopping_rush and not field.rush, "B cancels")
	await wait_release()
	await snap("cancel")
	check_full_size(full_size, "cross playback")
	for i in 14:
		if field.current.id != "play":
			break
		field.advance(3.)
	check(field.current.id == "battle" and b.round_no == 2, "return to battle menu")
	finger(0, true)
	pad._notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	check(pad._down == 0, "release when focus lost")
	field.end_combat()
	check(ui.mode == ui.Mode.FIELD and pad.layout == pad.Layout.FIELD, "back from battle")
	check_full_size(full_size, "after battle")
	tap(5)
	choose(7)
	choose(1)
	field.current.pos = field.current.rows.find(STYLE)
	key(KEY_LEFT)
	check_style("圆盘")
	for i in 3:
		tap(5)
	check_full_size(full_size, "round field")
	field.begin_combat(7)
	rush_fixture()
	check_style("圆盘")
	check_full_size(full_size, "round battle")
	await check_drop_controls()
	await snap("battle_disc")
	tap(2)
	tap(4)
	check(field.current.id == "spell", "battle submenu")
	await wait_release()
	check_full_size(full_size, "round tactics")
	tap(5)
	check(field.current.id == "battle", "return from tactics")
	print("TOUCH ", checks, " checks, ", failed, " failures")
	app.queue_free()
	await process_frame
	quit(int(failed > 0))
