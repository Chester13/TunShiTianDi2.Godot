extends RefCounted
## 只有普通读档成功后才绑定这份通关记录。每格各有两份轮换的灭吴进度。
const Army = preload("res://game/state/army.gd")
const Chapter = preload("res://game/story/chapter_six.gd")
const Records = preload("res://game/state/records.gd")
const March = preload("res://game/wu/wu_march.gd")
const Stage = preload("res://game/wu/wu_stages.gd")
const VERSION := 2
const OFFICERS := 14
# 借用小人不改变人物身份。不能以形象编号判断是否是江东武将。
const GUESTS := [43, 228, 229, 233, 234, 235, 236, 238, 239]
const EMPTY := {
	"won": 0,
	"clues": 0,
	"rain": false,
	"seen": [],
	"stage": 0,
	"road": "",
	"cell": [],
	"victory": false,
	"party": {},
	"oath": false,
	"intel": Stage.Intel.NONE
}
var records
var progress := EMPTY.duplicate(true)
var disk_error := false
var enabled := true
var _source := ""
var _prefix := ""
var _serial := 0


static func complete(s: Dictionary) -> bool:
	return (
		s.get("chapter") == 6
		and s.get("flags") is Dictionary
		and s.flags.get("chapter_six") == Chapter.Step.COMPLETE
		and s.flags.get("end_done") == true
	)


func setup(field):
	records = field.records
	enabled = not field.prefs.is_empty()


func bind(slot: int, saved: Dictionary):
	# 使用原记录（迁移前）的内容识别同一格被覆盖的情况。主记录和它的备份是同一份来源。
	progress = EMPTY.duplicate(true)
	_serial = 0
	disk_error = false
	_prefix = records.path(slot) + ".wu"
	_source = fingerprint(saved)
	if enabled:
		for part in 2:
			var candidate := _read(part)
			if candidate.get("serial", 0) > _serial:
				_serial = candidate.serial
				progress = candidate.data


static func fingerprint(saved: Dictionary) -> String:
	var source := saved.duplicate()
	source.erase("from_backup")
	return JSON.stringify(source).sha256_text()


# 江东图鉴跨存档显示，只有查看时才读取其余通关记录。绝不合并各自的线索、队伍、胜场。
func sightings() -> Array:
	var result: Array = progress.seen.duplicate()
	if not enabled:
		return result
	for slot in range(1, Records.COUNT + 1):
		var prefix: String = records.path(slot) + ".wu"
		if (
			prefix == _prefix
			or not (FileAccess.file_exists(prefix + ".a") or FileAccess.file_exists(prefix + ".b"))
		):
			continue
		var saved: Dictionary = records.read(slot)
		if not complete(saved.get("state", {})):
			continue
		var signature := fingerprint(saved)
		for part in 2:
			var other := _read(part, prefix, signature)
			if not other.is_empty():
				for id in other.data.seen:
					if id not in result:
						result.append(id)
	return result


func save() -> bool:
	disk_error = not _write()
	return not disk_error


func _valid(data) -> bool:
	if not data is Dictionary:
		return false
	if not records.valid(data.get("party")) or not complete(data.party.state):
		return false
	for key in ["won", "clues", "stage"]:
		if not data.get(key) is int:
			return false
	if not data.get("victory") is bool or not data.get("rain") is bool:
		return false
	if not data.get("oath") is bool or not data.get("intel") is int:
		return false
	if data.intel < Stage.Intel.NONE or data.intel > Stage.Intel.SENT:
		return false
	if data.won < 0 or data.won > Stage.PALACE or data.stage < 1 or data.stage > data.won + 1:
		return false
	if data.clues < 0 or data.clues > 3 or (data.won < Stage.PALACE and data.clues != 0):
		return false
	if data.rain and data.clues != 3:
		return false
	if data.victory and data.stage > data.won:
		return false
	if not March.valid(data.get("road"), data.stage, data.victory):
		return false
	var cell = data.get("cell")
	if not cell is Array or cell.size() not in [0, 4] or not cell.all(func(x): return x is int):
		return false
	if (
		cell.size() == 4
		and (
			cell[2] not in [-1, 0, 1]
			or cell[3] not in [-1, 0, 1]
			or absi(cell[2]) + absi(cell[3]) != 1
			or cell[0] < 0
			or cell[0] >= 448
			or cell[1] < 0
			or cell[1] >= 360
		)
	):
		return false
	var seen = data.get("seen")
	if not seen is Array or seen.size() > OFFICERS or not seen.all(func(k): return k is String):
		return false
	for id in data.party.state.order:
		if id in GUESTS or id == Army.LADY:
			return false
	return true


func _file(number: int, prefix := "") -> String:
	return (prefix if prefix else _prefix) + (".a" if number % 2 == 1 else ".b")


# 首版第六战是孙权，第七段是柴桑旧市。已经抵达行宫的玩家无需倒回东村。
# 仅读入时换算，不回写旧文件，也不为旧档补登未见过的周鲂。
static func _upgrade(data: Dictionary) -> bool:
	for key in ["won", "stage"]:
		if not data.get(key) is int:
			return false
	if data.won < 0 or data.won > 6 or data.stage < 1 or data.stage > data.won + 1:
		return false
	if data.get("victory", false) == true and data.stage > data.won:
		return false
	if data.won == 6:
		data.won = Stage.PALACE
	if data.stage >= 6:
		data.stage += 2
		data.won = maxi(data.won, Stage.JIASHI)
	data.intel = Stage.Intel.NONE
	data.oath = false
	data.get_or_add("road", "")
	return true


func _read(number: int, prefix := "", source := "") -> Dictionary:
	var obj: Dictionary = Records.read_document(_file(number, prefix)).get("data", {})
	if obj.get("version") not in [1, VERSION] or obj.get("source") != (source if source else _source):
		return {}
	if not obj.get("serial") is int or obj.serial < 1 or obj.serial % 2 != number % 2:
		return {}
	if not obj.get("data") is Dictionary:
		return {}
	if obj.version == 1 and not _upgrade(obj.data):
		return {}
	return obj if _valid(obj.data) else {}


func _write() -> bool:
	if _source.is_empty() or not _valid(progress):
		return false
	if not enabled:
		return true
	var n := _serial + 1
	# 始终写入非当前的一份。掉电、磁盘写满或中断复读都不会覆盖上一份有效节点。
	var entry := {"version": VERSION, "serial": n, "source": _source, "data": progress}
	if not Records.write_document(_file(n), entry):
		return false
	if _read(n).get("serial") != n:
		return false
	_serial = n
	return true
