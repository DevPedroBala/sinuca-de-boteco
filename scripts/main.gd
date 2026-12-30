extends Node3D

enum Mode { PLACE, PLAY }

const SIZES := [["Mini", 0.55, 1.10], ["Pequena", 0.70, 1.40], ["Media", 0.90, 1.80], ["Grande", 1.12, 2.24]]
const CUE_LENGTH := 1.40
const TIP_REACH := 1.10        # da mao direita ate a ponta, segurando com uma mao
const BRIDGE_GRAB := 0.14      # distancia para a mao esquerda pegar o apoio
const TIP_R := 0.007

var xr: XRInterface
var origin: XROrigin3D
var camera: XRCamera3D
var left: XRController3D
var right: XRController3D
var left_grip: XRController3D
var right_grip: XRController3D
var left_hand: Node3D
var right_hand: Node3D
var table: PoolTable
var cue: Node3D
var guide: MeshInstance3D
var info: Label3D
var updater: Node
var scene_manager: Node
var mode := Mode.PLACE
var size_index := 1
var message := ""

var menu: Label3D
var guide_on := true
var sounds: Node3D
var game: Node3D
var last_real_butt := Vector3.ZERO
var menu_open := false
var menu_index := 0
var stick_free := true

var held := false              # taco na mao direita (grip)
var parked := false            # taco seguro so pela esquerda
var grip_was := false
var zone_was := false
var reach := TIP_REACH         # da mao direita ate a ponta (onde voce esta segurando)
var bridged := false           # mao esquerda apoiando (grip)
var locked := false            # gatilho: taco so vai para frente e para tras
var lock_dir := Vector3.FORWARD
var lock_back := Vector3.ZERO
var last_tip := Vector3.ZERO
var last_real_tip := Vector3.ZERO   # ponta que aparece na tela, usada na colisao
var had_tip := false
var tip_speed := 0.0

func _ready() -> void:
	origin = XROrigin3D.new()
	add_child(origin)
	camera = XRCamera3D.new()
	origin.add_child(camera)
	left = _controller("left_hand", &"aim")
	right = _controller("right_hand", &"aim")
	left_grip = _controller("left_hand", &"grip")
	right_grip = _controller("right_hand", &"grip")
	left_hand = _hand(left_grip, true)
	right_hand = _hand(right_grip, false)
	_build_environment()
	var config := ConfigFile.new()
	if config.load("user://config.cfg") == OK:
		guide_on = config.get_value("player", "guide", true)
		size_index = clampi(config.get_value("player", "size", 1), 0, SIZES.size() - 1)

	table = PoolTable.new()
	add_child(table)
	_apply_size()
	table.position = Vector3(0, 0, -1.6)
	table.set_physics_process(false)
	table.knocked.connect(_on_knock)
	table.pocketed.connect(func(at: Vector3): sounds.play("pocket", at, 1.0))
	sounds = load("res://scripts/sounds.gd").new()
	add_child(sounds)
	game = load("res://scripts/match.gd").new()
	add_child(game)
	game.setup(self)
	game.vs_machine = config.get_value("player", "machine", true)
	game.level = clampi(config.get_value("player", "level", 1), 0, 2)

	_build_cue()
	info = Label3D.new()
	info.pixel_size = 0.0008
	info.font_size = 40
	info.outline_size = 12
	info.no_depth_test = true
	info.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(info)
	menu = Label3D.new()
	menu.pixel_size = 0.001
	menu.font_size = 44
	menu.outline_size = 16
	menu.no_depth_test = true
	menu.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	menu.visible = false
	add_child(menu)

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

func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.9, 0.92, 0.95)
	env.ambient_light_energy = 0.55
	# ceu usado so nos reflexos (bolas e madeira)
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.85, 0.88, 0.95)
	sky_mat.sky_horizon_color = Color(0.55, 0.52, 0.48)
	sky_mat.ground_horizon_color = Color(0.35, 0.30, 0.26)
	sky_mat.ground_bottom_color = Color(0.12, 0.10, 0.09)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.sky = sky
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-62, 35, 0)
	sun.light_energy = 0.9
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-40, -140, 0)
	fill.light_energy = 0.3
	add_child(fill)

func _controller(tracker: String, pose: StringName) -> XRController3D:
	var c := XRController3D.new()
	c.tracker = tracker
	c.pose = pose
	if pose == &"aim":
		c.button_pressed.connect(_button.bind(tracker))
	origin.add_child(c)
	return c

func _hand(grip: XRController3D, is_left: bool) -> Node3D:
	var model: Node3D = load("res://scripts/controller.gd").new()
	grip.add_child(model)
	model.setup(is_left)
	return model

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
	# so o botao MENU (tres tracinhos) abre opcoes; X, Y e B nao fazem nada no jogo
	if action == "menu_button":
		_set_menu(not menu_open)
	elif menu_open:
		if is_right and (action == "trigger_click" or action == "ax_button"):
			_choose(_menu_items()[menu_index][0])
	elif mode == Mode.PLACE and is_right and action == "trigger_click":
		mode = Mode.PLAY
		table.set_physics_process(true)
		_show_room(false)

func _menu_items() -> Array:
	var items := [["back", "Voltar ao jogo"]]
	if mode == Mode.PLAY:
		items.append(["rack", "Nova partida (arrumar as bolas)"])
		items.append(["move", "Mudar a mesa de lugar"])
	items.append(["size", "Tamanho da mesa: %s" % SIZES[size_index][0]])
	if mode == Mode.PLACE:
		items.append(["scan", "Escanear o quarto"])
	items.append(["rival", "Adversario: %s" % ("Maquina" if game.vs_machine else "Nenhum (treino)")])
	if game.vs_machine:
		items.append(["level", "Nivel da maquina: %s" % game.LEVELS[game.level][0]])
	items.append(["guide", "Linha guia: %s" % ("Ligada" if guide_on else "Desligada")])
	items.append(["update", "Atualizar o jogo" + (" (nova versao!)" if updater.has_update() else "")])
	return items

func _set_menu(open: bool) -> void:
	menu_open = open
	menu_index = 0
	menu.visible = open
	table.set_physics_process(not open and mode == Mode.PLAY)
	if open:
		# aparece na frente do jogador e fica parado
		var forward := -camera.global_transform.basis.z
		forward.y = 0
		menu.global_position = camera.global_position + forward.normalized() * 1.0 + Vector3(0, -0.1, 0)

func _choose(id: String) -> void:
	match id:
		"back":
			_set_menu(false)
		"rack":
			table.rack()
			_set_menu(false)
		"move":
			mode = Mode.PLACE
			_show_room(true)
			_set_menu(false)
		"size":
			size_index = (size_index + 1) % SIZES.size()
			_apply_size()
			_save_choices()
		"scan":
			_set_menu(false)
			_scan_room()
		"rival":
			game.vs_machine = not game.vs_machine
			game.reset()
			_save_choices()
		"level":
			game.level = (game.level + 1) % 3
			_save_choices()
		"guide":
			guide_on = not guide_on
			_save_choices()
		"update":
			_set_menu(false)
			if updater.has_update():
				updater.download()
			else:
				message = "Procurando atualizacao..."
				updater.check(true)

func _save_choices() -> void:
	var config := ConfigFile.new()
	config.set_value("player", "guide", guide_on)
	config.set_value("player", "machine", game.vs_machine)
	config.set_value("player", "level", game.level)
	config.set_value("player", "size", size_index)
	config.save("user://config.cfg")

func _update_menu() -> void:
	var y := right.get_vector2("primary").y
	var items := _menu_items()
	if absf(y) < 0.3:
		stick_free = true
	elif stick_free and absf(y) > 0.6:
		stick_free = false
		menu_index = posmod(menu_index - int(signf(y)), items.size())
	var text := "MENU  (versao %d)\n\n" % updater.build
	for i in items.size():
		text += ("> %s <\n" if i == menu_index else "%s\n") % items[i][1]
	menu.text = text + "\nAnalogico direito: escolher\nGatilho direito: confirmar"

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
	info.visible = not menu_open
	if menu_open:
		had_tip = false
		locked = false
		guide.visible = false
		game.hide_all()
		_update_menu()
	elif mode == Mode.PLACE:
		held = false
		parked = false
		bridged = false
		cue.visible = false
		guide.visible = false
		game.hide_all()
		_place(delta, right.get_vector2("primary"), left.get_vector2("primary"))
		var warn := "\n!! A mesa esta batendo em algo !!" if _blocked() else ""
		info.text = "POSICIONAR (mesa %s)\nAponte para o chao com o controle direito\nAnalogico direito: girar | esquerdo: altura\nBotao MENU: tamanho e escaneamento\nGatilho direito: confirmar\n%s%s" % [SIZES[size_index][0], message, warn]
	else:
		info.text = message
		_adjust_table(delta)
		game.update(delta)
		_play(delta)
	for model in [left_hand, right_hand]:
		if mode == Mode.PLAY:
			model.rest_on(table)
		else:
			model.position = Vector3.ZERO

# Durante o jogo: analogico direito (para os lados) gira a mesa, esquerdo arrasta.
# Para frente/tras no direito continua deslizando o taco.
func _adjust_table(delta: float) -> void:
	var turn := right.get_vector2("primary")
	var move := left.get_vector2("primary")
	var rotating := absf(turn.x) > 0.5 and absf(turn.x) > absf(turn.y)
	var moving := move.length() > 0.3
	if not rotating and not moving:
		return
	if rotating:
		table.rotate_y(-turn.x * delta * 1.2)
	if moving:
		# frente e lados em relacao para onde voce esta olhando
		var look := -camera.global_transform.basis.z
		look.y = 0
		look = look.normalized()
		var side := look.cross(Vector3.UP)
		table.global_position += (side * move.x + look * move.y) * delta * 0.6
	# a mesa andou: o taco parado nao pode contar como tacada nem empurrar bola
	had_tip = false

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
	shape.size = Vector3(table.width + 0.27, 0.8, table.length + 0.27)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = table.global_transform.translated(Vector3(0, 0.5, 0))
	return not get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()

func _build_cue() -> void:
	cue = _make_cue()
	add_child(cue)
	guide = MeshInstance3D.new()
	var line := BoxMesh.new()
	line.size = Vector3(0.003, 0.001, 1.0)
	guide.mesh = line
	var gm := StandardMaterial3D.new()
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.albedo_color = Color(1, 1, 1, 0.55)
	guide.material_override = gm
	add_child(guide)

func _make_cue() -> Node3D:
	var stick := Node3D.new()
	# [raio ponta, raio cabo, comprimento, centro, cor, aspereza]. +Z vai da ponta para o cabo.
	var parts := [
		[0.0062, 0.0062, 0.008, 0.004, Color(0.10, 0.30, 0.70), 0.9],
		[0.0064, 0.0066, 0.022, 0.019, Color(0.95, 0.93, 0.85), 0.3],
		[0.0066, 0.0110, 0.800, 0.430, Color(0.82, 0.65, 0.40), 0.25],
		[0.0112, 0.0114, 0.014, 0.837, Color(0.80, 0.62, 0.28), 0.2],
		[0.0110, 0.0130, 0.256, 0.972, Color(0.16, 0.05, 0.02), 0.15],
		[0.0134, 0.0142, 0.240, 1.220, Color(0.04, 0.04, 0.045), 0.85],
		[0.0142, 0.0152, 0.060, 1.370, Color(0.16, 0.05, 0.02), 0.15]]
	for p in parts:
		var mi := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.bottom_radius = p[0]
		cyl.top_radius = p[1]
		cyl.height = p[2]
		mi.mesh = cyl
		var m := StandardMaterial3D.new()
		m.albedo_color = p[4]
		m.roughness = p[5]
		mi.material_override = m
		mi.rotation.x = PI / 2
		mi.position.z = p[3]
		stick.add_child(mi)
	return stick

func _play(delta: float) -> void:
	var back := right_grip.global_position
	var front := left_grip.global_position
	_hold_cue(back, front)

	if not held:
		# guardado nas costas (some) ou parado na mao esquerda
		locked = false
		had_tip = false
		guide.visible = false
		cue.visible = parked
		if not parked:
			bridged = false
			if message == "":
				info.text = "Pegue o taco nas costas:\nmao direita atras do ombro + botao lateral"
		return

	# analogico direito desliza o taco na mao (nao mexe com o gatilho apertado)
	var slide := right.get_vector2("primary").y
	if absf(slide) > 0.5 and absf(slide) > absf(right.get_vector2("primary").x) and right.get_float("trigger") <= 0.6:
		reach = clampf(reach + slide * delta * 0.6, 0.25, 1.35)
		had_tip = false

	# apoio: grip esquerdo perto da haste do taco
	var forward := -right.global_transform.basis.z
	if left.get_float("grip") > 0.5:
		if not bridged:
			var near := Geometry3D.get_closest_point_to_segment(front, back, back + forward * reach)
			bridged = near.distance_to(front) < BRIDGE_GRAB and back.distance_to(front) > 0.2
	else:
		bridged = false

	var dir := forward
	var grip_back := back
	if bridged and back.distance_to(front) > 0.1:
		dir = _bridge_direction(back, front)

	var want_lock := right.get_float("trigger") > 0.6
	if want_lock and not locked:
		lock_dir = dir
		lock_back = back
		had_tip = false
		tip_speed = 0.0
	locked = want_lock
	if locked:
		dir = lock_dir
		grip_back = lock_back + dir * (back - lock_back).dot(dir)

	var tip := grip_back + dir * reach
	var can_shoot: bool = not table.moving() and not table.shot and game.player_turn()
	var ball: Vector3 = table.ball_world(table.cue_ball())
	# pose do taco ja sem atravessar a mesa: e a mesma na tela e na tacada
	var lifted := _lift_over_table(tip, tip - dir * CUE_LENGTH)
	var real_tip: Vector3 = lifted[0]
	var real_dir: Vector3 = (real_tip - lifted[1]).normalized()
	var hit := false
	if can_shoot and had_tip:
		var speed := (tip - last_tip).dot(dir) / maxf(delta, 0.001)
		tip_speed = lerpf(tip_speed, speed, 0.6)
		if speed > 0.05 and last_real_tip.distance_to(ball) >= PoolTable.R:
			var closest := Geometry3D.get_closest_point_to_segment(ball, last_real_tip, real_tip)
			if closest.distance_to(ball) < PoolTable.R + TIP_R:
				_hit(ball, real_dir, last_real_tip)
				hit = true
	if had_tip and not hit and game.player_turn():
		table.nudge(real_tip, lifted[1], last_real_tip, last_real_butt, delta)
	last_tip = tip
	last_real_tip = real_tip
	last_real_butt = lifted[1]
	had_tip = true

	# o taco nao entra nas bolas: a parte que entraria fica encostada na superficie
	var shown_tip := _stop_at_balls(lifted[1], real_tip)
	cue.visible = true
	cue.global_position = shown_tip
	cue.look_at(shown_tip + real_dir, Vector3.UP if absf(real_dir.y) < 0.99 else Vector3.RIGHT)

	var flat := Vector3(dir.x, 0, dir.z).normalized()
	var to_ball := ball - real_tip
	to_ball.y = 0
	var ahead := to_ball.dot(flat)
	var side := (to_ball - flat * ahead).length()
	guide.visible = guide_on and can_shoot and not hit and ahead > 0.0 and ahead < 0.45 and side < PoolTable.R * 1.3
	if guide.visible:
		var span := _guide_length(table.cue_ball().pos, flat)
		guide.global_position = ball + flat * (PoolTable.R + span / 2.0)
		guide.look_at(guide.global_position + flat, Vector3.UP)
		guide.scale = Vector3(1, 1, span)

# mao atras do ombro (ou da cabeca): e onde o taco fica guardado
func _on_back(hand: Vector3) -> bool:
	var rel := hand - camera.global_position
	var look := -camera.global_transform.basis.z
	look.y = 0
	var flat := Vector3(rel.x, 0, rel.z)
	return rel.y > -0.65 and flat.length() < 0.8 and flat.dot(look.normalized()) < 0.08

# Pegar e soltar o taco. Sai das costas; na mesa da para trocar a mao direita de lugar
# enquanto a esquerda segura.
func _hold_cue(back: Vector3, front: Vector3) -> void:
	var grip := right.get_float("grip") > 0.5
	var left_grip_on := left.get_float("grip") > 0.5
	var zone := not held and _on_back(back)
	if zone and not zone_was:
		right.trigger_haptic_pulse("haptic", 0.0, 0.15, 0.03, 0.0)
	zone_was = zone
	if grip and not grip_was and not held:
		var taken := false
		if parked:
			var tip := cue.global_position
			var butt := tip + cue.global_transform.basis.z * CUE_LENGTH
			var near := Geometry3D.get_closest_point_to_segment(back, tip, butt)
			if near.distance_to(back) < 0.22:
				reach = clampf(near.distance_to(tip), 0.25, 1.35)
				taken = true
		if not taken and zone:
			reach = TIP_REACH
			taken = true
		if taken:
			held = true
			parked = false
			right.trigger_haptic_pulse("haptic", 0.0, 0.4, 0.05, 0.0)
	elif not grip and held:
		held = false
		parked = bridged and left_grip_on
	if parked and not left_grip_on:
		parked = false
	grip_was = grip

# Com apoio: a mao da frente so nao afunda na mesa; para cima ela e livre.
func _bridge_direction(back: Vector3, front: Vector3) -> Vector3:
	front.y += 0.045   # o taco passa por cima do controle
	var top: float = table.to_global(Vector3(0, table.height, 0)).y
	front.y = maxf(front.y, top + 0.040)
	var dir := (front - back).normalized()
	# mao apoiada baixa e taco quase deitado: uma ajudinha para a ponta pegar na bola.
	# mao levantada ou taco inclinado (de cima para baixo): nenhuma correcao.
	if dir.y < -0.20 or front.y > top + 0.11:
		return dir
	front.y = minf(front.y, top + 0.085)
	var tip := back + (front - back).normalized() * reach
	tip.y = clampf(tip.y, top + 0.012, top + 0.044)
	return (tip - back).normalized()

# Ate onde a linha de mira vai antes de tocar em uma bola ou na tabela.
func _guide_length(from: Vector2, flat: Vector3) -> float:
	var local := table.global_transform.basis.inverse() * flat
	var d := Vector2(local.x, local.z).normalized()
	var reach := 0.0
	while reach < 2.5:
		var p := from + d * (reach + 0.02)
		if absf(p.x) > table.width / 2 - PoolTable.R or absf(p.y) > table.length / 2 - PoolTable.R:
			break
		var touching := false
		for b in table.balls:
			if b.number != 0 and b.active and b.pos.distance_to(p) < PoolTable.R * 2:
				touching = true
		if touching:
			break
		reach += 0.02
	return maxf(reach, 0.02)

func _stop_at_balls(back: Vector3, tip: Vector3) -> Vector3:
	var along := tip - back
	var total := along.length()
	var dir := along / total
	var reach := total
	for b in table.balls:
		if not b.active:
			continue
		var centre: Vector3 = table.ball_world(b)
		var t := (centre - back).dot(dir)
		var off := (back + dir * t).distance_to(centre)
		var r := PoolTable.R + TIP_R
		if off >= r:
			continue
		var enter := t - sqrt(r * r - off * off)
		if enter > 0.3 and enter < reach:
			reach = enter
	return back + dir * reach

# Devolve [ponta, cabo] sem atravessar o pano nem a borda.
func _lift_over_table(tip: Vector3, butt: Vector3) -> Array:
	for i in 3:
		var worst := 0.0
		var worst_s := 0.0
		for k in 29:
			var s := k / 28.0
			var p := tip.lerp(butt, s)
			var top: float = table.surface_height(p)
			if top > -INF and p.y > top - 0.20:
				var sink := top + 0.010 - p.y
				if sink > worst:
					worst = sink
					worst_s = s
		if worst <= 0.0:
			break
		if worst_s < 0.12:
			tip.y += worst / (1.0 - worst_s * 0.5)
		else:
			butt.y += worst / worst_s
	return [tip, butt]

func _hit(ball: Vector3, dir: Vector3, from: Vector3) -> void:
	var flat := Vector3(dir.x, 0, dir.z).normalized()
	var rel := from - ball
	var off := rel - dir * rel.dot(dir)
	var side_axis := dir.cross(Vector3.UP).normalized()
	var high := clampf(off.y / PoolTable.R, -0.6, 0.6)
	var lateral := clampf(off.dot(side_axis) / PoolTable.R, -0.6, 0.6)
	var local := table.global_transform.basis.inverse() * flat
	var power := clampf(tip_speed * 1.25, 0.1, 6.0)
	table.strike(Vector2(local.x, local.z).normalized(), power, high, lateral)
	sounds.play("strike", ball, clampf(power / 3.0, 0.2, 1.0))
	message = ""
	right.trigger_haptic_pulse("haptic", 0.0, clampf(power / 4.0, 0.2, 1.0), 0.08, 0.0)
	if bridged:
		left.trigger_haptic_pulse("haptic", 0.0, 0.2, 0.05, 0.0)

func _on_knock(strength: float, at: Vector3) -> void:
	sounds.play("clack", at, strength / 2.5)
	if held:
		right.trigger_haptic_pulse("haptic", 0.0, clampf(strength / 6.0, 0.05, 0.4), 0.02, 0.0)
