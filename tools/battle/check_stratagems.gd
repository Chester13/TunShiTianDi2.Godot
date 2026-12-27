extends "res://tools/battle/check_item_rules.gd"
## 每组输入独立于 GDScript。动态用例同时比较命令、阵位、兵力、状态、用点、音效顺序。
const T = preload("res://game/battle/stratagems.gd")
var kinds := {}
var cue_delta := 0
var length_delta := 0
var exact_lengths := 0
var exact_cues := 0

const RecordedBattle = preload("res://tools/support/recorded_battle.gd")


class PlaybackBattle:
	extends RecordedBattle
	var miss := false
	var varying := false

	func rand(n: int) -> int:
		if n == 16:
			if varying:
				varying = false
				return 7
			if miss:
				return 15
			if tactic <= 15 or tactic == 47:
				varying = true
		return 0


func compare(ok: bool, category: String, label: String):
	checks += 1
	if not ok:
		failed += 1
		kinds[category] = kinds.get(category, 0) + 1
		if kinds[category] <= 4:
			printerr("FAIL ", category, " ", label)


func verify_math(d: Dictionary):
	for v in d.gates:
		var g := T.gate(v[0], bool(v[2]), bool(v[3]), v[4], v[5], b.rules.stop)
		compare(g == v[7], "gate", str(v))
		var cost: int = 0 if v[1] or v[6] else party.spell(v[0]).cost
		compare(cost == v[8], "spend", str(v))
	for v in d.thresholds:
		b.fixed = v[6]
		b.terrain = v[7]
		var rate := b.hit_threshold(v[0], v[2], v[3], v[4], v[5])
		compare(rate == v[8], "threshold", "%s vs %s" % [v, rate])
	for v in d.decisions:
		b.fixed = v[5]
		b.terrain = v[6]
		var rate := b.hit_threshold(v[0], v[1], v[2], v[3], v[4])
		compare(b.hit_result(v[0], rate, v[1], v[7], v[8], v[9], v[10]) == bool(v[11]), "hit", str(v))
	for v in d.healing:
		var actual := b.heal_amount(v[1], {"side": v[0], "iq": v[2], "strength": v[3]}, v[4])
		compare(v[5] == actual, "heal", "%s vs %d" % [v, actual])
	for v in d.damage:
		b.buffs[v[1]] = {"form": v[4]}
		b.buffs[1 - v[1]] = {"form": v[5]}
		if v[7]:
			b.buffs[1 - v[1]][31] = true
		b.fixed = v[9]
		b.round_no = v[10]
		var actual := b.spell_damage({"side": v[1], "iq": v[2]}, v[0], v[3], v[6], v[8])
		compare(v[11] == actual, "damage", "%s vs %d" % [v, actual])
	for v in d.control:
		var tags := {}
		for i in 4:
			if v[1] & (1 << i):
				tags[36 + i] = true
		compare(T.control(tags, v[2]) == v[3], "controlled", str(v))
	for v in d.temporary:
		compare(T.stays(v[1]) == bool(v[2]), "expiration", str(v))


func states() -> Array:
	var result := []
	for side in 2:
		var squad := []
		var officers := []
		for k in [31, 32, 33, 42, 50]:
			if b.buffs[side].has(k):
				squad.append(k)
		for u in b.sides[side]:
			var tags: Array = u.status.keys()
			tags.sort()
			officers.append(tags)
		result.append([squad, officers])
	return result


func apply_effects(d: Dictionary):
	for v in d.status:
		setup()
		var k: int = v[0]
		var actor: Dictionary = b.sides[v[1]][0]
		var target: Dictionary = b.sides[v[3]][v[2]]
		party.state.spent = v[4]
		b.sides[1][v[2]].sp = v[5]
		b.buffs = [{"form": 3}, {"form": 6}]
		if k == 34:
			for side in 2:
				for tag in [31, 32, 33, 42, 50]:
					b.buffs[side][tag] = true
				for u in b.sides[side]:
					for tag in [36, 37, 38, 39, 41, 46]:
						u.status[tag] = true
		b.magic(actor, target, k, true)
		compare(states() == v[6], "status", "%s vs %s" % [v, states()])
		compare([b.buffs[0].form, b.buffs[1].form] == v[7], "form", str(v))
		compare(party.state.spent == v[8] and b.sides[1][v[2]].sp == v[9], "drain", str(v))
		compare((target.hp == 0) == bool(v[10]), "kill", str(v))
		compare((b.ended == "escape") == bool(v[11]), "escape", str(v))


func snapshot() -> Array:
	return (b.sides[0] + b.sides[1]).map(func(u): return u.hp)


static func group_command(v: Dictionary) -> bool:
	if int(v.get("aim", v.get("target", 0))) & 128:
		return true
	var item: int = v.get("item", 0)
	return item in [63, 102, 103, 104] or (item == 105 and v.rng[0] == [8, 7])


# 日版的逐槽输入、兵力写入和状态断言保持原样，仅把演出投影到一次报招和一次战果。
# 依据 ROM 样例的首个成功段定位受击时刻，防止前几个目标落空导致整段延后。
static func presentation(v: Dictionary) -> Dictionary:
	if not group_command(v):
		return v
	var first := {}
	for page in v.pages:
		if not first.has(page[1]):
			first[page[1]] = page[0]
	if first.size() == v.pages.size():
		return v  # 免策已在原版一次结束
	var result := v.duplicate()
	var item: bool = v.get("item", 0) != 0
	var shift := 0
	if first.has(0xa8) and first.has(0xa9):
		shift = maxi(0, first[0xa8] - first[0xa9])
		first.erase(0xa9)
	var impact: int = first.get(0x37, first.get(0x38, 0)) - shift
	var reflect: int = 6 if first.has(0xdb) else 0
	var defeat: int = impact + 60 + reflect
	result.pages = []
	for code in first:
		var tick: int = first[code]
		if code in [0xa8, 0xdb, 0x37, 0x38]:
			tick -= shift
		if code in [0x39, 0x3a]:
			tick = defeat
		result.pages.append([tick, code])
	result.sounds = []
	var played := []
	for cue in v.sounds:
		var code: int = cue[1]
		if code in played:
			continue
		played.append(code)
		var tick: int = cue[0]
		if code in [0x1f, 0x20, 0x30, 0x31, 0x32]:
			tick -= shift
		if code == 0x3a:
			tick = defeat - 5
		result.sounds.append([tick, code])
	if first.has(0xa9):
		result.ticks = first[0xa9] + (99 if item else 98)
	elif first.has(0x27) or first.has(0x2c):
		result.ticks = result.sounds.back()[0] + (103 if item else 104)
	else:
		result.ticks = impact + 73 + reflect
		if first.has(0x39) or first.has(0x3a):
			result.ticks += 58
		var hp: Array = v.get("expected_hp", v.get("out_hp"))
		if hp[v.get("caster", v.get("slot"))] == 0:
			result.ticks -= 8
		# 散阵后日版继续下一位，合并后只需补上最后收手的 12 帧。
		for i in v.pages.size() - 1:
			if v.pages[i][1] in [0xa4, 0xa5]:
				result.ticks = v.pages[i + 1][0] + 12
				break
	if v.has("hp_frames") and not v.hp_frames.is_empty():
		result.hp_frames = [v.hp_frames[0] - shift]
	return result


func actual(v: Dictionary):
	v = presentation(v)
	setup()
	b.fixed = v.group
	b.terrain = v.terrain
	b.miss = v.label.ends_with("-miss")
	b.varying = false
	for side in 2:
		b.buffs[side] = {"form": v.forms[side]}
		if v.forms[side] == 9:
			b.buffs[side].gate = 1
		for k in v.initial[side][0]:
			b.buffs[side][k] = true
		for u in b.sides[side]:
			var n: int = side * 5 + u.slot
			u.hp = v.hp[n]
			u.max_hp = 7968 if side == 0 else maxi(7968, u.hp)
			u.strength = v.strength[n]
			u.iq = v.iq[n]
			if side == 1:
				u.sp = 55
			for k in v.initial[side][1][u.slot]:
				u.status[k] = true
	var caster: Dictionary = b.sides[v.side][v.slot % 5]
	var side_to: int = (int(v.aim) & 127) / 5
	var target: Dictionary = b.sides[side_to][int(v.aim) % 128 % 5]
	if int(v.aim) & 128:
		target = {"all": true, "side": side_to}
	var cmd := b.choice("spell", target, v.num)
	cmd.prepaid = true
	b.queue = [{"unit": caster, "cmd": cmd}]
	var audio := []
	var order := []
	var reports := []
	var total := 0
	while b.queue.size() > 0 and order.size() < 7:
		if not b.step():
			compare(false, "early end", v.label)
			break
		if group_command(v):
			compare(b.queue.is_empty(), "single action", v.label)
			if b.group_spell:
				order.append_array(b.group_spell.targets)
		else:
			order.append(
				b.spell_target.slot + 5 * b.spell_target.side if not b.spell_target.is_empty() else -1
			)
		for page in b.playback.pages:
			if page.size() > 2:
				reports.append(page[2])
		for pair in b.playback.sounds:
			audio.append([total + pair[0], pair[1]])
		total += b.playback.ticks
	var expected: Array = v.pages.map(func(pair): return pair[1])
	compare(reports == expected, "pages", "%s %s vs %s" % [v.label, reports, expected])
	compare(order == v.targets, "targets", "%s %s vs %s" % [v.label, order, v.targets])
	compare(snapshot() == v.out_hp, "hp", "%s %s vs %s" % [v.label, snapshot(), v.out_hp])
	compare(states() == v.out_state, "bits", "%s %s vs %s" % [v.label, states(), v.out_state])
	compare([b.buffs[0].form, b.buffs[1].form] == v.out_form, "final formation", v.label)
	compare(
		party.state.spent == v.spent and b.sides[1][0].sp == v.sp,
		"paid",
		"%s %d/%d vs %d/%d" % [v.label, party.state.spent, b.sides[1][0].sp, v.spent, v.sp]
	)
	compare((b.ended == "escape") == (v.num == 43 and v.group < 0), "retreat", v.label)
	compare(
		audio.map(func(q): return q[1]) == v.sounds.map(func(q): return q[1]),
		"audio",
		"%s %s vs %s" % [v.label, audio, v.sounds]
	)
	var err := 0
	for i in mini(audio.size(), v.sounds.size()):
		err = maxi(err, absi(audio[i][0] - v.sounds[i][0]))
	cue_delta = maxi(err, cue_delta)
	length_delta = maxi(length_delta, absi(total - v.ticks))
	exact_lengths += int(total == v.ticks)
	exact_cues += int(audio == v.sounds)
	if "--verbose" in OS.get_cmdline_user_args() and (total != v.ticks or err):
		print(v.label, " ticks=", total, " vs ", v.ticks, " cues ", audio, " vs ", v.sounds)
	compare(err <= 4, "audio timing", "%s %d" % [v.label, err])
	compare(absi(total - v.ticks) <= 5, "duration", "%s %d vs %d" % [v.label, total, v.ticks])


func group_orders():
	# 双方都从正常的选人列表取得全体，原生一条命令后面保留另一位的行动。
	for side in 2:
		for k in range(1, 21):
			setup()
			b.miss = false
			b.varying = false
			var who: Dictionary = b.sides[side][0]
			var to: int = side if k >= 16 else 1 - side
			for u in b.sides[to]:
				u.hp = 10 if k >= 16 else 7000
				u.max_hp = 7500
				u.iq = 1
			who.iq = 255
			who.sp = 200
			b.buffs[side].form = 5
			var target: Dictionary = b.targets(to, "spell", k).units.back()
			var follow: Dictionary = b.sides[side][1]
			var name_tag := str([side, k])
			compare(target.get("all", false), "select all", name_tag)
			b.queue = [
				{"unit": who, "cmd": b.choice("spell", target, k)}, {"unit": follow, "cmd": b.choice("guard")}
			]
			compare(b.step() and b.queue.size() == 1, "group order", name_tag)
			compare(
				b.changes.size() == 5 and b.spell_success and b.playback.change_at >= 0,
				"five changes",
				name_tag
			)
			for n in 5:
				var delta: int = b.changes.get(to * 5 + n, 0)
				compare(delta > 0 if k >= 16 else delta < 0, "signed change", str([side, k, n, delta]))
			compare(party.state.spent == (party.spell(k).cost if not side else 0), "ally cost", name_tag)
			compare(who.sp == 200 - (b.rules.enemySP[k] if side else 0), "foe cost", name_tag)
			compare(
				b.playback.sounds.filter(func(q): return q[1] == b.cue).size() == 1, "effect once", name_tag
			)
			compare(
				b.step() and is_same(b.actor, follow) and follow.guard and b.queue.is_empty(),
				"next order",
				name_tag
			)
			compare(
				not b.group_spell and b.changes.is_empty() and b.playback.sounds.is_empty(),
				"clear impact",
				name_tag
			)

	# 两边同时散阵。反弹先击倒施计者，其余目标仍需结算。
	setup()
	b.varying = false
	for side in 2:
		b.buffs[side] = {"form": 9, "gate": 2}
	b.sides[0][0].hp = 1
	b.sides[1][0].status[46] = true
	b.sides[1][1].hp = 1
	b.queue = [{"unit": b.sides[0][0], "cmd": b.choice("spell", {"side": 1, "all": true}, 5)}]
	compare(b.step() and b.changes.keys() == [0, 6, 7, 8, 9], "double collapse", "hit order")
	compare(
		b.group_spell.fallen == [1, 1] and b.playback.moves.size() == 2,
		"double collapse",
		"both defeated slots"
	)
	compare(
		(
			b.playback.moves[0].reset == b.playback.moves[1].reset
			and b.playback.moves[0].reset > b.playback.change_at
		),
		"double collapse",
		"move together"
	)
	compare(b.buffs[0].form == 0 and b.buffs[1].form == 0, "double collapse", "formation")
	setup()
	b.varying = false
	for n in [0, 2]:
		b.sides[1][n].status[46] = true
	var before: int = b.sides[0][0].hp
	b.queue = [{"unit": b.sides[0][0], "cmd": b.choice("spell", {"side": 1, "all": true}, 5)}]
	compare(
		b.step() and b.spell_reflections == 2 and b.changes.keys() == [0, 6, 8, 9],
		"double reflection",
		"recipients"
	)
	compare(
		b.changes[0] == b.sides[0][0].hp - before and b.group_spell.totals[0] == -b.changes[0],
		"double reflection",
		"single total"
	)
	compare(
		b.playback.pages.filter(func(p): return p[2] == 0xdb).size() == 1, "double reflection", "report once"
	)


func _initialize():
	party.db = Army.integers(preload("res://data/system.json").data.duplicate(true))
	b = PlaybackBattle.new()
	b.jp_orders = true
	setup()
	var src := FileAccess.get_file_as_string("res://tools/fixtures/stratagems.json")
	if src.is_empty():
		printerr("Missing stratagem fixtures.")
		quit(1)
		return
	var cases: Dictionary = party.integers(JSON.parse_string(src))
	verify_math(cases)
	apply_effects(cases)
	group_orders()
	for v in cases.real:
		actual(v)
	print(
		"JP TACTICS checks=",
		checks,
		" failures=",
		failed,
		" routes=",
		cases.real.size(),
		" exact_cues=",
		exact_cues,
		" max_cue_delta=",
		cue_delta,
		" exact_lengths=",
		exact_lengths,
		" max_length_delta=",
		length_delta,
		" groups=",
		kinds
	)
	quit(int(failed > 0))
