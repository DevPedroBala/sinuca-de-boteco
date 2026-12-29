extends Node3D
# Sons gerados pelo proprio jogo (nao precisa de arquivos).

const RATE := 22050
var streams := {}
var players: Array[AudioStreamPlayer3D] = []
var next := 0

func _ready() -> void:
	# [duracao, lista de [frequencia, volume, queda, atraso]], ruido, queda do ruido
	streams["strike"] = _make(0.12, [[620.0, 0.7, 60.0, 0.0], [1450.0, 0.35, 90.0, 0.0]], 0.5, 160.0)
	streams["clack"] = _make(0.07, [[2400.0, 0.55, 110.0, 0.0], [3900.0, 0.3, 150.0, 0.0]], 0.35, 400.0)
	streams["pocket"] = _make(0.55, [[140.0, 0.9, 16.0, 0.0], [95.0, 0.6, 12.0, 0.09], [1900.0, 0.25, 80.0, 0.20], [1700.0, 0.18, 80.0, 0.29]], 0.3, 25.0)
	for i in 8:
		var p := AudioStreamPlayer3D.new()
		p.unit_size = 3.0
		add_child(p)
		players.append(p)

func _make(seconds: float, tones: Array, noise: float, noise_decay: float) -> AudioStreamWAV:
	var count := int(seconds * RATE)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in count:
		var t := float(i) / RATE
		var v := rng.randf_range(-1.0, 1.0) * noise * exp(-t * noise_decay)
		for tone in tones:
			var local: float = t - tone[3]
			if local >= 0.0:
				v += sin(TAU * tone[0] * local) * tone[1] * exp(-local * tone[2])
		data.encode_s16(i * 2, int(clampf(v * 0.8, -1.0, 1.0) * 32767.0))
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
	p.pitch_scale = randf_range(0.95, 1.05)
	p.play()
