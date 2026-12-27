extends RefCounted
## 离线对照原卡的精灵色号、朝向、落点和透明区域。只在测试时复原单张输出。
const FIRE := "21155a8bfc5d1a3735133913c43a285b49658a43c4ddae49f8f8cf7ba8186019"
const TACTICS := "c6cdfe53a80be33910370d7dba3ae14676877f087d92b0ad2dd3ada25c46bca8"


static func pose(tex: Texture2D, move: Vector2, mirror: bool) -> Image:
	var image := tex.get_image()
	image.clear_mipmaps()
	if mirror:
		image.flip_x()
	var out := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	out.blit_rect(image, Rect2i(0, 0, 64, 64), Vector2i(move))
	return out


static func indices(image: Image, palette: Array) -> PackedByteArray:
	var lookup := {0: 0}
	for i in range(1, palette.size()):
		lookup[palette[i].to_abgr32()] = i
	var pixels := image.get_data()
	var result := PackedByteArray()
	result.resize(pixels.size() / 4)
	for i in result.size():
		result[i] = lookup.get(pixels.decode_u32(i * 4), 255)
	return result


static func sha(bytes: PackedByteArray) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(bytes)
	return ctx.finish().hex_encode()


static func fire(bank) -> PackedByteArray:
	var out := PackedByteArray()
	for n in bank.frames.size():
		var image := pose(bank.frames[n], bank.moves[n], bank.flips[n] != 0)
		out.append_array(indices(image.get_region(Rect2i(24, 16, 16, 32)), bank.INK))
	return out


static func tactics(bank) -> PackedByteArray:
	var out := PackedByteArray()
	for id in [3, 5, 6, 7, 8, 9]:
		var clip: Dictionary = bank.clips[id]
		var count: int = clip.frames[0].size()
		out.append_array([id, count, clip.step])
		for side in 2:
			var foot: Vector2 = Vector2(32, 32) - clip.offset[side]
			out.append_array([int(foot.x), int(foot.y)])
			for n in count:
				var image := pose(clip.frames[side][n], clip.moves[side][n], clip.flip[side][n] != 0)
				out.append_array(indices(image, bank.INK[id]))
	return out
