extends SceneTree
## 对比两个版本的逐图摘要。覆盖碰撞、视觉补图、立面、坡度、阴影和真彩着色。
## 以同一脚本在两份项目中运行，逐行比较 MAP_HASH 输出。
var game
var count := 0
var textures := 0


func _initialize():
	call_deferred("run")


func digest_image(hash_state: HashingContext, img: Image):
	if img == null:
		hash_state.update([0])
		return
	hash_state.update(var_to_bytes([img.get_size(), img.get_format(), img.has_mipmaps()]))
	hash_state.update(img.get_data())


func digest_texture(state: HashingContext, texture: Texture2D):
	var image := texture.get_image()
	if image != null:
		textures += 1
	digest_image(state, image)


# 额外验收模式只在本地副本上隔离已逐像素核验的山道补底标记。
# 默认仍摘要完整图层，以便发现发布包中的任何差异。
func mask_for_digest(entry: Dictionary) -> Image:
	var mask: Image = game.layer_masks
	if (
		entry.code not in ["36", "62", "65", "66", "68"]
		or "--isolate-edges" not in OS.get_cmdline_user_args()
	):
		return mask
	assert(mask.get_format() == Image.FORMAT_RGB8)
	var data := mask.get_data()
	for i in range(1, data.size(), 3):
		if data[i] >= 128:
			data[i] = 0
	return Image.create_from_data(mask.get_width(), mask.get_height(), false, mask.get_format(), data)


func capture(entry: Dictionary):
	var hash_state := HashingContext.new()
	hash_state.start(HashingContext.HASH_SHA256)
	for img in [game.grid, game.visual_grid, mask_for_digest(entry)]:
		digest_image(hash_state, img)
	var objects := []
	if game.paper.visible:
		var city = game.paper.city
		for img in [
			city.floor_grid,
			city.wall_plan,
			city.slopes,
			city.atlas,
			city.anim,
			city.shade_map,
			city.mirror,
			city.board,
			city.shop_art
		]:
			digest_image(hash_state, img)
		for prop in game.paper.all_items:
			objects.append([prop.kind, prop.at, prop.size, prop.layers.size()])
			# 校验实际上传的立面、所有动画帧与脚影，构建阶段的中间图无需常驻。
			if prop.has("foundation"):
				digest_texture(hash_state, prop.foundation)
			for layer in prop.layers:
				digest_texture(hash_state, layer.tex)
				if layer.has("motion"):
					for phase in city.anim_count:
						city.update_motion(layer, phase)
						digest_texture(hash_state, layer.tex)
					city.update_motion(layer, game.paper.phase)
	hash_state.update(var_to_bytes([objects, game.board_feet, game.pos, game.history, game.story_mask]))
	print("MAP_HASH ", entry.code, " ", 1, " ", hash_state.finish().hex_encode())
	count += 1


func run():
	AudioServer.set_bus_mute(0, true)
	game = load("res://game/main.tscn").instantiate()
	game.get_node("Music").settings_path = ""
	root.add_child(game)
	game.set_process(false)
	game.tilted = true
	game.layer_view = 0
	for i in game.maps.size():
		game.open_map(i)
		capture(game.maps[i])
		if i % 8 == 0:
			await process_frame
	print("MAP_EQUIVALENCE ", count, " views, ", textures, " uploaded textures")
	game.queue_free()
	await process_frame
	await process_frame
	quit()
