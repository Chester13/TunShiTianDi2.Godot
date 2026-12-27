extends RefCounted
## --play-losses 使用本来的防御指令逐轮承伤，不写兵力、胜败标志或复归坐标。
## 保留快速归零用例，另外覆盖全员被缚或叛离时尚有兵力但无人可战的判定。


static func enabled() -> bool:
	return "--play-losses" in OS.get_cmdline_user_args()


static func defend_round(field):
	var fight = field.fight
	for unit in fight.live(0):
		if not fight.controlled(unit):
			fight.plans[unit.slot] = fight.choice("guard")
	field.play_round()


static func play(field, ui, press: Callable) -> bool:
	var fight = field.fight
	for tick in 12000:
		match field.current.get("id", ""):
			"result":
				print(
					"DEFEAT ",
					fight.fixed,
					" round=",
					fight.round_no,
					" survivors=",
					fight.live(0).map(func(u): return [u.id, u.hp, u.status.keys()])
				)
				return fight.ended == "lose" and fight.defeated(0)
			"battle", "action":
				field.combat_command(6)
			"battle_text":
				press.call(KEY_Z)
			"play":
				if fight.story_page:
					press.call(KEY_Z)
				ui.advance(8.)
			_:
				ui.advance(1. / 60.)
	return false
