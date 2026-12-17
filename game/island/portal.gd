class_name IslandPortal
extends Node3D
## Asleep: big broken stones drift around an empty middle. Come close and they grind together into a ring,
## and the air inside tears open. Walking through does nothing yet: the 3 rounds come first.

signal moved(open: bool)
const N := 13
const MID := Vector3(0, 5.6, 0)
var hero: Node3D
var awake := 0.0
var _was := false
var _stones: Array = []
var _chips: Array = []
var _hole: MeshInstance3D
var _glow: OmniLight3D
var _t := 0.0

func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var pale := IslandProps.picture(14, 0.45)
	var dark := IslandProps.picture(5, 0.45)
	var ember := StandardMaterial3D.new()
	ember.albedo_color = Color("ff9a3c")
	ember.emission_enabled = true
	ember.emission = Color("ff8a2a")
	ember.emission_energy_multiplier = 2.2
	for i in N:
		var s := Node3D.new()
		add_child(s)
		var big := 1.25 if i % 4 == 0 else 1.0                 # every fourth is a tall tooth
		IslandProps._block(s, Vector3(1.5 * big, 2.05, 1.5), Vector3.ZERO, dark if i % 4 == 0 else pale, Vector3(0, 0, rng.randf_range(-0.05, 0.05)))
		IslandProps._block(s, Vector3(1.1, 1.7, 1.8), Vector3(0.12, 0, 0), dark)
		if i % 4 == 0: IslandProps._block(s, Vector3(1.5, 0.75, 0.8), Vector3(1.3, 0, 0), pale, Vector3(0, 0, 0.12))
		for side: float in [-1.0, 1.0]:                            # a carved line that lights up
			IslandProps._block(s, Vector3(0.14, 1.1, 0.04), Vector3(-0.25, 0, side * 0.905), ember)
			IslandProps._block(s, Vector3(0.5, 0.12, 0.04), Vector3(0.05, 0.3 * (1 if i % 2 else -1), side * 0.905), ember)
		_stones.append({"n": s, "far": rng.randf_range(1.0, 3.2), "up": rng.randf_range(-1.6, 1.8), "z": rng.randf_range(-2.0, 2.0), "tilt": Vector3(rng.randf_range(-0.8, 0.8), rng.randf_range(-0.8, 0.8), rng.randf_range(-0.6, 0.6)), "late": rng.randf() * 0.35})
	for i in 26:
		var c := IslandProps._block(self, Vector3.ONE * rng.randf_range(0.12, 0.42), Vector3.ZERO, pale if i % 3 else dark, Vector3(rng.randf() * 3, rng.randf() * 3, 0))
		_chips.append([c, rng.randf() * TAU, rng.randf_range(5.4, 7.6), rng.randf_range(0.10, 0.28), rng.randf_range(-1.3, 1.3)])
	_hole = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(7.6, 7.6)
	_hole.mesh = q
	var m := ShaderMaterial.new()
	m.shader = load("res://game/island/portal.gdshader")
	_hole.material_override = m
	_hole.position = MID
	add_child(_hole)
	_glow = OmniLight3D.new()
	_glow.light_color = Color("ff9448")
	_glow.omni_range = 16.0
	_glow.position = MID + Vector3(0, -1.5, 2.2)
	add_child(_glow)

func _process(dt: float) -> void:
	_t += dt
	var near := hero != null and hero.global_position.distance_to(global_position) < 15.0
	if near != _was:
		_was = near
		moved.emit(near)
	awake = move_toward(awake, 1.0 if near else 0.0, dt / (1.7 if near else 3.0))
	for i in N:
		var s: Dictionary = _stones[i]
		var k := clampf((awake - float(s.late)) / 0.6, 0, 1)
		k = k * k * (3.0 - 2.0 * k)
		var a := TAU * i / N + PI * 0.5 + (1.0 - k) * 0.25 * sin(_t * 0.25 + i)
		var r := 4.55 + (1.0 - k) * float(s.far)
		var n: Node3D = s.n
		n.position = MID + Vector3(cos(a) * r, sin(a) * r + (1.0 - k) * (float(s.up) + 0.35 * sin(_t * 0.8 + i * 1.9)), (1.0 - k) * float(s.z))
		n.rotation = Vector3(0, 0, a) + (s.tilt as Vector3) * (1.0 - k) * (1.0 + 0.15 * sin(_t * 0.5 + i))
	for c: Array in _chips:
		var a: float = c[1] + _t * c[3] * (1.0 + awake * 2.5)
		var r: float = lerpf(c[2] + 1.0, c[2] - 0.2, awake)
		c[0].position = MID + Vector3(cos(a) * r, sin(a) * r, c[4])
		c[0].rotation.x += dt * c[3] * 2.0
	var open := clampf((awake - 0.8) / 0.2, 0, 1)
	_hole.visible = open > 0.01
	(_hole.material_override as ShaderMaterial).set_shader_parameter("open", ease(open, 0.4))
	_glow.light_energy = open * (3.4 + 0.5 * sin(_t * 3.0))
	_glow.visible = open > 0.01
