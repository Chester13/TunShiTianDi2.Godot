extends RefCounted
## 仅供从空白队伍开始的分镜录制使用。人物录的阶段是 -1，会把所有候场角色放回地图。
## 有真实存档或剧情进度的录制沿用原状态。先确定进度，再 open_map，让游戏自己决定出场与碰撞。


static func standalone(story, code: String, shot: String) -> void:
	# 旧分镜在一次运行中复用同一支临时队伍，上一镜的章节和战果不能带进下一镜。
	story.field.s.flags = {}
	field(story, code, shot)


static func field(story, code: String, shot: String = "") -> void:
	if story.step >= 0:
		return
	var state: Dictionary = story.field.s
	match code:
		"00", "01":
			if shot in ["charge", "march", "valley"]:
				# 已在葫芦谷接到回鲁城的传令，尚未入殿，关兴仍在队中。
				state.chapter = 6
				state.flags.merge(
					{
						"chapter_six": story.Six.Step.WEI,
						"cao_done": true,
						"lu_reached": true,
						"done_111": true,
						"done_112": true,
						"lu_dispatch": true,
						"lu_report": true
					},
					true
				)
			elif shot == "baima":
				state.chapter = 2
				state.flags.chapter_two = story.Two.Step.AUDIENCE
				state.flags.chapter_two_view = "liu"
			elif shot == "saileast":
				state.chapter = 4
				state.flags.chapter_four = story.Four.Step.TASKS
			elif shot.begins_with("wild"):
				state.chapter = 6
				state.flags.chapter_six = story.Six.Step.BEIFA
			else:
				state.chapter = 1
				state.flags.chapter_one = story.Step.JI_LING
		"02", "03", "0D":
			state.chapter = 1
			state.flags.chapter_one = story.Step.JI_LING
		"10", "06", "09", "0A", "0B", "1B":
			state.chapter = 2
			state.flags.chapter_two_view = "liu" if code == "10" else "guan"
			match code:
				"10":
					state.flags.chapter_two = story.Two.Step.AUDIENCE
				"1B":
					state.flags.chapter_two = story.Two.Step.XINGYANG
				"09":
					state.flags.chapter_two = story.Two.Step.GUANDING
				_:
					state.flags.chapter_two = story.Two.Step.BANDITS
		"1C", "21", "3C", "11", "23", "24", "25":
			state.chapter = 3
			state.flags.chapter_three = story.Three.Step.XINYE
		"05":
			state.chapter = 3
			state.flags.chapter_three = story.Three.Step.BOWANG
			state.flags.done_22 = true
			state.flags.sword_seal = true
		"0F":
			state.chapter = 3
			state.flags.chapter_three = story.Three.Step.VISIT
			state.flags.xu_recommended = true
			state.flags.done_22 = true
		"28", "0C", "36", "26", "37", "38", "3A", "2A", "3D":
			state.chapter = 4
			match code:
				"28", "36":
					state.flags.chapter_four = story.Four.Step.WIND
				"0C":
					state.flags.chapter_four = story.Four.Step.RED
				_:
					state.flags.chapter_four = story.Four.Step.TASKS
		"39", "45", "3E", "54", "55", "56", "2F", "9B", "R99-13", "15":
			state.chapter = 5
			state.flags.chapter_five = story.Five.Step.CHANGSHA
		"68", "2C", "9C", "2E", "30", "31", "4C", "4E", "86", "40":
			state.chapter = 6
			match code:
				"31":
					state.flags.chapter_six = story.Six.Step.YAN
				"30", "40":
					state.flags.chapter_six = story.Six.Step.MIANZHU
				"4C", "4E", "86":
					state.flags.chapter_six = story.Six.Step.HANZHONG
				_:
					state.flags.chapter_six = story.Six.Step.SHU
		"82", "84", "65", "66", "61", "8E":
			state.chapter = 6
			state.flags.chapter_six = story.Six.Step.JIETING
		"67", "83", "85", "80":
			state.chapter = 6
			state.flags.chapter_six = story.Six.Step.LAST
		"8C", "9A":
			state.chapter = 6
			state.flags.chapter_six = story.Six.Step.EPILOG
			state.flags.done_123 = true
		_:
			assert(false, "录制 %s 前须先指定剧情阶段" % code)
