extends SceneTree
## 用实战行动队列走完五人突袭。计时从偷袭提示开始，到首个可用的我方菜单。
## --baseline 只采集修订前的参照值。两次运行必须使用相同的巡逻队、攻击结果和随机数。
var host
var front
var f
var b
var army
var checks := 0
var failures := 0
var baseline := false
var picked := 0
var reference := {}
var trace := []
var shots := ""


func _initialize():
	call_deferred("run")


func check(ok: bool, label: String):
	checks += 1
	if not ok:
		failures += 1
		if failures < 12:
			printerr("FAIL ", label)


func setup_encounter(seed_value: int, group: int):
	army.reset()
	army.state.chapter = 2
	army.state.level = 28
	army.state.order = [2, 3, 1, 8, 11]
	army.state.form = 0
	army.state.advisor = 0
	for id in army.state.order:
		army.state.members[str(id)] = {"hp": army.maximum(id), "bag": [], "wear": []}
	army.rng.seed = seed_value
	f.rush = false
	f.stopping_rush = false
	f.fast = false
	b.jp_orders = false
	b.start(army, group, 0)


func patrol_seed() -> int:
	# 只挑实际能摇到的组合。选五个普通命中，方便分离闪避、暴击和战败报告的时间。
	for n in range(1, 10001):
		setup_encounter(n, b.RANDOM_ENCOUNTER)
		if b.sides[1].size() != 5 or b.sides[1][0].id < 251 or b.opening(b.rand(64)) != b.Opening.ENEMIES:
			continue
		b.turn(true)
		var count := 0
		for i in 5:
			if (
				not b.step()
				or b.strikes.size() != 1
				or b.is_critical(b.strikes[0].x)
				or b.strikes[0].x == 0x3d
			):
				break
			count += 1
		if count == 5 and b.live(0).size() == 5:
			return n
	return -1


func press_a(down: bool):
	var pad = front.touch
	var ev := InputEventScreenTouch.new()
	ev.index = 3
	ev.position = pad._center(pad._keys[pad.A])
	ev.pressed = down
	host._input(ev)


func measure(rate: int, mode: String):
	setup_encounter(picked, b.RANDOM_ENCOUNTER)
	f.fast = mode == "quick"
	b.jp_orders = mode == "jp"
	var opening: int = b.opening(b.rand(64))
	check(opening == b.Opening.ENEMIES, "real patrol surprise")
	f.opening_turn(opening, PackedInt32Array([27, 78, 129, 139]))
	check(f.current.id == "play" and b.queue.size() == 5, "opening")
	if mode == "hold":
		press_a(true)
	check(front.touch.held(4) == (mode == "hold"), "touch A")
	var frames := 0
	var first := -1
	var moves := []
	var each := []
	var stamps := []
	var p = b.playback
	var sound_count := 0
	var previous_slot := -1
	var prev := -1
	var start := 0
	var hit := -1
	var loss := -1
	var dmg_frames := 0
	var step := -1
	while f.current.id == "play" and frames < 40 * rate:
		if not b.actor.is_empty():
			if b.actor.slot != previous_slot:
				if previous_slot >= 0:
					each.append(frames - start)
					stamps.append([step, hit, loss, dmg_frames])
				if first < 0:
					first = frames
				start = frames
				prev = -1
				step = -1
				hit = -1
				loss = -1
				dmg_frames = 0
				previous_slot = b.actor.slot
				check(b.actor.side == 1 and p.swings.size() == 1, "one opponent strike")
				moves.append([b.actor.slot, b.actor.id, b.victim.id, b.strikes[0].x, b.strikes[0].y])
			var tick: int = f.playback_tick()
			check(tick >= prev and tick < p.ticks, "monotonic clock")
			prev = tick
			var event: Array = p.swings[0]
			var fx = front.battlefield.strike
			fx.sample(b, true, 0., tick)
			if step < 0 and tick >= event[0]:
				step = frames - start
			if hit < 0 and tick >= event[1]:
				hit = frames - start
			if loss < 0 and tick >= event[2]:
				loss = frames - start
			check(fx.pending_loss == (b.strikes[0].y if tick < event[2] else 0), "single troop change")
			if fx.damage > 0:
				check(fx.damage == b.strikes[0].y, "onscreen loss")
				dmg_frames += 1
		var voice: int = host.sfx._turn
		f.advance(1. / rate)
		frames += 1
		sound_count += posmod(host.sfx._turn - voice, host.sfx.VOICES)
	each.append(frames - start)
	stamps.append([step, hit, loss, dmg_frames])
	if mode == "hold":
		press_a(false)
	var result := {"actions": moves, "hp": b.sides[0].map(func(u): return u.hp), "rng": str(army.rng.state)}
	if reference.is_empty():
		reference = result
	check(reference == result, "same order, targets, loss and final RNG")
	check(moves.size() == 5 and f.current.id == "battle" and b.round_no == 2, "player menu")
	check(sound_count == 10, "each strike exactly two sounds " + str(sound_count))
	if mode == "normal":
		for stamp in stamps:
			check(stamp[0] > 0 and stamp[0] < stamp[1] and stamp[1] < stamp[2], "swing before impact")
			check(stamp[3] >= floori(rate * 20. / 60.), "readable damage number")
			if not baseline:
				check(stamp[2] - stamp[1] <= ceili(.45 * rate), "no long delay after contact")
		if not baseline:
			check((frames - first) * 1. / rate <= 7.5, "five regular hits")
	var row := {
		"mode": mode,
		"hz": rate,
		"intro": first,
		"frames": frames,
		"durations": each,
		"timing": stamps,
		"sounds": sound_count,
		"seconds": float(frames) / rate
	}
	if mode == "hold":
		var normal: Dictionary = trace.back()
		check(
			normal.mode == "normal" and normal.frames == frames and normal.timing == stamps,
			"A never accelerates an ambush"
		)
	trace.append(row)
	print("PATROL ", JSON.stringify(row))


func run():
	baseline = "--baseline" in OS.get_cmdline_user_args()
	for opt in OS.get_cmdline_user_args():
		if opt.begins_with("--out="):
			shots = opt.trim_prefix("--out=")
	host = load("res://game/main.tscn").instantiate()
	host.get_node("Music").settings_path = ""
	root.add_child(host)
	host.set_process(false)
	front = host.front
	front.xuzhou()
	front.change(front.Mode.FIELD)
	front.campaign.step = -1
	f = front.field
	army = f.army
	b = f.fight
	f.virtual_buttons = true
	f.begin_combat(7)
	front.refresh_touch()
	picked = patrol_seed()
	print("PATROL seed=", picked)
	check(picked > 0, "five regular physical hits")
	if picked > 0:
		for hz in [60, 30, 120]:
			for mode in ["normal", "hold", "quick", "jp"]:
				measure(hz, mode)
	print("RESULT ", JSON.stringify(reference))
	print("AMBUSH PACING checks=", checks, " failures=", failures)
	if not shots.is_empty():
		var output := FileAccess.open(shots, FileAccess.WRITE)
		output.store_string(
			JSON.stringify(
				{"seed": picked, "samples": trace, "result": reference, "failures": failures}, "  "
			)
		)
		output.close()
	host.queue_free()
	await process_frame
	quit(int(failures > 0))
