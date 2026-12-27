extends "res://tools/battle/check_retreat_paths.gd"
## 取普通主线的章节末记录。窗口模式抓取禁退、初次失败、再退成功和返回地图。
## 使用与 check_retreat_paths 相同的撤退随机边界，不改队伍兵力、地图或战果。
var out := "res://build/fc2-run/retreat_view/"


func capture(label: String):
	if stop:
		return
	f.queue_redraw()
	for n in 4:
		await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	check(img.save_png(out.path_join(label + ".png")) == OK, "截图 " + label)
	print(
		"FRAME ",
		label,
		" ",
		cell(),
		" ",
		f.current.get("id", ""),
		" ",
		f.fight.result if label.ends_with("success") else f.fight.message
	)


func await_commands(group: int):
	pages()
	for n in 2000:
		if stop:
			return
		if ui.mode in [ui.Mode.SIEGE, ui.Mode.ENCOUNTER]:
			ui.advance(TICK)
		elif f.combat:
			check(f.fight.fixed == group, "战号 %d" % group)
			if f.current.id == "battle":
				return
			combat_turn(group)
		else:
			break
	check(false, "没有进入下令阶段")


func wait_return():
	for i in 500:
		if not f.combat or stop:
			break
		ui.advance(TICK)
	pages()
	check_field()


func run():
	launch()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	load_game(6)
	approach_fan()
	await_commands(41)
	if not stop:
		var first: bool = f.fight.round_no == 1
		check(first == f.fight.jp_orders, "样本中默认先受偷袭、日版出招首轮可下令")
		if first:
			combat_turn(41)
			await capture("41_failed")
			await_commands(41)
		combat_turn(41)
		ui.advance(59 * TICK)
		check(not ui.siege.lines().is_empty(), "樊城撤退提示已显示")
		await capture("41_success")
		wait_return()
		check(c.step == c.Five.Step.JINNANG and f.s.flags.done_41, "撤退后锦囊阶段")
	load_game(7)
	arrive_south()
	go(217, 288, true)
	action()
	await_commands(50)
	if not stop:
		var state: int = army.rng.state
		var before: int = f.fight.round_no
		f.combat_command(5)
		check(army.rng.state == state and before == f.fight.round_no and f.current.id == "battle", "单挑禁退")
		await capture("50_duel")
		fight(50)
	load_game(16)
	ambush_outward()
	go(153, 87)
	await_commands(101)
	if not stop:
		draw = 10
		attempts = 0
		f.move_cursor(5 - f.current.pos)
		await capture("101_menu")
		combat_turn(101)
		await capture("101_failed")
		await_commands(101)
		combat_turn(101)
		ui.advance(59 * TICK)
		check(not ui.siege.lines().is_empty(), "街亭撤退提示已显示")
		await capture("101_success")
		wait_return()
		check(cell() == Vector2i(153, 88) and not f.s.flags.get("done_101", false), "退到下一组前")
		app.refresh()
		print("JIETING ", app.pos, " ", app.spots, " ", app.walk_count)
		await capture("101_map")
	print("RETREAT VIEW checks=", checks, " status=", "FAIL" if stop else "PASS")
	quit(int(stop))
