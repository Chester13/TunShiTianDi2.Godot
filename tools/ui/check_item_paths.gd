extends "res://tools/story/check_story_forks.gd"


## 追加检查。四郡的每一种次序都先拒交养由弓再交，另查首次带锦囊到樊城时选择不用。
func inventory() -> Array:
	return [
		f.s.gold,
		f.s.order.duplicate(),
		f.s.reserve.duplicate(),
		f.s.key_items.duplicate(),
		f.s.order.map(func(id): return army.bag(id).duplicate(true))
	]


func select(i: int):
	if stop:
		return
	if f.current.id != "confirm" or f.current.title != "是否使用养由弓？" or i != 0:
		super.select(i)
		return
	var before := inventory()
	var here_at := cell()
	var stage_before: int = c.step
	var face: Vector2 = app.facing[0]
	check(
		c.code == "R47-10" and c.roster.carries(0x78) and not f.s.flags.get("huangzhong_done", false),
		"bow before talking"
	)
	super.select(1)
	pages()
	check_field()
	check(
		inventory() == before and cell() == here_at and c.step == stage_before,
		"refusal preserves inventory, party, place and progress"
	)
	check(
		c.roster.carries(0x78) and not f.s.flags.get("huangzhong_done", false) and not f.s.members.has("70"),
		"no early Huang Zhong"
	)
	if stop:
		return
	facing(Vector2i(face))
	action()
	check(f.current.id == "confirm" and f.current.title == "是否使用养由弓？", "same bow question on retry")
	if stop:
		return
	super.select(0)
	pages()
	check_field()
	check(
		f.s.flags.get("huangzhong_done", false) and not c.roster.carries(0x78) and f.s.members.has("70"),
		"Huang joins and accepts bow"
	)
	trace("item_retry", ["养由弓", stage_before, c.step], true)


func bag_early():
	load_game(6)
	f.records.folder = "user://stratagem_first_visit"
	to_fan()
	fetch_stratagem()
	go(17, 0)
	check(c.code == "00" and c.roster.carries(0x77), "first Fancheng trip with stratagem")
	go(241, 230)
	defeat = 42
	reject_bag = true
	fight(42)
	if stop:
		return
	check(
		c.code == "5B" and c.roster.carries(0x77) and not f.s.flags.get("fan_taken", false),
		"decline on first trip returns to Nanjun with bag"
	)
	reload_game()
	check(c.roster.carries(0x77) and not f.s.flags.get("fan_taken", false), "bag kept across reload")
	mark("首次到樊城带锦囊不拆 → 团灭回南郡 → 读档仍持有")
	reject_bag = false
	defeat = -2
	go(7, 30)
	shop(21, 22, [[98, 2, 5]])
	revive()
	stay(11, 22)
	go(17, 0)
	var carriers: Array = f.s.order.filter(func(id): return army.bag_index(id, 0x77) >= 0)
	check(carriers.size() == 1 and army.standing(carriers[0]), "one living stratagem carrier")
	if stop:
		return
	trace("item_retry", ["锦囊", carriers[0]], true)
	go(241, 230)
	fight(42)
	fight(43)
	fight(44)
	check(f.s.flags.get("fan_taken", false) and not c.roster.carries(0x77), "Fancheng taken, bag consumed")
	mark("再到樊城拆锦囊 → 连战后攻克樊城")
