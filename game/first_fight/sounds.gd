class_name FightSounds
extends Node
## Stand-in sounds made from numbers, no files. To be replaced by real recordings.

var _bank := {}
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	_rng.seed = 3
	#                   length, tone from, tone to, noise, noise softness, loud
	_bank["swing"] = _make(0.16, 0, 0, 1.0, 0.25, 0.30, true)
	_bank["hit"] = _make(0.14, 190, 70, 0.8, 0.35, 0.8, false)
	_bank["heavy"] = _make(0.28, 130, 42, 0.9, 0.25, 1.0, false)
	_bank["land"] = _make(0.32, 95, 34, 0.6, 0.08, 0.9, false)
	_bank["dodge"] = _make(0.2, 0, 0, 1.0, 0.1, 0.45, true)
	_bank["hurt"] = _make(0.2, 300, 110, 0.4, 0.2, 0.8, false)
	_bank["warn"] = _make(0.6, 60, 130, 0.4, 0.05, 0.6, true)           # hopper leap: a low groan that rises
	_bank["warn_far"] = _make(0.5, 150, 280, 0.3, 0.06, 0.95, true)    # any attack coming from out of sight: higher, louder
	_bank["bump_warn"] = _make(0.22, 150, 230, 0.3, 0.1, 0.55, true)   # hopper bump: a short "hup"
	_bank["bump"] = _make(0.16, 110, 60, 0.7, 0.2, 0.7, false)
	_bank["hop"] = _make(0.14, 230, 90, 0.5, 0.15, 0.45, false)
	_bank["rumble"] = _make(0.5, 48, 38, 0.9, 0.03, 0.7, true)         # ground bulging
	_bank["burst"] = _make(0.4, 90, 28, 0.9, 0.1, 1.0, false)
	_bank["shake"] = _make(0.28, 0, 0, 1.0, 0.3, 0.3, true)
	_bank["roar"] = _make(0.85, 75, 52, 0.6, 0.05, 0.95, true)
	_bank["pop"] = _make(0.32, 320, 60, 0.8, 0.2, 0.9, false)
	_bank["tink"] = _make(0.13, 1500, 1150, 0.12, 0.5, 0.6, false)     # shield: hit bounced off
	_bank["clack"] = _make(0.08, 900, 450, 0.9, 0.45, 1.0, false)      # crab warning: two of these
	_bank["claw"] = _make(0.22, 0, 0, 1.0, 0.25, 0.8, true)

func play(id: String, at: Vector3) -> void:
	var p := AudioStreamPlayer3D.new()
	p.stream = _bank[id]
	p.pitch_scale = randf_range(0.93, 1.08)
	p.unit_size = 22.0 if id.ends_with("_far") else 9.0
	if AudioServer.get_bus_index("Effects") >= 0: p.bus = "Effects"
	add_child(p)
	p.global_position = at
	p.play()
	p.finished.connect(p.queue_free)

func _make(length: float, f0: float, f1: float, noise: float, soft: float, loud: float, swell: bool) -> AudioStreamWAV:
	var rate := 32000
	var n := int(length * rate)
	var out := PackedByteArray()
	out.resize(n * 2)
	var low := 0.0
	var phase := 0.0
	for i in n:
		var k := float(i) / n
		low += (_rng.randf_range(-1, 1) - low) * soft
		phase += TAU * f0 * pow(maxf(f1, 1.0) / maxf(f0, 1.0), k) / rate if f0 > 0 else 0.0
		var env := sin(PI * k) if swell else exp(-6.0 * k) * minf(1.0, i / 40.0)
		var v := (sin(phase) * (1.0 if f0 > 0 else 0.0) + low * noise / sqrt(soft)) * env * loud * 0.6
		out.encode_s16(i * 2, int(clampf(v, -1, 1) * 32000))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = rate
	s.data = out
	return s
