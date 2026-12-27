extends "res://tools/world/check_resident_dialogue.gd"
## 实际居民、菜单和按键。胡班的首次引路另由 check_xingyang 从关外走入。


func approach_actor(slot: int) -> bool:
	var ok: bool = app.people.approach(app, slot)
	check(ok, "reach %s actor %d" % [c.code, slot])
	if ok:
		app.dest = app.pos
	return ok


func idle(tag: String):
	# 不按键等待，避免只看对白刚关闭的那一帧。
	for tick in 60:
		ui.advance(1. / 60.)
	check(not ui.busy() and not f.combat and c.actions.is_empty(), tag + " returns control")


func prompt(slot: int, items: Array, tag: String):
	if not approach_actor(slot):
		return
	key(KEY_Z)
	check(
		f.current.get("id") == "confirm" and f.current.get("extra", {}).get("items", []) == items,
		tag + " separate item prompt"
	)


func exchange(ch: int, step: int, map: String, slot: int, flags: String, line: int, items: Array):
	# 枚举随队物品的每个子集，含硝石和树枝只拿到一件的两种顺序。
	var all_bits := (1 << items.size()) - 1
	for mask in range(all_bits + 1):
		var tag := "%s actor=%d items=%s mask=%d" % [map, slot, items, mask]
		var party := [8, 2, 3, 11, 12]
		if ch == 2:
			party = [2, c.Two.LADY] if map == "1B" else [1, 7]
		stage(ch, step, flags, party)
		if ch == 2:
			f.s.flags.chapter_two_view = "guan" if map == "1B" else "liu"
		for j in items.size():
			if mask & (1 << j):
				check(c.roster.give(items[j]), tag + " carry")
		open(map)
		idle(tag + " enter")
		if failures:
			return
		# 胡班已自动带路并说完 #153。其余七人须实际交谈过。
		if map != "1B" or mask != all_bits:
			talk(slot, line)
			idle(tag + " dialogue")
			if failures:
				return
		if mask != all_bits:
			talk(slot, line)
			idle(tag + " incomplete")
			for j in items.size():
				if not mask & (1 << j):
					check(c.roster.give(items[j]), tag + " complete")
			idle(tag + " acquired")
		for back in [true, false]:
			if failures:
				return
			prompt(slot, items, tag)
			if failures:
				return
			if back:
				key(KEY_X)
			else:
				key(KEY_DOWN)
				key(KEY_Z)
			idle(tag + " decline")
			check(c.step == step and items.all(func(id): return c.roster.carries(id)), tag + " retained")
		print("HANDOFF ", tag, " PASS")


func exercise():
	var cases := [
		[2, c.Two.Step.AUDIENCE, "16", 87, "", 0x128, [0x64]],
		[2, c.Two.Step.XINGYANG, "1B", 108, "done_11 hu_invited", 0x153, [0x70]],
		[4, c.Four.Step.POWDER, "37", 212, "witch_done fire_book", 0x258, [0x72, 0x73]],
		[4, c.Four.Step.ARROWS, "3A", 233, "witch_done powder_done done_26", 0x23b, [0x75]],
		[6, c.Six.Step.XISHU, "P125-18", 372, "invitation", 0x5e7, [0x7a]],
		[6, c.Six.Step.BEIFA, "R47-6", 125, "cao_done ji_done doctor_letter fu_done", 0x6b6, [0x7e]],
		[6, c.Six.Step.JIETING, "00", 12, "cao_done pass_hint", 0x6e3, [0x7f]],
		[6, c.Six.Step.LAST, "6E", 379, "cao_done medicine_bought", 0x780, [0x65]]
	]
	for row in cases:
		exchange.callv(row)
		if failures:
			return
