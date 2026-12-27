extends RefCounted
## 日版 $3C:B66E~BA63。命令先扣费和判定施展资格，再逐个目标命中、结算。
enum Gate { BLOCKED, INVALID, TEST, HEAL, REVIVE, UNPAID, FORM }


static func gate(k: int, alive: bool, immune: bool, own: int, other: int, stop: Array) -> Gate:
	if immune and k != 34:
		return Gate.BLOCKED
	if k == 52:
		return Gate.REVIVE
	if not alive or (own == 8 and other != 8 and k in stop):
		return Gate.INVALID
	if k >= 16 and k <= 20:
		return Gate.HEAL
	return Gate.TEST


# $9C8A 正值为受控，负值为当场解除。解除占用当次行动。
static func control(status: Dictionary, roll: int) -> int:
	if status.has(38):
		return 37
	if status.has(37):
		return 37 if stays(roll) else -37
	if status.has(39):
		return 36
	if status.has(36):
		return 36 if stays(roll) else -36
	return 0


static func stays(roll: int) -> bool:
	return roll < 5


# 一次群体施计只生成一段演出。记录本次实际检查的槽位，策返时按真正受击的一方统计。
class Group:
	var targets: Array[int] = []
	var totals := [0, 0]
	var fallen := [0, 0]
	var full := true

	func summary(healing: bool, side: int) -> String:
		if healing:
			return ("我军" if side == 0 else "敌军") + "恢复%d兵力。" % totals[side]
		return _by_side(totals, "损失%d兵。")

	func losses() -> String:
		return _by_side(fallen, "%d人败退。")

	func _by_side(values: Array, format: String) -> String:
		var lines := PackedStringArray()
		for side in 2:
			if values[side]:
				lines.append(("我军" if side == 0 else "敌军") + format % values[side])
		return "\n".join(lines)


# $B67B 选定首个出场槽，$9F0D 的后续目标在同一次 magic 中按顺序结算。
static func cast(b, u: Dictionary, v: Dictionary, cmd: Dictionary) -> String:
	var k: int = cmd.k
	var msg: String = b.magic(u, v, k, false, u.side == 0 or cmd.get("prepaid", false))
	if b.spell_gate == Gate.FORM:
		b.playback.announce(b, k)
	elif b.spell_gate != Gate.UNPAID:
		b.playback.spell(b, k)
	return msg
