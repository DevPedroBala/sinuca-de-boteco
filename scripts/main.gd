extends Node3D

enum Mode { PLACE, PLAY }

const SIZES := [["Pequena", 0.70, 1.40], ["Boteco", 0.90, 1.80], ["Grande", 1.12, 2.24]]
const TIP_REACH := 1.20

var xr: XRInterface
var origin: XROrigin3D
var camera: XRCamera3D
var left: XRController3D
var right: XRController3D
var table: PoolTable
var cue: Node3D
var guide: MeshInstance3D
var info: Label3D
var updater: Node
var scene_manager: Node
var mode := Mode.PLACE
var size_index := 1
var message := ""
var placed := false

var locked := false
var lock_dir := Vector3.FORWARD
var lock_right := Vector3.ZERO
var last_tip := Vector3.ZERO
var tip_speed := 0.0

func _ready() -> void:
	origin = XROrigin3D.new()
	add_child(origin)
	camera = XRCamera3D.new()
	origin.add_child(camera)
	left = _controller("left_hand")
	right = _controller("right_hand")
	for pair in [[left, true], [right, false]]:
		var grip := XRController3D.new()
		grip.tracker = pair[0].tracker
		grip.pose = &"grip"
		origin.add_child(grip)
		var hand: Node3D = load("res://scripts/hand.gd").new()
		grip.add_child(hand)
		hand.setup(pair[0], pair[1])

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-65, 30, 0)
	add_child(sun)

	table = PoolTable.new()
	add_child(table)
	_apply_size()
	table.position = Vector3(0, 0, -1.6)
	table.set_physics_process(false)

	_build_cue()
	info = Label3D.new()
	info.pixel_size = 0.0008
	info.font_size = 40
	info.outline_size = 12
	info.no_depth_test = true
	info.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(info)

	updater = load("res://scripts/updater.gd").new()
	add_child(updater)
	updater.status.connect(func(t: String): message = t)
	updater.check()

	xr = XRServer.find_interface("OpenXR")
	if xr and xr.is_initialized():
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		get_viewport().use_xr = true
		get_viewport().transparent_bg = true
		xr.environment_blend_mode = XRInterface.XR_ENV_BLEND_MODE_ALPHA_BLEND
		xr.connect("session_begun", _session_begun)

func _controller(tracker: String) -> XRController3D:
	var c := XRController3D.new()
	c.tracker = tracker
	c.pose = &"aim"
	c.button_pressed.connect(_button.bind(tracker))
	origin.add_child(c)
	return c

func _session_begun() -> void:
	OS.request_permission("com.oculus.permission.USE_SCENE")
	await get_tree().create_timer(2.0).timeout
	if not ClassDB.class_exists("OpenXRFbSceneManager"):
		message = "Mapeamento do quarto indisponivel"
		return
	scene_manager = ClassDB.instantiate("OpenXRFbSceneManager")
	scene_manager.set("auto_create", false)
	scene_manager.set("default_scene", load("res://anchor.tscn"))
	origin.add_child(scene_manager)
	scene_manager.connect("openxr_fb_scene_data_missing", _scan_room)
	scene_manager.connect("openxr_fb_scene_capture_completed", _scan_done)
	scene_manager.call("create_scene_anchors")

func _scan_room() -> void:
	if scene_manager:
		scene_manager.call("request_scene_capture")

func _scan_done(success: bool) -> void:
	if not success:
		return
	if scene_manager.call("are_scene_anchors_created"):
		scene_manager.call("remove_scene_anchors")
	scene_manager.call("create_scene_anchors")

func _button(action: String, tracker: String) -> void:
	var is_right := tracker == "right_hand"
	if action == "menu_button":
		updater.download()
	elif mode == Mode.PLACE:
		if is_right and action == "trigger_click":
			placed = true
			mode = Mode.PLAY
			table.set_physics_process(true)
			_show_room(false)
		elif not is_right and action == "ax_button":
			size_index = (size_index + 1) % SIZES.size()
			_apply_size()
		elif not is_right and action == "by_button":
			_scan_room()
	else:
		if not is_right and action == "by_button":
			mode = Mode.PLACE
			table.set_physics_process(false)
			_show_room(true)
		elif is_right and action == "by_button":
			table.rack()

func _apply_size() -> void:
	table.setup(SIZES[size_index][1], SIZES[size_index][2])

func _show_room(value: bool) -> void:
	for m in get_tree().get_nodes_in_group("room_mesh"):
		m.visible = value

func _process(delta: float) -> void:
	var forward := -camera.global_transform.basis.z
	forward.y = 0
	forward = forward.normalized()
	info.global_position = camera.global_position + forward * 1.3 + Vector3(0, -0.15, 0)
	var rstick := right.get_vector2("primary")
	var lstick := left.get_vector2("primary")
	if mode == Mode.PLACE:
		cue.visible = false
		guide.visible = false
		_place(delta, rstick, lstick)
		var warn := "\n!! A mesa esta batendo em algo !!" if _blocked() else ""
		info.text = "POSICIONAR (mesa %s)\nAponte para o chao com o controle direito\nAnalogico direito: girar | esquerdo: altura\nX: tamanho | Y: escanear o quarto\nGatilho direito: confirmar\n%s%s" % [SIZES[size_index][0], message, warn]
	else:
		info.text = message if message != "" else ""
		_play(delta)

func _place(delta: float, rstick: Vector2, lstick: Vector2) -> void:
	var from := right.global_position
	var dir := -right.global_transform.basis.z
	if dir.y < -0.15:
		var t := -from.y / dir.y
		var hit := from + dir * t
		if t > 0 and from.distance_to(hit) < 5.0:
			table.global_position = table.global_position.lerp(Vector3(hit.x, 0, hit.z), minf(delta * 8.0, 1.0))
	if absf(rstick.x) > 0.3:
		table.rotate_y(-rstick.x * delta * 1.5)
	if absf(lstick.y) > 0.5:
		table.set_height(table.height + lstick.y * delta * 0.15)

func _blocked() -> bool:
	var shape := BoxShape3D.new()
	shape.size = Vector3(table.width + 0.24, 0.8, table.length + 0.24)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = table.global_transform.translated(Vector3(0, 0.5, 0))
	return not get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()

func _build_cue() -> void:
	cue = Node3D.new()
	add_child(cue)
	# pedacos: cabo, haste, ponteira, giz. O eixo -Z aponta para a ponta.
	var parts := [[0.016, 0.45, 1.175, Color(0.12, 0.05, 0.02)], [0.010, 0.93, 0.485, Color(0.80, 0.62, 0.36)],
		[0.0068, 0.02, 0.012, Color(0.95, 0.93, 0.85)], [0.0068, 0.006, 0.0, Color(0.15, 0.35, 0.75)]]
	for p in parts:
		var mi := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = p[0]
		cyl.bottom_radius = p[0]
		cyl.height = p[1]
		mi.mesh = cyl
		var m := StandardMaterial3D.new()
		m.albedo_color = p[3]
		m.roughness = 0.35
		mi.material_override = m
		mi.rotation.x = PI / 2
		mi.position.z = p[2]
		cue.add_child(mi)
	guide = MeshInstance3D.new()
	var line := BoxMesh.new()
	line.size = Vector3(0.003, 0.001, 1.0)
	guide.mesh = line
	var gm := StandardMaterial3D.new()
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.albedo_color = Color.WHITE
	guide.material_override = gm
	add_child(guide)

func _play(delta: float) -> void:
	var back := right.global_position
	var front := left.global_position
	if back.distance_to(front) < 0.1:
		return
	var want_lock := right.get_float("trigger") > 0.6
	var dir := (front - back).normalized()
	var tip := back + dir * TIP_REACH
	if want_lock and not locked:
		lock_dir = dir
		lock_right = back
		last_tip = tip
		tip_speed = 0.0
	locked = want_lock
	if locked:
		# com o gatilho apertado o taco so anda para frente e para tras
		dir = lock_dir
		tip = lock_right + dir * (TIP_REACH + (back - lock_right).dot(dir))
	cue.visible = true
	cue.global_position = tip
	cue.look_at(tip + dir, Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT)

	var can_shoot := not table.moving()
	var ball: Vector3 = table.ball_world(table.cue_ball())
	var flat := Vector3(dir.x, 0, dir.z).normalized()
	guide.visible = can_shoot
	if can_shoot:
		guide.global_position = ball + flat * 0.28
		guide.look_at(guide.global_position + flat, Vector3.UP)
		guide.scale.z = 0.5

	var speed := (tip - last_tip).dot(dir) / maxf(delta, 0.001)
	tip_speed = lerpf(tip_speed, speed, 0.6)
	if can_shoot and locked and speed > 0.05:
		var closest := Geometry3D.get_closest_point_to_segment(ball, last_tip, tip)
		if closest.distance_to(ball) < PoolTable.R + 0.007 and last_tip.distance_to(ball) >= PoolTable.R:
			_hit(ball, dir, flat, last_tip)
	last_tip = tip

func _hit(ball: Vector3, dir: Vector3, flat: Vector3, from: Vector3) -> void:
	var rel := from - ball
	var off := rel - dir * rel.dot(dir)
	var side_axis := dir.cross(Vector3.UP).normalized()
	var high := clampf(off.y / PoolTable.R, -0.6, 0.6)
	var lateral := clampf(off.dot(side_axis) / PoolTable.R, -0.6, 0.6)
	var local := table.global_transform.basis.inverse() * flat
	var power := clampf(tip_speed * 1.25, 0.1, 6.0)
	table.strike(Vector2(local.x, local.z).normalized(), power, high, lateral)
	message = ""
	right.trigger_haptic_pulse("haptic", 0.0, clampf(power / 4.0, 0.2, 1.0), 0.08, 0.0)
	left.trigger_haptic_pulse("haptic", 0.0, 0.2, 0.05, 0.0)
