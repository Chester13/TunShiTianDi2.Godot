extends SceneTree
## 窗口测试。每个原像素直接输出遮光率、接触影与表面编号，排除配色、动画和景深。
const PROFILE = preload("res://game/rendering/shadow_relief.gd")
const S = PROFILE.Surface
const TEST_SHADER = """
shader_type canvas_item;
render_mode unshaded;
#include "res://game/rendering/perspective.gdshaderinc"
#include "res://game/battle/canvas_color.gdshaderinc"
uniform bool city;
uniform int bank_id;
uniform int kind;
uniform float cloud_strength;
ivec3 scenery(vec2 p){return cell(p);}
#include "res://game/rendering/mountain_sky.gdshaderinc"
#include "res://game/rendering/terrain_shadow.gdshaderinc"
void fragment(){
 vec2 p=FRAGCOORD.xy;
 ivec3 tile=scenery(p);
 vec4 s=tile_relief(tile,p);
 int type=surface_id(s);
 float contact=0.;
 float shade=0.;
 if(type==0 || type==BRIDGE)shade=ground_occlusion(tile.x,p,height_at(s,p.y/16.),contact);
 COLOR=vec4(shade,contact,s.r,1.);
}
"""

var app
var probe := ShaderMaterial.new()


func _initialize():
	call_deferred("run")


func frame(code: String) -> Image:
	app.open_map(app.by_code[code])
	for param in ["kind", "bank_id", "city", "shadow_atlas", "grid"]:
		probe.set_shader_parameter(param, app.mat.get_shader_parameter(param))
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func run():
	app = load("res://game/maps.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	app.hide()
	app.get_node("Overlay").hide()
	var target := ColorRect.new()
	target.size = Vector2(768, 544)
	probe.shader = Shader.new()
	probe.shader.code = TEST_SHADER
	target.material = probe
	root.add_child(target)
	var image: Image = await frame("02")
	# 东侧的长墙覆盖九行，沿整段墙脚检查一代的连续衰减曲线。
	for y in range(16 * 16, 25 * 16):
		for x in 16:
			var actual := image.get_pixel(31 * 16 + x, y)
			var reach := (x + .5) / (16. * .756)
			assert(absf(actual.r - (1. - smoothstep(.08, 1.05, reach))) < .01, "Wall seam %d,%d" % [x, y])
			assert(
				absf(actual.g - .46 * (1. - smoothstep(0., .36, reach))) < .012, "Wall contact %d,%d" % [x, y]
			)
	# 武器店的影子朝右下，屋顶、墙身和桥板本身不投出第二道地面影。
	assert(image.get_pixel(13 * 16 + 8, 23 * 16 + 8).b8 == S.ROOF)
	assert(image.get_pixel(13 * 16 + 8, 24 * 16 + 8).b8 == S.WALL)
	assert(image.get_pixel(10 * 16 + 8, 18 * 16 + 8).b8 == S.BRIDGE)
	assert(image.get_pixel(16 * 16 + 4, 24 * 16 + 4).r > .95)
	assert(image.get_pixel(16 * 16 + 17, 24 * 16 + 4).r == 0.)
	assert(image.get_pixel(12 * 16 - 4, 24 * 16 + 4).r == 0.)
	assert(image.get_pixel(10 * 16 + 8, 18 * 16 + 8).r == 0.)
	assert(image.get_pixel(8 * 16 + 2, 14 * 16 + 8).b8 == S.GROUND)
	assert(image.get_pixel(8 * 16 + 3, 14 * 16 + 8).b8 == S.WALL)
	print("PASS city wall continuity, roof shadow, bridge, palace contour")
	image = await frame("28")
	# 邪马台主殿的台阶与栏杆等高，底下六格不能出现半排屋顶投下的长方块。
	for x in range(37, 42):
		assert(image.get_pixel(x * 16 + 8, 22 * 16 + 5).b8 == S.WALL)
		assert(image.get_pixel(x * 16 + 8, 23 * 16 + 7).r == 0.)
	assert(image.get_pixel(42 * 16 + 10, 22 * 16 + 10).b8 == S.GROUND)
	print("PASS Yamatai temple stair shadow and eaves")
	image = await frame("0D")
	assert(image.get_pixel(7 * 16 + 8, 3 * 16 + 8).b8 == S.HALL_SCREEN)
	assert(image.get_pixel(7 * 16 + 8, 5 * 16 + 12).b8 == S.HALL_PROP)
	assert(image.get_pixel(1 * 16 + 8, 4 * 16 + 8).b8 == S.PILLAR)
	assert(image.get_pixel(2 * 16 + 2, 4 * 16 + 8).g > .5)
	assert(image.get_pixel(8 * 16, 5 * 16 + 10).g > .5)
	assert(image.get_pixel(8 * 16 + 6, 5 * 16 + 10).g == 0.)
	print("PASS hall pillar and throne contact")
	image = await frame("51")
	assert(image.get_pixel(23 * 16 + 8, 5 * 16 + 8).b8 == S.CHEST)
	assert(image.get_pixel(24 * 16, 5 * 16 + 8).g > .75)
	assert(image.get_pixel(24 * 16 + 7, 5 * 16 + 8).g == 0.)
	assert(image.get_pixel(25 * 16, 1 * 16).b8 == S.GROUND)
	print("PASS cave chest and brazier cutout")
	image = await frame("P37-5")
	assert(image.get_pixel(30 * 16 + 7, 17 * 16 + 6).b8 == S.CITY_WALL)
	assert(image.get_pixel(30 * 16 + 7, 18 * 16 + 6).b8 == S.GROUND)
	assert(image.get_pixel(30 * 16 + 7, 18 * 16 + 14).r == 0.)
	print("PASS village wall shadow ends at ground")
	# 抠出的树根和旧暗带不能再成为投影源。分别核对林缘、岸边与单株树。
	image = await frame("05")
	assert(image.get_pixel(20 * 16 + 6, 2 * 16 + 9).b8 == S.LEAVES)
	assert(image.get_pixel(20 * 16 + 11, 2 * 16 + 9).b8 == S.GROUND)
	assert(image.get_pixel(28 * 16 + 8, 3 * 16 + 7).b8 == S.LEAVES)
	assert(image.get_pixel(28 * 16 + 8, 3 * 16 + 15).b8 == S.GROUND)
	image = await frame("27")
	assert(image.get_pixel(12 * 16 + 6, 3 * 16 + 9).b8 == S.LEAVES)
	assert(image.get_pixel(12 * 16 + 11, 3 * 16 + 9).b8 == S.GROUND)
	for place in [["02", 17, 3], ["2C", 13, 6]]:
		image = await frame(place[0])
		var at := Vector2i(place[1], place[2]) * 16
		assert(image.get_pixelv(at + Vector2i(8, 13)).b8 == S.LEAVES)
		assert(image.get_pixelv(at + Vector2i(11, 14)).b8 == S.GROUND)
	print("PASS forest trunks, shore, city and camp tree cutouts")
	quit()
