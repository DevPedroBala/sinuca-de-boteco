extends Node3D
# Luva 3D (modelo CC0 de assets/hand) com dedos animados pelos botoes.

const GRIP_ROT := -PI / 4

var controller: XRController3D
var skeleton: Skeleton3D
var poses := {}          # nome -> {osso: Quaternion}
var holding := false     # segurando o taco
var bridging := false    # fazendo o apoio do taco
var tag := "L"

func setup(c: XRController3D, is_left: bool) -> void:
	controller = c
	tag = "L" if is_left else "R"
	var model: Node3D = load("res://assets/hand/Hand_Glove_%s.gltf" % tag).instantiate()
	var rot := Basis(Vector3.RIGHT, GRIP_ROT)
	model.transform = Transform3D(rot, rot * Vector3(-0.01 if is_left else 0.01, 0.0, 0.05))
	add_child(model)
	skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load("res://assets/hand/labglove_baseColor.png")
	mat.albedo_color = Color(0.30, 0.31, 0.34)   # luva de sinuca grafite
	mat.normal_enabled = true
	mat.normal_texture = load("res://assets/hand/glove_normal.png")
	mat.normal_scale = 0.3
	mat.roughness = 0.85
	mat.metallic_specular = 0.25
	for mesh in model.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = mat
	for pose_name in ["open", "grip", "shaft"]:
		var anim: Animation = load("res://assets/hand/%s_%s.res" % [pose_name, tag])
		var bones := {}
		for t in anim.get_track_count():
			if anim.track_get_type(t) != Animation.TYPE_ROTATION_3D:
				continue
			var path := anim.track_get_path(t)
			var bone := skeleton.find_bone(str(path.get_concatenated_subnames()))
			if bone >= 0:
				bones[bone] = anim.rotation_track_interpolate(t, 0.0)
		poses[pose_name] = bones

func _process(_delta: float) -> void:
	if controller == null or skeleton == null:
		return
	var trigger := controller.get_float("trigger")
	var grip := controller.get_float("grip")
	for bone in poses["open"]:
		var bone_name := skeleton.get_bone_name(bone)
		var open: Quaternion = poses["open"][bone]
		var target: Quaternion = open
		var amount := 0.0
		if holding:
			target = poses["shaft"].get(bone, open)
			amount = 1.0
		elif bridging:
			# apoio: dedos quase esticados, polegar e indicador abracando o taco
			target = poses["shaft"].get(bone, open)
			amount = 0.55 if bone_name.begins_with("Index") or bone_name.begins_with("Thumb") else 0.12
		else:
			target = poses["grip"].get(bone, open)
			amount = trigger if bone_name.begins_with("Index") else grip
		skeleton.set_bone_pose_rotation(bone, open.slerp(target, amount))

# Pontos usados para a colisao da luva com a mesa.
func probe_points() -> PackedVector3Array:
	var points := PackedVector3Array()
	for i in skeleton.get_bone_count():
		points.append(skeleton.global_transform * skeleton.get_bone_global_pose(i).origin)
	return points
