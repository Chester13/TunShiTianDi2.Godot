extends RefCounted
## $B9AD–$BAF7。画面中真正有位移的船只，坐标相对于原版视口中心。
const Paths = preload("res://game/world/story_paths.gd")
const Frames = preload("res://game/world/boat_frames.gd")
var boats: Array[Sprite2D] = []
var graphics := []
var captain_id := -1


func hide():
	for ship in boats:
		ship.hide()


# 返回 [我军或吴军 0 / 曹军 1，屏幕相对位移，朝向]。图组 $10 的两艘追船起初重叠。
static func positions(cue: String, t: int) -> Array:
	match cue:
		"naval_start":
			return [[0, Vector2.ZERO, Vector2.DOWN], [1, Vector2(0, -16 - 2 * t), Vector2.DOWN]]
		"naval_escape":
			var result := [[0, Vector2.ZERO, Vector2.DOWN]]
			if t < 64:
				result.append([0, Vector2(0, -2 * t), Vector2.DOWN])
			if t < 40:
				result.append([1, Vector2(0, -48 - 2 * t), Vector2.DOWN])
			return result
		"naval_west":
			return [[0, Vector2.ZERO, Vector2.LEFT]]
		"naval_close":
			var result := [[1, Vector2.ZERO, Vector2.LEFT]]
			var lead := Paths.duration(0x77a88)
			if t >= lead:
				# $BA89/$BE90：每帧向西一像素，每四帧向北一像素。
				var approach := t - lead
				result.append([0, Vector2(112 - approach, 42 - approach / 4), Vector2.LEFT])
			return result
		"naval_land":
			return [[1, Vector2(-t * 2, 1), Vector2.LEFT], [0, Vector2(0, 14), Vector2.LEFT]]
	return []


func display(host, tilted: bool, origin: Vector2, scale_factor: float):
	hide()
	if host.overview or host.layer_view != 0 or host.front.wipe.hide_actors:
		return
	var leader: int = Frames.captain(host)
	if graphics.is_empty() or captain_id != leader:
		captain_id = leader
		graphics = [
			Frames.load_frames(true, false, leader),
			Frames.load_frames(true, true),
			Frames.load_frames(true, false, 0)
		]
	var rows := positions(host.people.cue, host.front.campaign.walk_scene.ticks)
	for i in rows.size():
		if i == boats.size():
			var node := Sprite2D.new()
			node.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			node.offset = Vector2(0, -8)
			host.add_world(node)
			boats.append(node)
		var boat := boats[i]
		var point: Vector2 = host.pos + rows[i][1]
		var d: Vector2 = rows[i][2]
		# 同一组 $10 原帧在此有两艘。第二艘追船不随玩家更换队首。
		var design: int = 2 if host.people.cue == "naval_escape" and i == 1 else rows[i][0]
		boat.texture = graphics[design][(4 if d.x else 0) + (int(host.elapsed * 5.) & 1)]
		boat.z_index = 10 + roundi(point.y / 4.)
		if tilted:
			var foot: Vector2 = point / 16. + Vector2(0, host.front.campaign.ferry.WATERLINE)
			boat.position = host.paper.project(foot)
			boat.scale = Vector2.ONE * host.paper.ratio(foot) / 16.
		else:
			boat.position = origin + (point + Vector2(0, 8)) * scale_factor
			boat.scale = Vector2.ONE * scale_factor
		boat.show()
