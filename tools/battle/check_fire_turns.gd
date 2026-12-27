extends SceneTree
## 对照外部火攻回合记录，逐项核对战斗状态。
## 只输入初始状态、指令与原机每次抽到的值。
## $E35E 每次写回的兵力、$F341 的效果与阵位、结局及消耗独立比较。
const Army = preload("res://game/state/army.gd")
const Battle = preload("res://game/battle/battle.gd")

const RecordedBattle = preload("res://tools/support/recorded_battle.gd")


class Replay:
	extends RecordedBattle
	var active := false
	var inputs := []
	var errors := []
	var history := []
	var hit_slots := []

	func rand(n: int) -> int:
		if not active:
			return super.rand(n)
		if inputs.is_empty():
			errors.append(["exhausted", n])
			return 0
		var next: Array = inputs.pop_front()
		if next[0] != n:
			errors.append([n, next])
		return next[1] % n

	func troops() -> Array:
		return (sides[0] + sides[1]).map(func(u): return u.hp)

	func set_hp(u: Dictionary, hp: int, damage := false):
		super.set_hp(u, hp, damage)
		if active and damage:
			hit_slots.append(u.slot + u.side * 5)
			history.append(troops())


var party := Army.new()
var root_path := "res://build/fc2-run/"
var checks := 0
var failed := 0
var cases := 0
var hits := 0
var draws := 0
var damage_rows := 0
var label := ""


func same(key: String, got, expected):
	checks += 1
	if got != expected:
		failed += 1
		if failed <= 50:
			print("FAIL ", label, " ", key, " got=", str(got).left(180), " want=", str(expected).left(180))


func replay(v: Dictionary):
	cases += 1
	var bits: PackedStringArray = v.test.split("-")
	var group := int(bits[0])
	var mode := bits[1]
	var last := int(bits[2]) if bits.size() > 2 else 0
	var b := Replay.new()
	party.reset()
	party.state.chapter = 6
	party.state.level = 55
	party.state.advisor = 0
	party.state.tp = 250
	party.state.order = [3, 2, 8, 87, 11] if v.has("slot") else [8, 2, 3, 87, 11]
	for id in party.state.order:
		party.state.members[str(id)] = {"hp": 20000, "wear": [], "bag": []}
	# 与原机探针同样，借第 58 战布好五对五，随后在第一条指令前设定战号。
	b.start(party, 58, 7)
	b.fixed = group
	b.terrain = v.terrain
	b.field_fire = group in [12, 71, 80, 95, 112, 117] and mode != "rainsuppressed"
	b.last_action_side = 0 if v.has("cast") else last
	b.round_no = 3 if mode == "late" else 1
	party.state.advisor = 8
	party.state.spent = 0
	same("party", b.sides[0].map(func(u): return u.id), party.state.order)
	same("enemy", b.sides[1].map(func(u): return u.id), [125, 126, 128, 130, 252])
	for side in 2:
		b.buffs[side].form = v.forms[side]
		if v.sides[side]:
			b.buffs[1 - side][31] = true
		if mode in ["cloud", "wards"] or ("block" in mode and side != last):
			b.buffs[side][33] = true
		if mode == "wards":
			b.buffs[side][32] = true
		for u in b.sides[side]:
			var i: int = u.slot + 5 * side
			u.max_hp = 20000
			u.hp = v.before[i]
			u.iq = v.iq[i]
			if side == 0:
				party.set_troops(u.id, u.hp)
			else:
				u.sp = 55
			if mode == "cloud" or ("reflect" in mode and side != last and u.slot == 0):
				u.status[46] = true
			if mode in ["break", "stop"] and side == (0 if group == 71 else 1) and u.slot > 0:
				u.status[39] = true
	var item := 0
	var owner := 0
	if mode == "move":
		b.queue = [{"unit": b.sides[1 - last][0], "cmd": b.choice("guard")}]
	elif v.has("cast"):
		var s: int = v.cast[0] / 5
		var target: Dictionary = {"all": true, "side": 1 - s} if v.cast[2] else b.sides[1 - s][0]
		var cmd := b.choice("spell", target, v.cast[1])
		cmd.prepaid = true
		b.queue = [{"unit": b.sides[s][0], "cmd": cmd}]
	elif v.has("slot"):
		var who: Dictionary = b.sides[0][v.slot / 6]
		item = 0x71 if mode.begins_with("book") else 0x6a
		owner = who.id
		party.give(party.bag(owner), item)
		b.queue = [{"unit": who, "cmd": b.choice("item", {}, item)}]
	b.inputs = v.draws.duplicate()
	b.active = true
	var effects := []
	var finished := false
	for i in 80:
		if b.ended != "" or not b.step():
			finished = true
			break
		if b.cue in [0x30, 0x25]:
			var effect := 10 if b.cue == 0x25 else b.effect_id()
			for n in range(effects.size(), b.hit_slots.size()):
				effects.append([effect, b.hit_slots[n]])
			if b.actor.is_empty():
				same("individual", b.victim.slot + b.victim.side * 5, b.hit_slots.back())
				same("one change", b.changes.size() <= 1, true)
	same("complete", finished, true)
	same("random bounds", b.errors, [])
	same("unused rolls", b.inputs, [])
	same("hits", b.history.size(), v.history.size())
	for i in mini(b.history.size(), v.history.size()):
		same("hit %d" % i, b.history[i], v.history[i])
	same("effects", effects, v.effects.map(func(e): return [e[1], e[2]]))
	same("troops", b.troops(), v.after)
	same("spent", party.state.spent, v.spent)
	if item:
		same("item", int(party.bag_index(owner, item) >= 0), v.cnt)
	if group == 28:
		same("ignited", b.field_fire, v.scenes.any(func(e): return e[1] == "e5d0"))
	if group == 112:
		same("quenched", int(not b.field_fire), v.gate)
		same("rain", b.rain_summoned, v.scenes.any(func(e): return e[1] == "f396"))
	if not v.events.is_empty():
		same("last side", b.last_action_side, v.events[0][2])
	var defeat := "lose" if group in [12, 71, 95, 112] else "win"
	same("result", b.ended, {"over": defeat, "pursuit": "pursuit", "finished": ""}[v.why])
	if b.ended:
		same("stop after result", b.step(), false)
		same("no extra hit", b.troops(), v.after)
		same("no extra draw", b.errors, [])
	hits += v.history.size()
	draws += v.draws.size()


func check_damage():
	label = "CPU"
	var path := root_path.path_join("fire-damage.json")
	if not FileAccess.file_exists(path):
		same("missing fire battle traces", false, true)
		return
	var rows: Array = Army.integers(JSON.parse_string(FileAccess.get_file_as_string(path)))
	var b := Replay.new()
	party.reset()
	party.state.order = [8]
	party.state.advisor = 0
	party.state.members["8"] = {"hp": 20000, "bag": [], "wear": []}
	b.start(party, 58, 7)
	b.active = true
	for row in rows:
		var side: int = row[1]
		var other := 1 - side
		b.fixed = row[0]
		b.last_action_side = side
		b.buffs[side] = {"form": 2}
		b.buffs[other] = {"form": 7}
		if row[5]:
			b.buffs[other][31] = true
		var caster: Dictionary = b.sides[side][0]
		caster.iq = row[3]
		var losses := []
		for roll in 16:
			if b.fixed in [28, 58]:
				losses.append(b.spell_damage(caster, row[2], roll, row[4], 20000))
			else:
				var victim_side: int = b.jp.fire[str(b.fixed)][1]
				var target: Dictionary = b.sides[victim_side][0]
				target.max_hp = 20000
				target.hp = 20000
				b.field_fire = true
				b.fire_round = 0
				b._clear_action()
				b.inputs = [[16, roll]]
				same("field hit", b.step(), true)
				same("draw", b.inputs, [])
				losses.append(20000 - target.hp)
			damage_rows += 1
		same("damage " + str(row.slice(0, 6)), losses, row[6])
	same("CPU draws", b.errors, [])
	same("CPU vectors", damage_rows, 5504)


func _initialize():
	party.db = Army.integers(preload("res://data/system.json").data.duplicate(true))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--traces="):
			root_path = arg.trim_prefix("--traces=")
	check_damage()
	for version in ["jp", "zh"]:
		var dir_path := root_path.path_join("jp/fire" if version == "jp" else "fire")
		var count := 0
		for path in DirAccess.get_files_at(dir_path):
			if not path.begins_with(version + "-") or not path.ends_with(".json"):
				continue
			label = path.get_basename()
			var v: Dictionary = Army.integers(
				JSON.parse_string(FileAccess.get_file_as_string(dir_path.path_join(path)))
			)
			same("source", v.japanese, version == "jp")
			same("label", label, version + "-" + v.test)
			replay(v)
			count += 1
		label = version
		same("probe corpus", count >= 160, true)
	print(
		"FIRE TURNS cases=",
		cases,
		" hits=",
		hits,
		" draws=",
		draws,
		" damage=",
		damage_rows,
		" checks=",
		checks,
		" failed=",
		failed
	)
	quit(int(failed > 0))
