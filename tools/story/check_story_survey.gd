extends "res://tools/support/play_story.gd"
## 在每个实际可控制的旅行状态记录地图、进度、事件和关键道具。仅测试用。
var fieldlog: FileAccess
var last_event := ""
var tally := 0


func advise(id: int):
	if "--chen-adviser" in opts and id == 1 and c.chapter == 3 and c.step == c.Three.Step.REBELS:
		super.advise(7)
		return
	super.advise(id)


func old_xinye():
	if "--chen-adviser" not in opts:
		super.old_xinye()
		return
	var meeting: bool = c.step == c.Three.Step.SHAN_FU
	var before_id: int = 7 if meeting else 256
	var after_id: int = 256 if meeting else 1
	check(f.s.advisor == before_id and f.s.order.has(before_id), "adviser active on arrival at Xinye")
	super.old_xinye()
	if stop:
		return
	check(
		f.s.advisor == 0 and army.available() == 0 and 7 in f.s.reserve,
		"vacant office when the adviser leaves"
	)
	if stop:
		return
	advise(after_id)
	check(
		f.s.advisor == after_id and f.s.order.has(after_id), "player appoints adviser through the team menu"
	)
	if not meeting:
		var previous: int = f.s.spent
		magic(50, 0)
		check(
			f.s.spent == previous + army.spell(50).cost and f.s.smoke > 0,
			"Liu Bei can cast on the way to Longzhong"
		)
	print(
		"HANDOVER ",
		before_id,
		" -> vacant -> player chose ",
		after_id,
		" at ",
		steps,
		" ",
		f.s.order,
		" reserve=",
		f.s.reserve,
		" TP left ",
		army.available(),
		" smoke=",
		f.s.smoke
	)


func check_field():
	super.check_field()
	if stop or ui.busy() or app.pos != app.dest or app.fly or app.noclip:
		return
	if not fieldlog:
		fieldlog = FileAccess.open(DIR + "survey.jsonl", FileAccess.WRITE)
		check(fieldlog != null, "open survey")
		if not fieldlog:
			return
	var changed: String = "|".join(
		[
			c.code,
			str(f.s.chapter),
			str(c.step),
			str(f.s.flags.hash()),
			str(f.s.key_items.hash()),
			str(f.s.order.hash()),
			str(f.s.advisor),
			str(app.story_mask),
			str(f.s.found.hash()),
			str(segment)
		]
	)
	if last_event == changed:
		return
	last_event = changed
	var x := {
		n = tally,
		part = segment,
		at = steps,
		ch = f.s.chapter,
		stage = c.step,
		m = c.code,
		p = [cell().x, cell().y],
		mask = app.story_mask,
		role = c.view,
		flags = f.s.flags,
		order = f.s.order,
		advisor = f.s.advisor,
		reserve = f.s.reserve,
		key = f.s.key_items,
		found = f.s.found
	}
	x.fixed = []
	x.npc = []
	if app.index < 2:
		var pts: Dictionary = c.FieldEvents.Tables.by_cell
		for po in pts:
			var choice: int = c.FieldEvents.encounter(c.chapter, c.step, c.code, po, f.s.flags)
			if c.chapter == 4:
				choice = (
					c.gates_four.get(po, -1)
					if (
						c.gates_four.has(po)
						and c.battle_allowed(c.gates_four[po])
						and not f.s.flags.get("done_%d" % c.gates_four[po], false)
					)
					else -1
				)
			if choice != -1:
				x.fixed.append(choice)
	for a in app.people.active:
		x.npc.append([int(a.home.x / 16), int(a.home.y / 16), a.id])
	x.goal = c.goal()
	x.ferry = c.ferry_route()
	x.save = f.records.snapshot()
	fieldlog.store_line(JSON.stringify(x))
	fieldlog.flush()
	tally += 1
