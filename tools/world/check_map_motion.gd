extends SceneTree
## 逐相位读回 Godot 实际渲染结果，与原有真彩图集的 RGB 摘要比较。
const Images = preload("res://game/world/map_images.gd")
const ORIGINAL := {
	"motion/2a.png": "9df442da5ac76924b02ba495614ca206c90e7152a1b213029e590bd4c12ba097",
	"motion/1d.png": "332cd27f1e3c9e105e85148ef94024cd6612d8f54f40979942253cc4b5ad067f",
	"motion/03.png": "463f4652e98ddd738dec0e0282c5ae7fab78e119748287b9a64218a879c5f08c",
	"motion/51.png": "80cc2e2151ec9c6ef026da7d9e9d7567514fd8561bf2e82e2ca6d15dd1bf2476",
	"motion/3e.png": "a4668ec82f07875373bb9d293fa33ae3bb9a0fac4bfefde4fb87fd50de302251",
	"motion/27.png": "b5f3e528064992a589c03d36c0dd446ba67622582f4c7b423587e7b95f09f9d1",
	"motion/31.png": "0cece1ef7363287f28567d47e8958c3ad7bc67abd477106d231203adabbde778",
	"motion/61.png": "ece433bd7d2bc33f82e7e08f2797bae6bfb641e86baac505e8d687ff7ef1269d",
	"motion/0c.png": "99eb0b8d496167d24a9d0be4e60eeb91120a3474af4ccfbc81601c5ee3bbcefe",
	"motion/02.png": "5b0d25fb099b525d96c21eca899ab2d1c2bdbc55f54f332f5287b1cfe5dbc94f",
	"motion/0b.png": "55c4b5024f8d912289472a8ae9215378d44267a3cf75c6986b2c4f6cc4f2a364",
	"motion/11.png": "ab3905abd8b8d40a60fe279a04ad0532aeb691e20d0d02d0e560f6a910b01ff7",
	"motion/25.png": "6560727f270f625382e07ab9fc7747502d500eba80e66a3607d0542b245b0a2a",
	"motion/00.png": "f17a6b32a48b5c86fb8e964dcceef8b07a00497c86c25d1c12cc45abad7ce235",
	"motion/28.png": "b049bbfe970b57aa3984568d2c33625b1245154f6705d6d8a912f69587659449",
	"motion/0a.png": "cb66293c8d867f8babffc6e2ba819a2648a88e2ed53a774891fc195a881ceb8f",
	"motion/36.png": "90afa59ff10512a8cc4fe09c4bb62526f14ca517c2b3f8104241a7eaa2a130c4"
}


func _initialize():
	run.call_deferred()


func run():
	var viewport := SubViewport.new()
	viewport.size = Vector2i(256, 256)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var sprite := Sprite2D.new()
	sprite.centered = false
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var shader := Shader.new()
	shader.code = (
		"""shader_type canvas_item;
render_mode unshaded;
uniform int phase;
"""
		+ FileAccess.get_file_as_string("res://game/rendering/map_motion.gdshaderinc")
		+ """
void fragment() {
	ivec2 at = ivec2(floor(UV / TEXTURE_PIXEL_SIZE));
	COLOR = vec4(map_ink(TEXTURE, at, phase), 1.);
}"""
	)
	var material := ShaderMaterial.new()
	material.shader = shader
	sprite.material = material
	viewport.add_child(sprite)
	var images := Images.new()
	var entries: Array = preload("res://data/maps/index.json").data.duplicate(true)
	var checked := {}
	var steps := 0
	var bytes := 0
	var mapped := 0
	var errors := 0
	for art in entries:
		if not art.cycle:
			continue
		mapped += 1
		var key: String = art.cycle[0]
		if checked.has(key):
			continue
		checked[key] = true
		var sheet := images.motion(art)
		bytes += sheet.get_data_size()
		sprite.texture = ImageTexture.create_from_image(sheet)
		var digest := HashingContext.new()
		digest.start(HashingContext.HASH_SHA256)
		for phase in int(art.cycle[1]):
			material.set_shader_parameter("phase", phase)
			await RenderingServer.frame_post_draw
			var image := viewport.get_texture().get_image()
			image.convert(Image.FORMAT_RGB8)
			digest.update(image.get_data())
			steps += 1
		var actual := digest.finish().hex_encode()
		if actual != ORIGINAL.get(key, ""):
			printerr("FAIL motion colors ", key, " ", actual)
			errors += 1
	if checked.size() != ORIGINAL.size() or mapped != 71 or steps != 194:
		errors += 1
	print(
		"MAP MOTION ",
		mapped,
		" maps, ",
		checked.size(),
		" tables, ",
		steps,
		" phases, ",
		bytes,
		" RGBA bytes, ",
		errors,
		" errors"
	)
	viewport.queue_free()
	await process_frame
	quit(int(errors != 0))
