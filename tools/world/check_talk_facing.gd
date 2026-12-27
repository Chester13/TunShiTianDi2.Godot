extends "res://tools/check_chapter_one.gd"


## 在袁术左右两侧交谈，覆盖正常翻页和取消对白，逐帧核对进入战斗前的地图角色。
func run():
	shots = DisplayServer.get_name() != "headless"
	output = "res://build/talk_facing/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
	AudioServer.set_bus_mute(0, true)
	app = load("res://game/main.tscn").instantiate()
	app.get_node("Music").settings_path = ""
	root.add_child(app)
	app.set_process(false)
	ui = app.front
	ui.field.records.folder = "user://qa_talk_facing"
	c = ui.campaign
	f = ui.field
	army = f.army
	f.fast_text = true
	c.new_game()
	f.s.flags.chapter_one = Step.YUAN_SHU
	for direction in [Vector2.RIGHT, Vector2.LEFT]:
		app.open_map(app.by_code["04"])
		var actor = app.people.by_role(0x13)
		check(actor != null and actor.face == Vector2.DOWN, "original spawn facing")
		app.pos = actor.cell - direction * 16
		app.form_up(direction)
		ui.change(ui.Mode.FIELD)
		key(KEY_Z)
		check(ui.mode == ui.Mode.TALK and actor.face == -direction, "talk from side")
		if direction == Vector2.RIGHT:
			await snap("yuan_shu_talk")
		else:
			key(KEY_X)
			check(ui.mode == ui.Mode.TALK and actor.face == -direction, "B keeps the pre-battle dialogue")
		pages()
		check(ui.mode == ui.Mode.ENCOUNTER and app.people.speaker == null, "start encounter")
		if direction == Vector2.RIGHT:
			await snap("yuan_shu_transition")
		for i in 66:
			check(actor.face == -direction, "facing during wipe frame " + str(i))
			ui.advance(1. / 60.)
		check(f.combat and f.fight.fixed == 2, "correct battle")
		f.combat = false
		f.pages.clear()
		ui.change(ui.Mode.FIELD)
	print("TALK FACING ", checks, " checks, ", failures, " failures")
	quit(int(failures > 0))
