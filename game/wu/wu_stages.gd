extends RefCounted
## 进度中的 stage 是行军次序。独立战斗键（如 06、07A）仍供演出、音乐和旧档使用。
enum { YILING = 1, NANJUN, JIANGXIA, CHIBI, CHAISANG, SHITING, JIASHI, PALACE, MARKET }
enum Intel { NONE, TIP, ORDER, SENT }


static func passed_east(progress: Dictionary) -> bool:
	return progress.won >= JIASHI


static func warned(progress: Dictionary) -> bool:
	return progress.intel == Intel.SENT


# 行军、城镇和营地都从当前界面取宿主。外层与出征中的界面各用自己的运行状态。
class Part:
	var ui
	var host:
		get:
			return ui.host
	var wu:
		get:
			return ui.wu
	var progress: Dictionary:
		get:
			return wu.progress
	var cast:
		get:
			return wu.cast
