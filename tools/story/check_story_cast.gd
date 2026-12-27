extends "res://tools/check_chapter_two.gd"
## 每个章节阶段分别检查事件位变更前后，直接检查出场表，避免去重掩盖两个分身争同格。
const KEYS = [
	"", "chapter_one", "chapter_two", "chapter_three", "chapter_four", "chapter_five", "chapter_six"
]


func stage(ch: int, st: int, flags: Dictionary = {}):
	f.s.chapter = ch
	f.s.flags = flags.duplicate()
	f.s.flags[KEYS[ch]] = st
	if ch == 2:
		f.s.flags.chapter_two_view = "liu" if st == 0 or st >= Step.ESCAPE else "guan"


func audit():
	var counts := [0, 0, 0]
	var finished: Dictionary = {}
	for i in 124:
		finished["done_%d" % i] = true
	for name in [
		"hu_invited",
		"temple_invited",
		"visit_once",
		"liu_qi_summon",
		"xinye_given",
		"sword_seal",
		"chain_done",
		"jinnang_done",
		"wine_given",
		"released",
		"ma_done",
		"mother_done",
		"wei_done",
		"bagua_done"
	]:
		finished[name] = true
	var steps := [{}, ChapterOne.Step, Step, c.Three.Step, c.Four.Step, c.Five.Step, c.Six.Step]
	for ch in range(1, 7):
		for st in steps[ch].size():
			for flags in [{}, finished]:
				stage(ch, st, flags)
				counts[0] += 1
				for code in app.people.book.rooms:
					var occupied: Dictionary = {}
					counts[1] += 1
					for slot in app.people.book.rooms[code]:
						var r: Dictionary = app.people.cast[int(slot)]
						counts[2] += 1
						if not c.visible(st, code, int(r.id), false, int(r.rom)):
							continue
						var pt := Vector2i(r.get("field_x", r.x), r.get("field_y", r.y))
						check(not occupied.has(pt), "duplicate %s %s %s %s %s" % [ch, st, code, pt, r.name])
						occupied[pt] = r.id
	print("CAST SWEEP states/rooms/records ", counts)


func room(code: String):
	app.open_map(app.by_code[code])
	app.place_test(7, 8)


func has(id: int) -> bool:
	return app.people.by_role(id) != null


func speak_to(id: int):
	var a = app.people.by_role(id)
	check(a != null, "present " + str(id))
	if not a:
		return
	check(app.people.approach(app, a.id), "approach " + str(id))
	if failures:
		return
	key(KEY_Z)
	pages()


func flow():
	f.army.reset(true)
	audit()
	stage(1, ChapterOne.Step.CITY)
	for entry in [
		["1E", 260],
		["R45-20", 260],
		["R47-12", 346],
		["1A", 158],
		["6F", 295],
		["9C", 123],
		["50", 273],
		["92", 16]
	]:
		room(entry[0])
		check(not has(entry[1]), "future actor hidden " + entry[0])
	stage(3, c.Three.Step.SIMA2)
	room("33")
	check(has(267) and not has(268), "only Sima Hui at home")
	room("1D")
	check(not has(256), "Shan Fu waits until Sima Hui says farewell")
	stage(3, c.Three.Step.SHAN_FU)
	room("S45-6")
	check(not has(269) and not has(8), "Xu Shu must recommend first")
	room("22")
	check(has(13) and not has(269) and not has(256), "Yi Ji alone in the hall")
	speak_to(13)
	check(
		not ui.busy() and not f.s.members.has("256") and c.step == c.Three.Step.SHAN_FU, "Yi Ji is optional"
	)
	room("1D")
	check(has(256) and not ui.busy(), "street guest waits for the player")
	speak_to(256)
	check(f.current.get("title", "") == c.Three.Xu.HORSE_QUESTION, "Shan Fu tests Liu Bei")
	f.current.pos = 1
	key(KEY_Z)
	pages()
	check(not ui.busy() and f.s.flags.get("yiji_report", false), "finish horse question before next scene")
	check(not has(256) and f.s.order.count(256) == 1, "guest joins once")
	c.run([["flag", "done_22"]])
	room("22")
	check(has(13) and not has(269), "Yi Ji remains in Xinye")
	f.s.flags.xu_recommended = true
	room("S45-6")
	check(has(269) and not has(8), "Zhuge Jun at home")
	speak_to(269)
	f.s.flags.kongming_back = true
	room("S45-6")
	check(has(8) and not has(269) and int(app.people.by_role(8).data.rom) == 0x69256, "sleeping Kongming")
	speak_to(8)
	key(KEY_Z)
	pages()
	check(has(8) and not f.s.members.has("8"), "Kongming can be asked again")
	speak_to(8)
	f.current.pos = 1
	key(KEY_Z)
	approach()
	check(has(8) and int(app.people.by_role(8).data.rom) == 0x6925d, "standing Kongming during dialogue")
	pages()
	check(not has(8) and f.s.members.has("8"), "Kongming joins")
	check(
		(
			f.s.order == [8, 11]
			and f.s.flags.get("sword_seal", false)
			and army.member(11).hp == army.maximum(11)
		),
		"Xinye restores Zhao Yun even from an incomplete roster"
	)
	stage(4, c.Four.Step.SEEK, {"lu_su_found": true})
	room("50")
	check(has(238) and not has(272) and not has(274), "Lu Su")
	c.set_stage(c.Four.Step.LAW)
	check(not has(238) and has(272) and has(274), "Guan Yu instead of guard at trial")
	stage(4, c.Four.Step.CHAIN, {"pangtong_done": true})
	room("V1F-6-45")
	speak_to(15)
	yes()
	check(f.s.flags.get("chain_done", false) and not has(15), "Pang Tong chain")
	stage(5, c.Five.Step.JINNANG, {"done_41": true})
	room("R47-26")
	speak_to(15)
	check(c.roster.carries(0x77) and not has(15), "Pang Tong stratagem")
	stage(5, c.Five.Step.CHANGSHA, {"done_51": true})
	room("R47-10")
	speak_to(70)
	check(not ui.busy(), "no extra offer after Huang Zhong tells his story")
	check(f.s.flags.get("bow_requested", false), "Huang Zhong")
	stage(5, c.Five.Step.ALLIANCE)
	room("92")
	check(has(16) and has(17), "Ma brothers at assembly")
	stage(6, c.Six.Step.PANGTONG, {"wine_given": true})
	room("R47-12")
	check(has(346) and not has(15), "before rescue")
	c.run([["flag", "released"]])
	check(not has(15) and has(346), "refusing Liao Hua retains original guest")
	room("2C")
	check(has(230) and app.people.active.size() == 4, "Liao Hua can be asked again")
	speak_to(230)
	yes()
	check(app.people.active.is_empty() and f.s.members.has("230"), "whole group dismissed together")
	room("R47-12")
	check(has(15) and not has(346), "only Pang Tong after Liao Hua")
	speak_to(15)
	check(f.s.members.has("15") and not has(15), "Pang Tong recruited")
	stage(6, c.Six.Step.SHU)
	room("S45-24")
	check(has(98) and not f.s.flags.get("tomb_mark", false), "Li Hui present before he can mark the tomb")
	c.run([["flag", "liu_done"]])
	check(has(98), "Li Hui available")
	stage(6, c.Six.Step.YAN)
	room("R56-12")
	check(not has(252), "guard hidden before fire")
	c.run([["flag", "pass_fire"]])
	speak_to(252)
	f.current.pos = 1
	key(KEY_Z)
	pages()
	check(has(252), "guard stays if declined")
	speak_to(252)
	yes()
	check(not has(252), "guard leaves after warning")
	room("P61-16")
	speak_to(252)
	check(not has(252), "camp guard disappears")
	room("S45-22")
	check(has(325), "mother held")
	c.run([["flag", "done_76"]])
	speak_to(325)
	check(c.code == "R47-14" and has(325), "mother taken straight home")
	room("S45-22")
	check(not has(325), "mother left the prison")
	c.set_stage(c.Six.Step.MIANZHU)
	room("R47-14")
	check(has(325) and has(102), "mother and son reunited")
	speak_to(102)
	yes()
	check(not has(102) and has(325) and not f.s.members.has("79"), "Jiang Wan first")
	c.run([["flag", "done_78"]])
	room("49")
	speak_to(79)
	yes()
	check(not has(79) and f.s.members.has("79"), "Wu Yi separately")
	stage(6, c.Six.Step.BEIFA, {"ji_done": true})
	room("R47-18")
	check(not has(294), "doctor not in sickroom before the handover")
	c.run([["flag", "doctor_arrived"]])
	check(has(294), "Hua Tuo available")
	c.run([["flag", "mother_done"]])
	check(not has(294), "treatment finished")
	room("97")
	speak_to(18)
	if failures:
		return
	f.current.pos = 1
	key(KEY_Z)
	pages()
	check(
		has(18) and not f.s.members.has("18") and f.current.get("id", "") == "confirm",
		"Jiang Wei repeats the request"
	)
	yes()
	check(
		c.step == c.Six.Step.JIETING and has(8) and not has(18) and not has(284) and not ui.busy(),
		"advance after accepting once"
	)
	stage(6, c.Six.Step.LAST)
	room("85")
	for a in app.people.active:
		if int(a.data.rom) == 0x6a215:
			check(not c.talk(a.id), "stone maze hint is not merchant")
	print("STORY CAST ", checks, " failures ", failures)


func defeat_flow():
	pass
