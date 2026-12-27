extends SceneTree
## 南中武将与东吴共用头像、行走和战斗帧的装载规则。
const OfficerArt = preload("res://game/world/officer_art.gd")
const PATH := "res://assets/characters/nanzhong"
const KEYS := [
	"menghuo",
	"zhurong",
	"mengyou",
	"mulu",
	"duosi",
	"dailai",
	"ahuinan",
	"yongkai",
	"gaoding",
	"zhubao",
	"wutugu"
]
var errors := 0


func check(ok: bool, reason: String):
	if not ok:
		printerr("FAIL ", reason)
		errors += 1


func same(source: Image, texture: Texture2D) -> bool:
	if not texture or source.get_size() != Vector2i(texture.get_size()):
		return false
	var copy := texture.get_image()
	return copy != null and copy.get_data() == source.get_data()


func _initialize():
	var cast := OfficerArt.new(PATH)
	for key in KEYS:
		var complete := true
		for pose in ["face", "walk", "attack", "down"]:
			if not ResourceLoader.exists(PATH.path_join(key).path_join(pose + ".png"), "Image"):
				check(false, key + " " + pose)
				complete = false
		if not complete:
			continue
		var face := cast.image(key, "face")
		check(face.get_size() == Vector2i(96, 96), key + " portrait size")
		check(same(face, cast.portrait(key)), key + " portrait")
		var walk := cast.image(key, "walk")
		var sheet := cast.sheet(key)
		check(same(walk, sheet.flat), key + " walk")
		check(sheet.plain.get_size() == Vector2(108, 18), key + " plain size")
		check(sheet.outlined.get_size() == Vector2(108, 18), key + " outline size")
		var plain: Image = sheet.plain.get_image()
		var outline: Image = sheet.outlined.get_image()
		if plain == null or outline == null:
			check(false, key + " readback")
			continue
		for frame in 6:
			var src := walk.get_region(Rect2i(frame * 16, 0, 16, 16))
			var wanted := Image.create_empty(18, 18, false, Image.FORMAT_RGBA8)
			wanted.blit_rect(src, Rect2i(0, 0, 16, 16), Vector2i.ONE)
			var dst := Rect2i(frame * 18, 0, 18, 18)
			check(plain.get_region(dst).get_data() == wanted.get_data(), key + " gait " + str(frame))
			var marked := outline.get_region(dst)
			for y in 18:
				for x in 18:
					var p := wanted.get_pixel(x, y)
					if p.a > 0:
						check(marked.get_pixel(x, y) == p, key + " foreground")
		var poses: Image = sheet.poses.get_image()
		if poses == null:
			check(false, key + " pose readback")
			continue
		check(poses.get_size() == Vector2i(144, 32), key + " pose size")
		var attack := cast.image(key, "attack")
		var down := cast.image(key, "down")
		check(poses.get_region(Rect2i(0, 0, 96, 32)).get_data() == attack.get_data(), key + " attack")
		check(poses.get_region(Rect2i(96, 0, 48, 32)).get_data() == down.get_data(), key + " down")
		check(cast.sheet(key).flat == sheet.flat and cast.portrait(key) == cast.portrait(key), key + " cache")
	check(cast._faces.size() == KEYS.size() and cast._sheets.size() == KEYS.size(), "count")
	print("NANZHONG / OfficerArt | 11 portraits, 66 walks, 22 attacks, 11 fallen | errors=", errors)
	quit(1 if errors else 0)
