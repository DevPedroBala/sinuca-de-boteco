class_name PoolTable
extends Node3D
# Mesa, bolas e fisica. Coordenadas locais da mesa: X = largura, Z = comprimento.

const R := 0.027
const G := 9.81
const SLIDE := 0.20
const ROLL := 0.012
const POCKET := 0.060
const RAIL_IN := 0.045    # largura da tabela de pano
const RAIL_OUT := 0.135   # borda externa da madeira, a partir da area de jogo

class Ball:
	var number := 0
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	var roll := Vector2.ZERO   # velocidade de giro (puxada / seguida)
	var side := 0.0            # efeito lateral
	var active := true
	var sink := -1.0           # >= 0: caindo na cacapa
	var pocket := Vector2.ZERO
	var node: MeshInstance3D
	var shadow: MeshInstance3D

signal knocked(strength: float, at: Vector3)
signal pocketed(at: Vector3)
signal racked

# o que aconteceu na tacada atual (para as regras)
var shot := false
var first_hit := -1
var potted: Array[int] = []

var width := 0.90
var length := 1.80
var height := 0.85
var balls: Array[Ball] = []
var body: Node3D
var scratch_timer := 0.0
var mats := {}
var shadow_mesh: QuadMesh

func setup(w: float, l: float) -> void:
	width = w
	length = l
	if mats.is_empty():
		_make_materials()
	if body == null:
		body = Node3D.new()
		add_child(body)
	_build_body()
	rack()

func set_height(h: float) -> void:
	height = clampf(h, 0.60, 1.10)
	_build_body()
	for b in balls:
		_draw_ball(b)

# ---------- materiais ----------

func _noise_texture(dark: Color, light: Color, freq: float, stretch: int) -> ImageTexture:
	var noise := FastNoiseLite.new()
	noise.frequency = freq
	var img := Image.create(256, 256, true, Image.FORMAT_RGB8)
	for y in 256:
		for x in 256:
			var v := noise.get_noise_2d(float(x) / stretch, y) * 0.5 + 0.5
			img.set_pixel(x, y, dark.lerp(light, clampf(v, 0.0, 1.0)))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _mat(tex: Texture2D, color: Color, rough: float, scale: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.albedo_color = color
	m.roughness = rough
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * scale
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

func _make_materials() -> void:
	var felt := _noise_texture(Color(0.80, 0.80, 0.80), Color.WHITE, 0.35, 1)
	var wood := _noise_texture(Color(0.45, 0.40, 0.36), Color.WHITE, 0.06, 12)
	mats["felt"] = _mat(felt, Color(0.03, 0.36, 0.18), 1.0, 5.0)
	mats["cushion"] = _mat(felt, Color(0.025, 0.30, 0.15), 1.0, 5.0)
	mats["wood"] = _mat(wood, Color(0.028, 0.028, 0.030), 0.28, 2.0)
	mats["dark"] = _mat(wood, Color(0.016, 0.016, 0.018), 0.35, 2.0)
	mats["brass"] = _mat(null, Color(0.80, 0.62, 0.28), 0.3, 1.0)
	mats["brass"].metallic = 0.9
	mats["leather"] = _mat(null, Color(0.02, 0.02, 0.02), 0.6, 1.0)
	mats["net"] = _mat(null, Color(0.85, 0.80, 0.68), 0.9, 1.0)
	var grad := Gradient.new()
	grad.set_color(0, Color(0, 0, 0, 0.55))
	grad.set_color(1, Color(0, 0, 0, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.albedo_texture = gt
	shadow_mesh = QuadMesh.new()
	shadow_mesh.size = Vector2(R * 3.0, R * 3.0)
	shadow_mesh.orientation = PlaneMesh.FACE_Y
	shadow_mesh.material = sm

# ---------- geometria ----------

func _add(mesh: Mesh, mat: Material, pos := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	body.add_child(mi)
	return mi

# Prisma a partir de um poligono visto de cima.
func _slab(poly: PackedVector2Array, top: float, thick: float, mat: Material) -> void:
	var tris := Geometry2D.triangulate_polygon(poly)
	if tris.is_empty():
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var bottom := top - thick
	for i in range(0, tris.size(), 3):
		for k in [0, 1, 2]:
			var p := poly[tris[i + k]]
			st.set_uv(p)
			st.add_vertex(Vector3(p.x, top, p.y))
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		for v in [Vector3(a.x, top, a.y), Vector3(a.x, bottom, a.y), Vector3(b.x, top, b.y),
				Vector3(b.x, top, b.y), Vector3(a.x, bottom, a.y), Vector3(b.x, bottom, b.y)]:
			st.set_uv(Vector2(v.x + v.z, v.y))
			st.add_vertex(v)
	st.generate_normals()
	st.generate_tangents()
	_add(st.commit(), mat)

# Recorta as cacapas de um poligono e cria o prisma.
func _cut_slab(poly: PackedVector2Array, top: float, thick: float, mat: Material, radius: float) -> void:
	var parts: Array = [poly]
	for p in _pockets():
		var circle := PackedVector2Array()
		for i in 24:
			circle.append(p + Vector2.from_angle(TAU * i / 24.0) * radius)
		var next: Array = []
		for part in parts:
			for piece in Geometry2D.clip_polygons(part, circle):
				if not Geometry2D.is_polygon_clockwise(piece):
					next.append(piece)
		parts = next
	for part in parts:
		_slab(part, top, thick, mat)

func _rect(x0: float, z0: float, x1: float, z1: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(x0, z0), Vector2(x1, z0), Vector2(x1, z1), Vector2(x0, z1)])

func _box(size: Vector3, pos: Vector3, mat: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_add(mesh, mat, pos)

func _strand(st: SurfaceTool, a: Vector3, b: Vector3, center: Vector3) -> void:
	var out := (a + b) / 2.0 - center
	out.y = 0
	var w := (b - a).cross(out).normalized() * 0.0016
	for v in [a - w, a + w, b - w, b - w, a + w, b + w]:
		st.set_normal(out.normalized())
		st.add_vertex(v)

func _net(center: Vector3) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var strands := 12
	var depth := [0.0, 0.035, 0.070, 0.105, 0.140, 0.170]
	var radii := [0.061, 0.058, 0.054, 0.048, 0.039, 0.022]
	var point := func(level: int, i: int) -> Vector3:
		var a: float = TAU * (i + level * 0.5) / strands
		return center + Vector3(cos(a) * radii[level], -depth[level], sin(a) * radii[level])
	for level in depth.size() - 1:
		for i in strands:
			# losangos da redinha
			_strand(st, point.call(level, i), point.call(level + 1, i), center)
			_strand(st, point.call(level, i + 1), point.call(level + 1, i), center)
	for i in strands:
		_strand(st, point.call(depth.size() - 1, i), point.call(depth.size() - 1, i + 1), center)
	_add(st.commit(), mats["net"])

# parede de couro no lado de fora da cacapa
func _pocket_wall(p: Vector2) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var away := Vector2(signf(p.x), signf(p.y) if absf(p.y) > 0.01 else 0.0).angle()
	var span := PI * 1.3 if absf(p.y) > 0.01 else PI
	var r := POCKET + 0.001
	for i in 20:
		var a0 := away - span / 2 + span * i / 20.0
		var a1 := away - span / 2 + span * (i + 1) / 20.0
		var u := Vector3(p.x + cos(a0) * r, height + 0.048, p.y + sin(a0) * r)
		var v := Vector3(p.x + cos(a1) * r, height + 0.048, p.y + sin(a1) * r)
		var down := Vector3(0, 0.075, 0)
		for q in [u, v, u - down, u - down, v, v - down]:
			st.add_vertex(q)
	st.generate_normals()
	_add(st.commit(), mats["leather"])

func _leg(x: float, z: float, top: float) -> void:
	# pe torneado: base, haste, anel e bloco
	var parts := [[0.052, 0.062, 0.035, 0.0175], [0.058, 0.040, 0.05, 0.06],
		[0.038, 0.062, top - 0.245, 0.085 + (top - 0.245) / 2.0], [0.070, 0.070, 0.035, top - 0.142]]
	for p in parts:
		var cyl := CylinderMesh.new()
		cyl.top_radius = p[1]
		cyl.bottom_radius = p[0]
		cyl.height = p[2]
		cyl.radial_segments = 20
		_add(cyl, mats["wood"], Vector3(x, p[3], z))
	_box(Vector3(0.13, 0.125, 0.13), Vector3(x, top - 0.0625, z), mats["dark"])

func _build_body() -> void:
	for c in body.get_children():
		c.free()
	var h := height
	var x := width / 2
	var z := length / 2
	_cut_slab(_rect(-x - RAIL_IN, -z - RAIL_IN, x + RAIL_IN, z + RAIL_IN), h, 0.025, mats["felt"], POCKET)
	# moldura de madeira em quatro partes
	var ox := x + RAIL_OUT
	var oz := z + RAIL_OUT
	var ix := x + RAIL_IN
	var iz := z + RAIL_IN
	_cut_slab(_rect(-ox, -oz, ox, -iz), h + 0.048, 0.085, mats["wood"], POCKET)
	_cut_slab(_rect(-ox, iz, ox, oz), h + 0.048, 0.085, mats["wood"], POCKET)
	_cut_slab(_rect(-ox, -iz, -ix, iz), h + 0.048, 0.085, mats["wood"], POCKET)
	_cut_slab(_rect(ix, -iz, ox, iz), h + 0.048, 0.085, mats["wood"], POCKET)
	# saia da mesa (oca, para as redes aparecerem)
	for s in [-1.0, 1.0]:
		for e in [-1.0, 1.0]:
			_box(Vector3(0.03, 0.10, z - 0.17), Vector3(s * (x + 0.070), h - 0.085, e * z / 2), mats["dark"])
		_box(Vector3(width - 0.18, 0.10, 0.03), Vector3(0, h - 0.085, s * (z + 0.070)), mats["dark"])
	# tabelas com pontas em 45 graus
	var c := POCKET * 1.02
	var m := POCKET * 0.95
	for s in [-1.0, 1.0]:
		for e in [-1.0, 1.0]:
			_slab(PackedVector2Array([Vector2(s * x, e * m), Vector2(s * x, e * (z - c)),
				Vector2(s * ix, e * (z - c + RAIL_IN * 0.8)), Vector2(s * ix, e * (m - RAIL_IN * 0.3))]), h + 0.040, 0.040, mats["cushion"])
		_slab(PackedVector2Array([Vector2(-x + c, s * z), Vector2(x - c, s * z),
			Vector2(x - c + RAIL_IN * 0.8, s * iz), Vector2(-x + c - RAIL_IN * 0.8, s * iz)]), h + 0.040, 0.040, mats["cushion"])
	# cacapas: parede de couro e redinha
	for p in _pockets():
		_pocket_wall(p)
		_net(Vector3(p.x, h - 0.012, p.y))
	# marcas de madreperola na borda
	for s in [-1.0, 1.0]:
		for i in [-3, -2, -1, 1, 2, 3]:
			_box(Vector3(0.012, 0.002, 0.012), Vector3(s * (x + 0.092), h + 0.049, i * length / 8.0), mats["brass"])
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_leg(sx * (x - 0.06), sz * (z - 0.13), h - 0.025)

func _pockets() -> Array[Vector2]:
	var x := width / 2 + 0.004
	var z := length / 2 + 0.004
	return [Vector2(-x, -z), Vector2(x, -z), Vector2(-x - 0.018, 0), Vector2(x + 0.018, 0), Vector2(-x, z), Vector2(x, z)]

# ---------- bolas ----------

const DIGITS := ["111101101101111", "010110010010111", "111001111100111", "111001111001111", "101101111001001",
	"111100111001111", "111100111101111", "111001001001001", "111101111101111", "111101111001111"]

func _ball_texture(n: int) -> ImageTexture:
	var colors := [Color(0.96, 0.94, 0.86), Color(0.95, 0.70, 0.03), Color(0.04, 0.18, 0.66), Color(0.78, 0.05, 0.05),
		Color(0.28, 0.07, 0.45), Color(0.93, 0.36, 0.02), Color(0.01, 0.38, 0.16), Color(0.42, 0.04, 0.06), Color(0.015, 0.015, 0.015)]
	var col: Color = colors[n] if n <= 8 else colors[n - 8]
	var ivory: Color = colors[0]
	var img := Image.create(256, 128, false, Image.FORMAT_RGB8)
	img.fill(ivory if n > 8 else col)
	if n > 8:
		img.fill_rect(Rect2i(0, 34, 256, 60), col)
	if n > 0:
		for cu in [64, 192]:
			# circulo do numero (compensa o achatamento da textura da esfera)
			for y in range(-20, 21):
				for x in range(-20, 21):
					if x * x + y * y <= 400:
						img.set_pixel(cu + x, 64 + y, ivory)
			var text := str(n)
			var start: int = cu - (text.length() * 4 * 4 - 4) / 2
			for i in text.length():
				var glyph: String = DIGITS[int(text[i])]
				for row in 5:
					for column in 3:
						if glyph[row * 3 + column] == "1":
							img.fill_rect(Rect2i(start + i * 16 + column * 4, 54 + row * 4, 4, 4), Color.BLACK)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _new_ball(n: int, pos: Vector2) -> void:
	var b := Ball.new()
	b.number = n
	b.pos = pos
	b.node = MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = R
	s.height = R * 2
	s.radial_segments = 32
	s.rings = 16
	b.node.mesh = s
	var m := StandardMaterial3D.new()
	m.albedo_texture = _ball_texture(n)
	m.roughness = 0.06
	m.metallic_specular = 0.8
	b.node.material_override = m
	b.node.rotation = Vector3(randf() - 0.5, randf() * TAU, randf() - 0.5)
	add_child(b.node)
	b.shadow = MeshInstance3D.new()
	b.shadow.mesh = shadow_mesh
	add_child(b.shadow)
	balls.append(b)
	_draw_ball(b)

func rack() -> void:
	for b in balls:
		b.node.queue_free()
		b.shadow.queue_free()
	balls.clear()
	scratch_timer = 0.0
	_new_ball(0, Vector2(0, length / 4))
	var order := [1, 9, 2, 10, 8, 3, 11, 4, 12, 5, 13, 6, 14, 7, 15]
	var k := 0
	for row in 5:
		for i in row + 1:
			var x := (i - row / 2.0) * R * 2.02
			var z := -length / 4 - row * R * 1.76
			_new_ball(order[k], Vector2(x, z))
			k += 1
	shot = false
	racked.emit()

func respot(b: Ball, at: Vector2) -> void:
	b.active = true
	b.sink = -1.0
	b.vel = Vector2.ZERO
	b.roll = Vector2.ZERO
	b.pos = at
	for attempt in 30:
		var free := true
		for other in balls:
			if other != b and other.active and other.pos.distance_to(b.pos) < R * 2.05:
				free = false
		if free:
			break
		var step := (attempt / 2 + 1) * R * 2.1
		b.pos.x = step if attempt % 2 == 0 else -step
	_draw_ball(b)

func cue_ball() -> Ball:
	return balls[0]

func ball_world(b: Ball) -> Vector3:
	return to_global(Vector3(b.pos.x, height + R, b.pos.y))

# Altura da superficie solida no ponto (global). -INF fora da mesa e dentro das cacapas.
func surface_height(world: Vector3) -> float:
	var p := to_local(world)
	var ax := absf(p.x)
	var az := absf(p.z)
	if ax > width / 2 + RAIL_OUT or az > length / 2 + RAIL_OUT:
		return -INF
	for pocket in _pockets():
		if Vector2(p.x, p.z).distance_to(pocket) < POCKET:
			return -INF
	var top := height
	if ax > width / 2 or az > length / 2:
		top = height + 0.048
	return to_global(Vector3(p.x, top, p.z)).y

func moving() -> bool:
	for b in balls:
		if b.sink >= 0.0 and b.sink < 1.0:
			return true
		if b.active and (b.vel.length() > 0.004 or b.roll.length() > 0.02):
			return true
	return scratch_timer > 0.0

# dir: direcao da tacada no plano da mesa. high/lateral: ponto de contato de -0.6 a 0.6.
func strike(dir: Vector2, speed: float, high: float, lateral: float) -> void:
	shot = true
	first_hit = -1
	potted.clear()
	var c := cue_ball()
	c.vel = dir * speed
	c.roll = dir * speed * high * 2.5
	c.side = lateral * speed

# So a branca reage a um esbarrao do taco; as coloridas nao. a-b: taco agora (ponta, cabo); old_a-old_b: antes.
func nudge(a: Vector3, b: Vector3, old_a: Vector3, old_b: Vector3, delta: float) -> void:
	var along := (b - a).normalized()
	for ball in balls:
		if not ball.active or ball.number != 0:
			continue
		var centre := ball_world(ball)
		var spot := Geometry3D.get_closest_point_to_segment(centre, a, b)
		var overlap := R + 0.008 - spot.distance_to(centre)
		if overlap <= 0.0:
			continue
		var s := spot.distance_to(a) / maxf(a.distance_to(b), 0.001)
		var speed := (spot - old_a.lerp(old_b, s)) / maxf(delta, 0.001)
		if speed.length() > 8.0:
			continue
		# na branca, a batida de ponta e tratada pela tacada; aqui so o esbarrao de lado
		if ball.number == 0:
			speed -= along * speed.dot(along)
			if speed.length() < 0.05:
				continue
		var away := global_transform.basis.inverse() * (centre - spot)
		var n := Vector2(away.x, away.z)
		if n.length() < 0.0001:
			var v := global_transform.basis.inverse() * speed
			n = Vector2(v.x, v.z)
		n = n.normalized()
		var local := global_transform.basis.inverse() * speed
		var push := Vector2(local.x, local.z).dot(n) - ball.vel.dot(n)
		ball.pos += n * minf(overlap, 0.01)
		if push > 0.02:
			ball.vel += n * minf(push * 1.2, 4.0)
			ball.roll = Vector2.ZERO
			if push > 0.1:
				knocked.emit(push, centre)

# ---------- previsao de uma tacada (a maquina "imagina" antes de tacar) ----------

const SUBSTEPS := 5                  # por quadro de fisica (90 por segundo)
const SIM_DT := 1.0 / (90.0 * SUBSTEPS)   # a previsao usa o mesmo passo

func sim_start(dir: Vector2, speed: float) -> Dictionary:
	var copies: Array[Ball] = []
	for b in balls:
		if not b.active:
			continue
		var c := Ball.new()
		c.number = b.number
		c.pos = b.pos
		if b.number == 0:
			c.vel = dir * speed
		copies.append(c)
	var out: Array[int] = []
	return {"balls": copies, "potted": out, "first": -1, "steps": 0, "done": false}

# Avanca a previsao ate acabar ou ate o tempo limite (em microssegundos do relogio).
func sim_run(sim: Dictionary, until: int) -> bool:
	var list: Array[Ball] = sim["balls"]
	var keep := [first_hit, potted, scratch_timer]
	set_block_signals(true)
	first_hit = sim["first"]
	potted = sim["potted"]
	while not sim["done"]:
		for n in 30:
			var busy: Array[int] = []
			for i in list.size():
				var b := list[i]
				if b.active and (b.vel != Vector2.ZERO or b.roll != Vector2.ZERO):
					_integrate(b, SIM_DT)
					busy.append(i)
			for i in busy:
				for j in list.size():
					if j != i:
						_collide(list[mini(i, j)], list[maxi(i, j)])
			for b in list:
				if b.active and b.vel != Vector2.ZERO:
					_edges(b)
			sim["steps"] += 1
			var still := true
			for b in list:
				if b.active and (b.vel.length() > 0.004 or b.roll.length() > 0.02):
					still = false
					break
			# a branca ou a 8 caiu, parou tudo ou passou tempo demais
			if still or 0 in potted or 8 in potted or sim["steps"] > 4500:
				sim["done"] = true
				break
		if Time.get_ticks_usec() >= until:
			break
	sim["first"] = first_hit
	first_hit = keep[0]
	potted = keep[1]
	scratch_timer = keep[2]
	set_block_signals(false)
	return sim["done"]

func _physics_process(delta: float) -> void:
	if balls.is_empty():
		return
	var dt := delta / SUBSTEPS
	for step in SUBSTEPS:
		for b in balls:
			if b.active:
				_integrate(b, dt)
		for i in balls.size():
			for j in range(i + 1, balls.size()):
				_collide(balls[i], balls[j])
		for b in balls:
			if b.active:
				_edges(b)
	for b in balls:
		if b.sink >= 0.0 and b.sink < 1.0:
			b.sink = minf(b.sink + delta * 2.2, 1.0)
		_draw_ball(b)
		if b.active and b.vel.length() > 0.004:
			var axis := Vector3(b.vel.y, 0, -b.vel.x).normalized()
			b.node.global_rotate((global_transform.basis * axis).normalized(), b.vel.length() * delta / R)
	if scratch_timer > 0.0:
		scratch_timer -= delta
		if scratch_timer <= 0.0:
			_respawn_cue_ball()

func _respawn_cue_ball() -> void:
	var c := cue_ball()
	c.active = true
	c.sink = -1.0
	c.pos = Vector2(0, length / 4)
	for attempt in 30:
		var free := true
		for other in balls:
			if other != c and other.active and other.pos.distance_to(c.pos) < R * 2.05:
				free = false
		if free:
			break
		var step := (attempt / 2 + 1) * R * 2.1
		c.pos.x = step if attempt % 2 == 0 else -step
	_draw_ball(c)

func _integrate(b: Ball, dt: float) -> void:
	var slip := b.vel - b.roll
	if slip.length() > 0.02:
		var f := slip.normalized() * SLIDE * G * dt
		b.vel -= f
		b.roll += f * 2.5
	else:
		var s := maxf(b.vel.length() - ROLL * G * dt - b.vel.length() * 0.1 * dt, 0.0)
		b.vel = b.vel.normalized() * s
		b.roll = b.vel
	b.side = move_toward(b.side, 0.0, 0.5 * dt)
	b.pos += b.vel * dt

func _collide(a: Ball, b: Ball) -> void:
	if not a.active or not b.active:
		return
	var d := b.pos - a.pos
	var dist := d.length()
	if dist >= R * 2 or dist < 0.000001:
		return
	var n := d / dist
	var push := (R * 2 - dist) / 2
	a.pos -= n * push
	b.pos += n * push
	var rel := (a.vel - b.vel).dot(n)
	if rel <= 0.0:
		return
	if first_hit < 0 and (a.number == 0 or b.number == 0):
		first_hit = a.number + b.number
	var j := rel * (1.0 + 0.95) / 2.0
	a.vel -= n * j
	b.vel += n * j
	if rel > 0.05:
		knocked.emit(rel, ball_world(a))

func _edges(b: Ball) -> void:
	for p in _pockets():
		if b.pos.distance_to(p) < POCKET:
			b.active = false
			b.sink = 0.0
			pocketed.emit(ball_world(b))
			potted.append(b.number)
			b.pocket = p
			b.vel = Vector2.ZERO
			b.roll = Vector2.ZERO
			if b.number == 0:
				scratch_timer = 1.5
			return
	var hw := width / 2
	var hl := length / 2
	var x := hw - R
	var z := hl - R
	# na boca da cacapa nao existe tabela
	var open_side := absf(b.pos.y) < POCKET * 0.85 or absf(b.pos.y) > hl - POCKET
	var open_end := absf(b.pos.x) > hw - POCKET
	if not open_side and absf(b.pos.x) > x and b.vel.x * b.pos.x > 0.0:
		b.pos.x = signf(b.pos.x) * x
		b.vel.x *= -0.78
		b.vel.y += b.side * 0.5 * signf(b.pos.x)
		b.roll *= 0.4
		b.side *= 0.5
	if not open_end and absf(b.pos.y) > z and b.vel.y * b.pos.y > 0.0:
		b.pos.y = signf(b.pos.y) * z
		b.vel.y *= -0.78
		b.vel.x -= b.side * 0.5 * signf(b.pos.y)
		b.roll *= 0.4
		b.side *= 0.5
	# seguranca: nunca deixa a bola sair da mesa
	b.pos.x = clampf(b.pos.x, -hw, hw)
	b.pos.y = clampf(b.pos.y, -hl, hl)

func _draw_ball(b: Ball) -> void:
	var pos := Vector3(b.pos.x, height + R, b.pos.y)
	if b.sink >= 0.0:
		var into := b.pos.lerp(b.pocket, minf(b.sink * 3.0, 1.0))
		# as bolas ficam paradas dentro da rede
		var jitter := Vector2.from_angle(b.number * 2.4) * 0.02
		into = into.lerp(b.pocket + jitter, b.sink)
		pos = Vector3(into.x, height + R - b.sink * b.sink * (0.125 - b.number % 3 * 0.02), into.y)
	b.node.position = pos
	b.shadow.position = Vector3(b.pos.x, height + 0.001, b.pos.y)
	b.shadow.visible = b.active
