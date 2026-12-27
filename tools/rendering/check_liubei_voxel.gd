extends SceneTree


# 使用 Godot 自己的 GLTFDocument 载入两姿势，不用导入到正式项目。
func _initialize():
	call_deferred("verify")


func verify():
	var directory = OS.get_cmdline_user_args()[0]
	var error_count = 0
	for phase in ["A", "B"]:
		var gltf = GLTFDocument.new()
		var state = GLTFState.new()
		var path = directory.path_join("LiuBei_" + phase + ".glb")
		if gltf.append_from_file(path, state) != OK:
			printerr("Cannot import ", path)
			error_count += 1
			continue
		var model = gltf.generate_scene(state)
		root.add_child(model)
		var obj = (
			model
			if model is MeshInstance3D
			else model.find_children("*", "MeshInstance3D", true, false).front()
		)
		var mesh: Mesh = obj.mesh
		var data = mesh.surface_get_arrays(0)
		var material = mesh.surface_get_material(0)
		var colors: PackedColorArray = data[Mesh.ARRAY_COLOR]
		var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX]
		var distinct: Dictionary = {}
		for color in colors:
			distinct[color.to_html(false)] = true
		print(
			phase,
			" ",
			mesh.get_aabb(),
			" vertices=",
			vertices.size(),
			" colors=",
			colors.size(),
			" unique=",
			distinct.size(),
			" triangles=",
			indices.size() / 3,
			" albedo=",
			material.vertex_color_use_as_albedo
		)
		if (
			!material.vertex_color_use_as_albedo
			or distinct.size() < 18
			or vertices.size() != colors.size()
			or indices.size() < 6000
			or !is_equal_approx(mesh.get_aabb().size.y, 1.6)
		):
			error_count += 1
		model.free()
	print("GLB IMPORT errors=", error_count)
	quit(int(error_count > 0))
