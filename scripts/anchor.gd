extends StaticBody3D
# Um objeto do quarto (parede, sofa, mesa...) vindo do escaneamento do Quest.

func setup_scene(entity) -> void:
	var labels = entity.get_semantic_labels()
	var label := ""
	if labels.size() > 0:
		label = str(labels[0]).to_lower()
	if label in ["floor", "ceiling", "global_mesh", "invisible_wall_face"]:
		return
	var shape = entity.create_collision_shape()
	if shape:
		add_child(shape)
	var mesh = entity.create_mesh_instance()
	if mesh is MeshInstance3D:
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.albedo_color = Color(0.2, 0.8, 1.0, 0.18)
		mesh.material_override = mat
		mesh.add_to_group("room_mesh")
		add_child(mesh)
