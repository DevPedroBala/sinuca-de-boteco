extends Node3D
# Mao simples (provisoria) com dedos que dobram. Sera trocada por um modelo 3D.

var controller: XRController3D
var fingers: Array[Node3D] = []

func setup(c: XRController3D, is_left: bool) -> void:
	controller = c
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color(0.72, 0.50, 0.36)
	skin.roughness = 0.7
	var palm := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(0.032, 0.085, 0.08)
	palm.mesh = pm
	palm.material_override = skin
	var mirror := -1.0 if is_left else 1.0
	palm.position = Vector3(mirror * 0.028, 0, 0.02)
	add_child(palm)
	for i in 4:
		var parent: Node3D = self
		var offset := Vector3(mirror * 0.028, 0.032 - i * 0.022, -0.02)
		for seg in 3:
			var joint := Node3D.new()
			joint.position = offset
			parent.add_child(joint)
			var mi := MeshInstance3D.new()
			var cap := CapsuleMesh.new()
			cap.radius = 0.0095 - seg * 0.0008
			cap.height = 0.042
			mi.mesh = cap
			mi.material_override = skin
			mi.rotation.x = PI / 2
			mi.position.z = -0.015
			joint.add_child(mi)
			joint.set_meta("finger", i)
			joint.set_meta("side", mirror)
			fingers.append(joint)
			parent = joint
			offset = Vector3(0, 0, -0.03)
	var thumb := MeshInstance3D.new()
	var tm := CapsuleMesh.new()
	tm.radius = 0.012
	tm.height = 0.065
	thumb.mesh = tm
	thumb.material_override = skin
	thumb.position = Vector3(mirror * 0.012, 0.045, -0.005)
	thumb.rotation = Vector3(PI / 2.4, mirror * 0.4, 0)
	add_child(thumb)

func _process(_delta: float) -> void:
	if controller == null:
		return
	var trigger := controller.get_float("trigger")
	var grip := controller.get_float("grip")
	for joint in fingers:
		var index: int = joint.get_meta("finger")
		var side: float = joint.get_meta("side")
		var amount := trigger if index == 0 else grip
		joint.rotation.y = side * lerpf(0.45, 1.35, amount)
