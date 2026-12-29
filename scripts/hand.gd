extends Node3D
# Mao 3D realista (modelo CC0 de assets/hand) com dedos animados pelos botoes.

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
	var model: Node3D = load("res://assets/hand/Hand_Nails_%s.gltf" % tag).instantiate()
	var rot := Basis(Vector3.RIGHT, GRIP_ROT)
	model.transform = Transform3D(rot, rot * Vector3(-0.01 if is_left else 0.01, 0.0, 0.05))
	add_child(model)
	skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	set_skin(1)
	_add_sleeve()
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

# 0 = pele clara, 1 = morena, 2 = negra
const SKINS := [["Clara", "caucasian", Color(0.90, 0.94, 0.94)], ["Morena", "caucasian", Color(0.62, 0.62, 0.60)],
	["Negra", "african", Color(1, 1, 1)]]

func set_skin(index: int) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load("res://assets/hand/%s_realistic_baseColor.png" % SKINS[index][1])
	mat.albedo_color = SKINS[index][2]
	mat.normal_enabled = true
	mat.normal_texture = load("res://assets/hand/hands_normal.png")
	mat.normal_scale = 0.6
	mat.roughness = 0.65
	mat.metallic_specular = 0.3
	for mesh in skeleton.find_children("mesh_*", "MeshInstance3D", true, false):
		mesh.material_override = mat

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
			# dedos abertos, um pouco curvados, para as juntas ficarem altas
			target = poses["grip"].get(bone, open)
			amount = 0.0 if bone_name.begins_with("Thumb") or bone_name.begins_with("Index") else 0.22
		else:
			target = poses["grip"].get(bone, open)
			amount = trigger if bone_name.begins_with("Index") else grip
		skeleton.set_bone_pose_rotation(bone, open.slerp(target, amount))

# Munhequeira: cobre o corte do pulso.
func _add_sleeve() -> void:
	var wrist := skeleton.get_bone_global_rest(skeleton.find_bone("Wrist_" + tag)).origin
	var knuckle := skeleton.get_bone_global_rest(skeleton.find_bone("Middle_Proximal_" + tag)).origin
	var out := (wrist - knuckle).normalized()
	var cyl := CylinderMesh.new()
	cyl.bottom_radius = 0.032
	cyl.top_radius = 0.033
	cyl.height = 0.04
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.06, 0.06, 0.07)
	mat.roughness = 0.95
	var sleeve := MeshInstance3D.new()
	sleeve.mesh = cyl
	sleeve.material_override = mat
	var x := out.cross(Vector3.RIGHT if absf(out.x) < 0.9 else Vector3.UP).normalized()
	sleeve.transform = Transform3D(Basis(x, out, x.cross(out)), wrist + out * 0.012)
	skeleton.add_child(sleeve)

func _bone(bone_name: String) -> Vector3:
	var at := skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(bone_name + "_" + tag)).origin
	return global_transform.affine_inverse() * at

# Apoio: mao espalmada no pano, com o taco passando POR CIMA, entre o polegar e o indicador.
func rest_under_cue(point: Vector3, cue_dir: Vector3) -> void:
	var wrist := _bone("Wrist")
	var knuckle := _bone("Index_Proximal")
	var forward := (_bone("Middle_Proximal") - wrist).normalized()
	var across := knuckle - _bone("Little_Proximal")
	var up := across.cross(forward).normalized()
	var source := Basis(forward, up, forward.cross(up))
	var flat := Vector3(cue_dir.x, 0, cue_dir.z).normalized().rotated(Vector3.UP, -0.50)
	var target := Basis(flat, Vector3.UP, flat.cross(Vector3.UP))
	var turn := target * source.transposed()
	# o "V" onde o taco corre: entre a junta do indicador e o polegar
	var notch := knuckle.lerp(_bone("Thumb_Distal"), 0.55) + up * 0.030
	global_transform = Transform3D(turn, point - Vector3.UP * 0.010 - turn * notch)

# Pontos usados para a colisao da luva com a mesa.
func probe_points() -> PackedVector3Array:
	var points := PackedVector3Array()
	for i in skeleton.get_bone_count():
		points.append(skeleton.global_transform * skeleton.get_bone_global_pose(i).origin)
	return points
