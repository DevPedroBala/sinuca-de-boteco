class_name PoolTable
extends Node3D
# Mesa, bolas e fisica. Tudo em coordenadas locais da mesa: X = largura, Z = comprimento.

const R := 0.027
const G := 9.81
const SLIDE := 0.20
const ROLL := 0.012
const POCKET := 0.058

class Ball:
	var number := 0
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	var roll := Vector2.ZERO   # velocidade de giro (puxada / seguida)
	var side := 0.0            # efeito lateral
	var active := true
	var node: MeshInstance3D

var width := 0.90
var length := 1.80
var height := 0.80
var balls: Array[Ball] = []
var body: Node3D
var scratch_timer := 0.0

func setup(w: float, l: float) -> void:
	width = w
	length = l
	for c in get_children():
		c.queue_free()
	balls.clear()
	body = Node3D.new()
	add_child(body)
	_build_body()
	rack()

func set_height(h: float) -> void:
	height = clampf(h, 0.55, 1.05)
	for b in balls:
		_draw_ball(b)
	for c in body.get_children():
		c.queue_free()
	_build_body()

func _mat(color: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	return m

func _box(size: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	body.add_child(mi)

func _build_body() -> void:
	var felt := _mat(Color(0.05, 0.38, 0.18), 0.95)
	var wood := _mat(Color(0.30, 0.15, 0.07), 0.45)
	var black := _mat(Color(0.02, 0.02, 0.02), 0.9)
	var h := height
	_box(Vector3(width, 0.04, length), Vector3(0, h - 0.02, 0), felt)
	_box(Vector3(width + 0.24, 0.16, length + 0.24), Vector3(0, h - 0.12, 0), wood)
	# tabelas e bordas
	for sx in [-1.0, 1.0]:
		var seg := length / 2.0 - POCKET * 1.8
		for sz in [-1.0, 1.0]:
			_box(Vector3(0.035, 0.035, seg), Vector3(sx * (width / 2 + 0.0175), h + 0.0175, sz * length / 4), felt)
		_box(Vector3(0.085, 0.045, length + 0.24), Vector3(sx * (width / 2 + 0.078), h + 0.0125, 0), wood)
	for sz in [-1.0, 1.0]:
		_box(Vector3(width - POCKET * 2.4, 0.035, 0.035), Vector3(0, h + 0.0175, sz * (length / 2 + 0.0175)), felt)
		_box(Vector3(width + 0.07, 0.045, 0.085), Vector3(0, h + 0.0125, sz * (length / 2 + 0.078)), wood)
	for p in _pockets():
		var mi := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = POCKET
		cyl.bottom_radius = POCKET
		cyl.height = 0.004
		mi.mesh = cyl
		mi.material_override = black
		mi.position = Vector3(p.x, h + 0.002, p.y)
		body.add_child(mi)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var leg := h - 0.20
			_box(Vector3(0.11, leg, 0.11), Vector3(sx * (width / 2 - 0.02), leg / 2, sz * (length / 2 - 0.05)), wood)

func _pockets() -> Array[Vector2]:
	var x := width / 2
	var z := length / 2
	return [Vector2(-x, -z), Vector2(x, -z), Vector2(-x - 0.012, 0), Vector2(x + 0.012, 0), Vector2(-x, z), Vector2(x, z)]

func _ball_texture(n: int) -> ImageTexture:
	var colors := [Color.WHITE, Color(0.95, 0.72, 0.05), Color(0.05, 0.22, 0.70), Color(0.80, 0.08, 0.08),
		Color(0.32, 0.10, 0.50), Color(0.95, 0.40, 0.03), Color(0.02, 0.42, 0.18), Color(0.45, 0.06, 0.08), Color(0.02, 0.02, 0.02)]
	var col: Color = colors[n] if n <= 8 else colors[n - 8]
	var img := Image.create(64, 32, false, Image.FORMAT_RGB8)
	img.fill(Color.WHITE if n > 8 or n == 0 else col)
	if n > 8:
		img.fill_rect(Rect2i(0, 9, 64, 14), col)
	if n > 0:
		img.fill_rect(Rect2i(13, 13, 6, 6), Color.WHITE)
		img.fill_rect(Rect2i(45, 13, 6, 6), Color.WHITE)
	return ImageTexture.create_from_image(img)

func _new_ball(n: int, pos: Vector2) -> void:
	var b := Ball.new()
	b.number = n
	b.pos = pos
	var mi := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = R
	s.height = R * 2
	mi.mesh = s
	var m := _mat(Color.WHITE, 0.12)
	m.albedo_texture = _ball_texture(n)
	mi.material_override = m
	add_child(mi)
	b.node = mi
	balls.append(b)
	_draw_ball(b)

func rack() -> void:
	for b in balls:
		b.node.queue_free()
	balls.clear()
	_new_ball(0, Vector2(0, length / 4))
	var order := [1, 9, 2, 10, 8, 3, 11, 4, 12, 5, 13, 6, 14, 7, 15]
	var k := 0
	for row in 5:
		for i in row + 1:
			var x := (i - row / 2.0) * R * 2.02
			var z := -length / 4 - row * R * 1.76
			_new_ball(order[k], Vector2(x, z))
			k += 1

func cue_ball() -> Ball:
	return balls[0]

func ball_world(b: Ball) -> Vector3:
	return to_global(Vector3(b.pos.x, height + R, b.pos.y))

func moving() -> bool:
	for b in balls:
		if b.active and (b.vel.length() > 0.004 or b.roll.length() > 0.02):
			return true
	return scratch_timer > 0.0

# dir: direcao da tacada no plano da mesa. high/lateral: ponto de contato de -0.6 a 0.6.
func strike(dir: Vector2, speed: float, high: float, lateral: float) -> void:
	var c := cue_ball()
	c.vel = dir * speed
	c.roll = dir * speed * high * 2.5
	c.side = lateral * speed

func _physics_process(delta: float) -> void:
	if balls.is_empty():
		return
	var dt := delta / 10.0
	for step in 10:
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
		_draw_ball(b)
		if b.active and b.vel.length() > 0.004:
			var axis := Vector3(b.vel.y, 0, -b.vel.x).normalized()
			b.node.global_rotate((global_transform.basis * axis).normalized(), b.vel.length() * delta / R)
	if scratch_timer > 0.0:
		scratch_timer -= delta
		if scratch_timer <= 0.0:
			var c := cue_ball()
			c.active = true
			c.node.visible = true
			c.pos = Vector2(0, length / 4)
			for other in balls:
				if other != c and other.active and other.pos.distance_to(c.pos) < R * 2.1:
					c.pos.x += R * 3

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
	var j := rel * (1.0 + 0.95) / 2.0
	a.vel -= n * j
	b.vel += n * j

func _edges(b: Ball) -> void:
	for p in _pockets():
		if b.pos.distance_to(p) < POCKET:
			b.active = false
			b.node.visible = false
			b.vel = Vector2.ZERO
			b.roll = Vector2.ZERO
			if b.number == 0:
				scratch_timer = 1.5
			return
	var x := width / 2 - R
	var z := length / 2 - R
	# perto da cacapa nao existe tabela
	var near_x := absf(absf(b.pos.x) - width / 2) < POCKET and (absf(b.pos.y) < POCKET * 0.9 or absf(absf(b.pos.y) - length / 2) < POCKET)
	var near_z := absf(absf(b.pos.y) - length / 2) < POCKET and absf(absf(b.pos.x) - width / 2) < POCKET
	if not near_x and absf(b.pos.x) > x and b.vel.x * b.pos.x > 0.0:
		b.pos.x = signf(b.pos.x) * x
		b.vel.x *= -0.78
		b.vel.y += b.side * 0.5 * signf(b.pos.x)
		b.roll *= 0.4
		b.side *= 0.5
	if not near_z and absf(b.pos.y) > z and b.vel.y * b.pos.y > 0.0:
		b.pos.y = signf(b.pos.y) * z
		b.vel.y *= -0.78
		b.vel.x -= b.side * 0.5 * signf(b.pos.y)
		b.roll *= 0.4
		b.side *= 0.5
	# seguranca: nunca deixa a bola sair da mesa
	b.pos.x = clampf(b.pos.x, -width / 2, width / 2)
	b.pos.y = clampf(b.pos.y, -length / 2, length / 2)

func _draw_ball(b: Ball) -> void:
	b.node.position = Vector3(b.pos.x, height + R, b.pos.y)
