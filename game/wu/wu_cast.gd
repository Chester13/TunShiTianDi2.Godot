extends "res://game/world/officer_art.gd"
## 随通关档按需加载。原有武将沿用 FC2 定稿，周鲂另备束发与断发两套形象。
const Army = preload("res://game/state/army.gd")
# 原表末尾没有追击、单挑、驻军或脚本伤害。只取它的普通固定战规则，不写主线敌将表。
const GROUP := 127
var opening: Array
var reports: Array
var after_wu: Array
var epilogue: Array
var chapters: Array
var village: Dictionary
var officers: Dictionary
var waves: Dictionary
var names := {}
var book := {}
var _merchant := {}


func _init():
	super("res://assets/characters/wu")


func prepare():
	if not chapters.is_empty():
		return
	var data: Dictionary = Army.integers(
		(load("res://data/story/wu_campaign.json") as JSON).data.duplicate(true)
	)
	opening = data.opening
	reports = data.resume
	after_wu = data.return_wu
	# 日版洛阳 #7B0–#7B4 共十九页，保留末尾两次欢呼，接杨慎《临江仙》。
	epilogue = data.luoyang + data.linjiangxian
	chapters = data.chapters
	village = data.village
	officers = data.officers
	waves = data.waves
	for key in officers:
		names[officers[key].name] = key
	# 按首次出场排序。五个于吉阵位只登记一人，计策合并各场实际使用的种类。
	for wave in waves.values():
		for row in wave.units:
			var key: String = row.id
			names[row.name] = key
			if not book.has(key):
				var hero: Dictionary = officers[key]
				book[key] = hero.merged({"side": 1, "wu_id": key, "max_hp": hero.hp, "skills": []})
			var skills: Array = book[key].skills
			for skill in row.enemyMagic:
				if skill and not skill in skills:
					skills.append(skill)


func image(key: String, pose: String) -> Image:
	# 请降前的周鲂只有头像和行走图不同，两种装束共用战斗帧。
	if key == "fang_bound":
		return super("fang", "bound_" + pose if pose in ["face", "walk"] else pose)
	return super(key, pose)


func portrait(key: String) -> Texture2D:
	var face := super(key)
	if key == "ji":
		face.set_meta("faces_right", true)
	return face


# 白衣渡江前用布衣居民第 19 行，只替换衣料的蓝色阶。
func merchant(people) -> Dictionary:
	if _merchant.is_empty():
		var cloth := {
			Color("05134a"): Color("48516b"),
			Color("1246c2"): Color("c0cbe0"),
			Color("2c7cf5"): Color("f7f7ed"),
			Color("376bae"): Color("94a2b9"),
			Color("4a8cd6"): Color("dbe3ec"),
			Color("89e3ff"): Color("ffffff"),
			Color("95ceff"): Color("fffbef")
		}
		var original: Image = people.atlas.get_region(Rect2i(0, 19 * 16, 96, 16))
		for y in original.get_height():
			for x in original.get_width():
				var ink := original.get_pixel(x, y)
				if ink in cloth:
					original.set_pixel(x, y, cloth[ink])
		_merchant = Outline.sheet(original)
	return _merchant


func deploy(fight, party, key: String):
	var wave: Dictionary = waves[key]
	var setup := {
		"units": [], "form": wave.form, "near_water": wave.near_water, "near_trees": wave.near_trees
	}
	if key == "01":
		setup.fire = 0x47
	if wave.has("siege"):
		setup.siege = wave.siege
	for row in wave.units:
		var hero: Dictionary = officers[row.id]
		# 周鲂沿用底表的武器类别。分身共用原画，战位与谋略槽由战斗系统逐人创建。
		var gear_key: String = hero.get("gearKey", hero.battleKey)
		setup.units.append(
			{
				"id": gear_key.hex_to_int(),
				"wu_id": row.id,
				"wu_shadow": row.id == "ji" and not setup.units.is_empty(),
				"title": row.name,
				"battle_label": row.name,
				"name": row.name,
				"strength": hero.strength,
				"iq": hero.iq,
				"speed": hero.speed,
				"ap": hero.ap,
				"ac": hero.ac,
				"hp": hero.hp,
				"max_hp": hero.hp,
				"enemyTP": row.enemyTP,
				"enemyMagic": row.enemyMagic.duplicate()
			}
		)
	fight.start(party, GROUP, 0, {}, setup)
