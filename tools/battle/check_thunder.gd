extends "res://tools/world/check_gate_entries.gd"
## 对照日版五丈原的七条路线核对行动顺序。
const DECK := [8, 102, 87, 123, 11, 6, 5]
const HEADS := [102, 87, 123]
const WORD := [KEY_UP, KEY_UP, KEY_DOWN, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]


func open_battle(first: bool, known: bool, test: String):
	north(
		Step.WEI,
		27,
		{
			"done_114": true,
			"wei_done": not first,
			"done_115": not first,
			"spell_done": known,
			"lure_planned": known
		}
	)
	var ids: Array = [8] if test == "alone" else DECK.duplicate()
	for id in ids:
		c.roster.join(id)
	f.s.reserve = (f.s.order + f.s.reserve).filter(func(k): return k not in ids)
	f.s.order = ids
	f.s.advisor = 8
	topup()
	f.s.spent = 5
	army.member(8).hp = 0 if test == "dead" else army.maximum(8) - 123
	if 102 in ids:
		army.member(102).hp = army.maximum(102) - 30
	f.update_walk()
	warp("00", 209, 77)
	walk(Vector2i.DOWN)
	check(ui.mode == ui.Mode.ENCOUNTER and ui.wipe.group == (115 if first else 116), "matched fixed group")
	if failures:
		return
	key(KEY_Z)
	for tick in 400:
		if f.combat and not ui.wipe.visible and f.current.get("id") == "battle_text":
			break
		ui.advance(1. / 60.)
	check(f.combat and f.current.id == "battle_text", "opening dialogue")


func hold(group: int, counter: bool, test: String):
	var count := {}
	var sent := false
	var hp: int = army.member(8).hp
	var before: int = f.s.gold
	var saw_order := false
	var voice: int = app.sfx._turn
	var bolts := 0
	for tick in 900:
		while voice != app.sfx._turn:
			if app.sfx.players[voice].stream == app.sfx.clip(0x3b):
				bolts += 1
				check(f.thunder.phase == f.thunder.Phase.LIGHTNING, "thunder coincides with flash")
			voice = (voice + 1) % app.sfx.VOICES
		if not f.combat:
			break
		var phase: int = f.thunder.phase
		count[phase] = count.get(phase, 0) + 1
		if phase == f.thunder.Phase.CHANT and (counter or test == "wrong") and not sent:
			key(KEY_DOWN)
			for i in WORD.size():
				key(KEY_UP if test == "wrong" and i == 7 else WORD[i])
			sent = true
		elif phase == f.thunder.Phase.IDLE:
			if f.fight.message == "全军出击！":
				saw_order = true
			key(KEY_Z)
			if f.thunder.phase == f.thunder.Phase.CHANT:
				continue
		elif phase == f.thunder.Phase.ORDERS:
			check(saw_order and f.fight.message.is_empty(), "no next message during 120-frame pause")
			key(KEY_Z)
		f.advance(1. / 60.)
	check(bolts == 1, "one thunderclap " + test)
	check(not f.combat and f.s.gold == before, "no ordinary gold penalty")
	if counter:
		check(
			army.member(8).hp == hp and army.member(102).hp == army.maximum(102) - 30 and f.s.spent == 5,
			"counter retains wounded party"
		)
	else:
		check(f.s.spent == 0, "$676D reset")
		for id in f.s.order:
			check(army.member(id).hp == army.maximum(id), "full troops at west bed " + str(id))
	check(count.get(f.thunder.Phase.ORDERS, 0) == (119 if group == 115 else 0), "order pause " + str(count))
	check(
		count.get(f.thunder.Phase.BETRAYAL, 0) == (109 if group == 115 else 0),
		"betrayal timing " + str(count)
	)
	if not counter:
		check(
			count.get(f.thunder.Phase.CHANT, 0) == (240 if test in ["timeout", "wrong"] else 0),
			"chant timing " + str(count)
		)
		pages()
		check(c.code == "6F" and cell() == Vector2i(2, 6) and f.s.flags.recovery == 28, "Huang's west bed")
		return
	check(sent and f.fight.ended == "lure", "valid counter")
	var start := Vector2(209.5, 77.5) * 16
	check(app.pos == start and ui.mode == ui.Mode.APPROACH, "start at origin")
	for frame in range(1, 49):
		ui.advance(1. / 60.)
		check(app.pos == start + Vector2.UP * frame, "one pixel per frame " + str(frame))
		check(f.s.order == DECK, "roster intact")
		check(app.people.by_role(289) != null, "Sima present before order")
		for i in 3:
			check(app.paper.frames[i] == army.sheet(HEADS[i]), "withdrawal character " + str(i))
		if failures:
			return
	check(ui.mode == ui.Mode.TALK and cell() == Vector2i(209, 74), "arrive after 48 frames")
	for i in 3:
		check(app.spots[i] == start + Vector2.UP * (48 - 16 * i), "follow at 16px intervals")
	pages()
	check(ui.mode == ui.Mode.ENCOUNTER and ui.wipe.group == 117, "third fight after chase")
	for i in 3:
		check(app.paper.frames[i] == army.sheet(DECK[i]), "Kongming visible again")
	battle(117)


func flow():
	for test in ["first", "early", "timeout", "wrong", "alone", "dead", "success"]:
		open_battle(test == "first", test not in ["first", "early"], test)
		if failures:
			return
		hold(115 if test == "first" else 116, test == "success", test)
		if failures:
			return
	print("WUZHANG JAPAN seven branches verified")


func defeat_flow():
	pass
