extends Node3D
# Partida contra a maquina: vez de cada um, regras de boteco e a jogada da maquina.
# Lisas (1 a 7), listradas (9 a 15) e a 8 por ultimo.

const NAMES := ["", "lisas", "listradas"]
const LEVELS := [["Facil", 2.2], ["Medio", 0.9], ["Dificil", 0.25]]   # erro da mira em graus
const THINK := 1.2    # pensando
const PULL := 1.3     # puxando o taco
const STRIKE := 0.1

var main: Node3D
var table: PoolTable
var cue: Node3D
var board: Label3D
var vs_machine := true
var level := 1
var turn := 0              # 0 = voce, 1 = maquina
var group := [0, 0]
var over := false
var news := ""
var clock := 0.0
var plan := {}
var restart := 0.0

func setup(owner_node: Node3D) -> void:
	main = owner_node
	table = main.table
	cue = main._make_cue()
	add_child(cue)
	cue.visible = false
	board = Label3D.new()
	board.pixel_size = 0.001
	board.font_size = 40
	board.outline_size = 14
	board.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(board)
	table.racked.connect(reset)
	reset()

func reset() -> void:
	turn = 0
	group = [0, 0]
	over = false
	news = ""
	clock = 0.0
	plan = {}
	restart = 0.0

func player_turn() -> bool:
	return not vs_machine or (turn == 0 and not over)

func hide_all() -> void:
	cue.visible = false
	board.visible = false

func update(delta: float) -> void:
	board.visible = vs_machine
	cue.visible = false
	if not vs_machine:
		table.shot = false
		return
	board.global_position = table.to_global(Vector3(0, table.height + 0.55, 0))
	board.text = _board_text()
	if over:
		restart -= delta
		if restart <= 0.0:
			table.rack()
		return
	if table.moving():
		return
	if table.shot:
		resolve()
		return
	_respot_eight()
	if turn == 1:
		_machine(delta)

func _board_text() -> String:
	var head := "SUA VEZ" if turn == 0 else "VEZ DA MAQUINA"
	if over:
		head = "FIM DE JOGO"
	var lines := [head]
	if group[0] == 0:
		lines.append("Mesa aberta: a primeira que cair define")
	else:
		lines.append("Voce: %s (faltam %d)   Maquina: %s (faltam %d)" % [NAMES[group[0]], left_of(group[0]), NAMES[group[1]], left_of(group[1])])
	if news != "":
		lines.append(news)
	return "\n".join(lines)

static func group_of(number: int) -> int:
	if number >= 1 and number <= 7:
		return 1
	if number >= 9:
		return 2
	return 0

func left_of(g: int) -> int:
	var count := 0
	for b in table.balls:
		if b.active and group_of(b.number) == g:
			count += 1
	return count

# a 8 derrubada sem ser numa tacada (esbarrao) volta para a mesa
func _respot_eight() -> void:
	for b in table.balls:
		if b.number == 8 and not b.active:
			table.respot(b, Vector2(0, -table.length / 4))

# Aplica as regras depois que as bolas param.
func resolve() -> void:
	table.shot = false
	var potted: Array = table.potted
	var first: int = table.first_hit
	var me: int = group[turn]
	var mine_now := 0
	for n in potted:
		if me != 0 and group_of(n) == me:
			mine_now += 1
	var on_eight: bool = me != 0 and left_of(me) + mine_now == 0
	var scratch := 0 in potted
	var foul := ""
	if scratch:
		foul = "a branca caiu"
	elif first < 0:
		foul = "nao acertou nenhuma bola"
	elif on_eight and first != 8:
		foul = "tinha que bater na 8"
	elif not on_eight and first == 8:
		foul = "bateu na 8 antes"
	elif me != 0 and not on_eight and group_of(first) != me:
		foul = "bateu na bola do adversario"
	var who := "Voce" if turn == 0 else "A maquina"

	if 8 in potted:
		var won := on_eight and not scratch and foul == ""
		var winner := turn if won else 1 - turn
		over = true
		restart = 8.0
		news = "VOCE GANHOU!" if winner == 0 else "A MAQUINA GANHOU"
		if not won:
			news += " (a 8 caiu na hora errada)"
		return

	var again := false
	if foul == "":
		for n in potted:
			if group[turn] == 0 and group_of(n) != 0:
				group[turn] = group_of(n)
				group[1 - turn] = 3 - group[turn]
			if group_of(n) == group[turn] and n != 0:
				again = true
	news = "" if foul == "" else "%s: falta, %s" % [who, foul]
	if not again:
		turn = 1 - turn
	clock = 0.0
	plan = {}

# ---------- jogada da maquina ----------

func _targets(player: int) -> Array:
	var me: int = group[player]
	var list := []
	for b in table.balls:
		if not b.active or b.number == 0:
			continue
		if me == 0 and b.number != 8:
			list.append(b)
		elif me != 0 and group_of(b.number) == me:
			list.append(b)
	if list.is_empty():
		for b in table.balls:
			if b.active and b.number == 8:
				list.append(b)
	return list

func _clear(from: Vector2, to: Vector2, ignore: Array) -> bool:
	for b in table.balls:
		if not b.active or b in ignore:
			continue
		if Geometry2D.get_closest_point_to_segment(b.pos, from, to).distance_to(b.pos) < PoolTable.R * 1.96:
			return false
	return true

# Escolhe a melhor bola e cacapa. Devolve a direcao e a forca da tacada.
func choose(player: int) -> Dictionary:
	var c: PoolTable.Ball = table.cue_ball()
	var best := {}
	var score := -1.0
	var hw := table.width / 2 - PoolTable.R
	var hl := table.length / 2 - PoolTable.R
	var targets := _targets(player)
	for t in targets:
		for p in table._pockets():
			var mouth: Vector2 = p - Vector2(signf(p.x) * 0.02, signf(p.y) * 0.02)
			var u: Vector2 = (mouth - t.pos).normalized()
			# nas cacapas do meio so entra vindo meio de frente
			if absf(p.y) < 0.01 and absf(u.x) < 0.55:
				continue
			var ghost: Vector2 = t.pos - u * PoolTable.R * 2.0
			if absf(ghost.x) > hw or absf(ghost.y) > hl:
				continue
			var a := ghost - c.pos
			var cut := a.normalized().dot(u)
			if cut < 0.3 or not _clear(c.pos, ghost, [c, t]) or not _clear(t.pos, mouth, [c, t]):
				continue
			var run: float = t.pos.distance_to(mouth)
			var value: float = cut * cut / (0.4 + a.length() + run * 1.5)
			if value > score:
				score = value
				var out := sqrt(2.0 * 0.25 * run) + 0.55
				var impact := out / (0.97 * cut)
				best = {"dir": a.normalized(), "speed": clampf(sqrt(impact * impact + 1.4 * a.length()), 0.6, 4.0), "target": t.number}
	if best.is_empty():
		# sem bola para derrubar: pelo menos acerta uma que seja dela
		var near := INF
		for t in targets:
			var d: float = c.pos.distance_to(t.pos)
			if not _clear(c.pos, t.pos - (t.pos - c.pos).normalized() * PoolTable.R * 2.0, [c, t]):
				d += 10.0
			if d < near:
				near = d
				best = {"dir": (t.pos - c.pos).normalized(), "speed": 1.6, "target": t.number}
	if best.is_empty():
		best = {"dir": Vector2(0, -1), "speed": 1.5, "target": 0}
	var error := deg_to_rad(float(LEVELS[level][1]))
	best["dir"] = (best["dir"] as Vector2).rotated(randfn(0.0, error))
	best["speed"] = best["speed"] * randf_range(0.95, 1.08)
	return best

func _machine(delta: float) -> void:
	if plan.is_empty():
		plan = choose(1)
		clock = 0.0
	clock += delta
	if clock < THINK * 0.5:
		return
	var d: Vector2 = plan["dir"]
	var flat := (table.global_transform.basis * Vector3(d.x, 0, d.y)).normalized()
	var dir := (flat * cos(0.10) + Vector3.DOWN * sin(0.10)).normalized()
	var ball: Vector3 = table.ball_world(table.cue_ball())
	var pull := 0.02
	if clock > THINK:
		pull += 0.16 * smoothstep(0.0, PULL, clock - THINK)
	if clock > THINK + PULL:
		pull = lerpf(0.18, 0.0, (clock - THINK - PULL) / STRIKE)
	var tip := ball - dir * (PoolTable.R + pull)
	var lifted: Array = main._lift_over_table(tip, tip - dir * main.CUE_LENGTH)
	var shown: Vector3 = lifted[0]
	var look: Vector3 = (shown - lifted[1]).normalized()
	cue.visible = true
	cue.global_position = shown
	cue.look_at(shown + look, Vector3.UP)
	if clock >= THINK + PULL + STRIKE:
		table.strike(d, plan["speed"], 0.0, 0.0)
		main.sounds.play("strike", ball, clampf(plan["speed"] / 3.0, 0.2, 1.0))
		plan = {}
