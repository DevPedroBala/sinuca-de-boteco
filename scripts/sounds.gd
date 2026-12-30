extends Node3D
# Sons de sinuca gerados pelo proprio jogo: estalos de ruido filtrado, sem tons longos
# (som puro e demorado e o que da cara de lata).

const RATE := 44100
var streams := {}
var players: Array[AudioStreamPlayer3D] = []
var next := 0

func _ready() -> void:
	streams["strike"] = _strike()
	streams["clack"] = _clack()
	streams["pocket"] = _pocket()
	for i in 10:
		var p := AudioStreamPlayer3D.new()
		p.unit_size = 3.0
		add_child(p)
		players.append(p)

# Um toque: ruido curtissimo passando por ressonancias (o "corpo" do material).
# modes = [[frequencia, ressonancia (Q), volume, queda por segundo]]
func _hit(out: PackedFloat32Array, at: float, gain: float, excite: float, modes: Array, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var start := int(at * RATE)
	var burst := int(excite * RATE)
	for m in modes:
		var w: float = TAU * m[0] / RATE
		var alpha: float = sin(w) / (2.0 * m[1])
		var a0 := 1.0 + alpha
		var x1 := 0.0
		var x2 := 0.0
		var y1 := 0.0
		var y2 := 0.0
		for i in range(start, out.size()):
			var n := i - start
			var x := 0.0
			if n < burst:
				x = rng.randf_range(-1.0, 1.0) * (1.0 - float(n) / burst)
			var y: float = (alpha * x - alpha * x2 + 2.0 * cos(w) * y1 - (1.0 - alpha) * y2) / a0
			x2 = x1
			x1 = x
			y2 = y1
			y1 = y
			out[i] += y * gain * m[2] * exp(-float(n) / RATE * m[3])

func _buffer(seconds: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(seconds * RATE))
	return out

# bola contra bola: estalo seco e agudo
func _clack() -> AudioStreamWAV:
	var out := _buffer(0.06)
	_hit(out, 0.0, 1.0, 0.0007, [[2300.0, 6.0, 1.0, 260.0], [3700.0, 8.0, 0.8, 330.0], [6100.0, 5.0, 0.5, 500.0], [1100.0, 3.0, 0.35, 220.0]], 3)
	return _wav(out, 0.85)

# sola de couro na bola: "toc" mais macio
func _strike() -> AudioStreamWAV:
	var out := _buffer(0.10)
	_hit(out, 0.0, 1.0, 0.0022, [[750.0, 4.0, 1.0, 110.0], [1500.0, 5.0, 0.7, 170.0], [2900.0, 6.0, 0.35, 320.0], [260.0, 2.0, 0.6, 90.0]], 11)
	return _wav(out, 0.9)

# bate no couro, cai na rede e encosta nas outras la dentro
func _pocket() -> AudioStreamWAV:
	var out := _buffer(0.75)
	_hit(out, 0.0, 1.0, 0.006, [[180.0, 2.0, 1.0, 28.0], [430.0, 2.0, 0.6, 40.0], [1200.0, 2.0, 0.15, 80.0]], 21)
	_hit(out, 0.11, 0.6, 0.004, [[140.0, 2.5, 1.0, 26.0], [360.0, 3.0, 0.5, 40.0]], 22)
	_hit(out, 0.30, 0.22, 0.001, [[2100.0, 6.0, 0.8, 250.0], [3400.0, 7.0, 0.5, 320.0], [220.0, 2.0, 1.0, 35.0]], 23)
	_hit(out, 0.41, 0.10, 0.001, [[2200.0, 6.0, 0.8, 250.0], [240.0, 2.0, 1.0, 40.0]], 24)
	return _wav(out, 0.85)

func _wav(samples: PackedFloat32Array, level: float) -> AudioStreamWAV:
	var peak := 0.0001
	for v in samples:
		peak = maxf(peak, absf(v))
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(samples[i] / peak * level * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = data
	return wav

# strength de 0 a 1 controla o volume
func play(sound: String, at: Vector3, strength: float) -> void:
	var p := players[next]
	next = (next + 1) % players.size()
	p.stream = streams[sound]
	p.global_position = at
	p.volume_db = linear_to_db(clampf(strength, 0.05, 1.0))
	p.pitch_scale = randf_range(0.96, 1.04)
	p.play()
