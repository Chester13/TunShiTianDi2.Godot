extends "res://game/battle/battle.gd"
## 模拟器记录的是原卡运算后的各次取值。回放时依序读出，无需再进行字节运算。


func strategy_rolls(spell_id: int, rate: int) -> Vector3i:
	var coin := rand(2) if spell_id in rules.halfHit else 0
	var roll := rand(16) if not coin else 0
	var kill := rand(256) if spell_id == 35 and not coin and roll < rate else 0
	return Vector3i(coin, roll, kill)


func spell_variation() -> int:
	return rand(16)
