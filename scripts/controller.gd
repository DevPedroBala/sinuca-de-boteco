extends Node3D
# Mostra o controle do Quest. Usa o modelo oficial da Meta; se ele nao carregar,
# fica um controle simples desenhado aqui.

var fallback: Node3D
var official: Node3D

func setup(is_left: bool) -> void:
	fallback = Node3D.new()
	fallback.rotation.x = -PI / 4
	add_child(fallback)
	var body := StandardMaterial3D.new()
	body.albedo_color = Color(0.85, 0.85, 0.83)
	body.roughness = 0.5
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.10, 0.10, 0.11)
	dark.roughness = 0.4
	var handle := CapsuleMesh.new()
	handle.radius = 0.019
	handle.height = 0.11
	_part(handle, body, Vector3(0, -0.02, 0.01))
	var face := CylinderMesh.new()
	face.top_radius = 0.034
	face.bottom_radius = 0.030
	face.height = 0.018
	_part(face, dark, Vector3(0, 0.040, -0.008))
	var stick := CylinderMesh.new()
	stick.top_radius = 0.009
	stick.bottom_radius = 0.007
	stick.height = 0.014
	_part(stick, dark, Vector3(0.008 if is_left else -0.008, 0.055, -0.016))
	for i in 2:
		var button := CylinderMesh.new()
		button.top_radius = 0.0065
		button.bottom_radius = 0.0065
		button.height = 0.005
		_part(button, body, Vector3(-0.012 + i * 0.016 if is_left else 0.012 - i * 0.016, 0.051, 0.006 - i * 0.012))
	if ClassDB.class_exists("OpenXRFbRenderModel"):
		official = ClassDB.instantiate("OpenXRFbRenderModel")
		official.set("render_model_type", 0 if is_left else 1)
		add_child(official)

func _part(mesh: Mesh, mat: Material, at: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = at
	fallback.add_child(mi)

# pontos do controle (em relacao a mao) que nao podem entrar na mesa
const SHAPE := [Vector3(0, 0, 0), Vector3(0, 0.035, -0.055), Vector3(0.045, 0.025, -0.030),
	Vector3(-0.045, 0.025, -0.030), Vector3(0, -0.055, 0.055), Vector3(0, 0.050, 0.010)]

func rest_on(table: PoolTable) -> void:
	position = Vector3.ZERO
	var lift := 0.0
	for point in SHAPE:
		var p := to_global(point)
		var top := table.surface_height(p)
		if top > -INF and p.y > top - 0.25:
			lift = maxf(lift, top + 0.008 - p.y)
	if lift > 0.0:
		global_position += Vector3(0, lift, 0)

func _process(_delta: float) -> void:
	if official and fallback.visible and official.call("has_render_model_node"):
		fallback.visible = false
