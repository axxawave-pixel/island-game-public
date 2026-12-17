class_name HeroBody
extends Node3D
## The hero, made in code (meshes in game/hero/): big head, painted face, hair, tunic, red scarf, sword.

var hips: Node3D
var chest: Node3D
var head: Node3D
var sword: Node3D
var trail: MeshInstance3D
var scarf: Array = []
const HIP := 0.55
var _order: Array[Node3D] = []    # the parts in the order data/hero_moves.json lists them
var _moves: Dictionary
var _run := 0.0
var _squash := 0.0
var _squash_v := 0.0
var _flash := 0.0
var _mats: Array = []             # old white-flash list, kept empty so pose() still runs
const FACE: Shader = preload("res://game/hero/face.gdshader")
const CLOTH: Shader = preload("res://game/hero/cloth.gdshader")
const HAIR: Shader = preload("res://game/hero/hair.gdshader")
var look: Dictionary = {}
var last_build_ms := 0.0
var _arms: Array = []
var _legs: Array = []
var _dressed: Array[Node] = []
var _all_mats: Array[ShaderMaterial] = []
var _face_mat: ShaderMaterial
var _glance_in := 1.5
var _look := Vector2.ZERO
var _look_to := Vector2.ZERO
var _blink_in := 2.5
var _blink_ph := -1.0
var _hurt := 0.0
var _effort := 0.0
var _flash_t := 0.0
var _last_blink := -1.0
var _last_hurt := -1.0
var _last_effort := -1.0
var _last_flash := -1.0

func build(d: RulesData) -> void:
	_moves = d.files["hero_moves"]
	hips = _pivot(self, Vector3(0, 0.55, 0))
	chest = _pivot(hips, Vector3(0, 0.05, 0))
	head = _pivot(chest, Vector3(0, 0.48, 0))
	var at: Node3D = _pivot(chest, Vector3(0.06, 0.4, -0.16))
	for i in 4:
		scarf.append(at)
		at = _pivot(at, Vector3(0, -0.18, 0))
	var l := _arm(Vector3(0.25, 0.36, 0))
	var r := _arm(Vector3(-0.25, 0.36, 0))
	var ll := _leg(Vector3(0.11, 0.02, 0))
	var lr := _leg(Vector3(-0.11, 0.02, 0))
	_order.assign([hips, chest, head] + l + r + ll + lr)
	_arms = [l, r]
	_legs = [ll, lr]
	sword = _pivot(r[2], Vector3(0, -0.05, 0.02))
	trail = MeshInstance3D.new()
	add_child(trail)
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	set_look(HeroLook.default_look())

## Changes the whole look (a dictionary of ids, see HeroLook). Safe to call while playing: the old meshes go, new ones come.
func set_look(new_look: Dictionary) -> void:
	var t0 := Time.get_ticks_usec()
	look = HeroLook.fix(new_look)
	for n in _dressed:
		if is_instance_valid(n):
			n.get_parent().remove_child(n)
			n.queue_free()
	_dressed.clear()
	_all_mats.clear()
	_face_mat = null
	_dress()
	_last_hurt = -1.0
	_last_blink = -1.0
	_last_effort = -1.0
	last_build_ms = (Time.get_ticks_usec() - t0) / 1000.0

func _dress() -> void:
	var lk := look
	var bodyk: String = lk.body
	var o: Dictionary = HeroLook.entry("outfits", lk.outfit)
	var skin := HeroLook.color("skins", lk.skin)
	var lum := skin.get_luminance()
	skin = skin.lerp(Color(lum, lum, lum), 0.16)          # a little less orange
	var tunic := Color.html(str(o.tunic))
	var trim := Color.html(str(o.trim))
	var trousers := Color.html(str(o.trousers))
	var boots := Color.html(str(o.boots))
	var belt := Color.html(str(o.belt))
	var scarf_c := Color.html(str(o.scarf))
	var brass := Color("d6a84a")
	var hc: Dictionary = HeroLook.entry("hair_colors", lk.hair_color)
	var hair_root := Color.html(str(hc.c))
	var hair_tip := Color.html(str(hc.tip))
	# -- head
	_face_mat = ShaderMaterial.new()
	_face_mat.shader = FACE
	_set_face(_face_mat, skin, hair_root)
	_all_mats.append(_face_mat)
	var up := Vector3(0, 0.02, 0)          # the head sits a little higher so the neck shows
	_mi(head, HeroParts.head(lk.ears), _face_mat, up)
	var hm := _hair_mat(hair_root, hair_tip)
	_mi(head, HeroParts.hair(lk.hair), hm, up)
	var hacc: Variant = HeroParts.hair_acc(lk.hair)
	if hacc != null: _mi(head, hacc, _cloth(trim, trim, 0.1, 0.3), up)
	if lk.beard != "none":
		_mi(head, HeroParts.beard(lk.beard), _hair_mat(hair_root, hair_tip), up)
	# -- torso
	_mi(hips, HeroParts.pelvis(bodyk), _cloth(trousers, trousers))
	_mi(chest, HeroParts.tunic(bodyk), _cloth(tunic, trim, 0.22, 0.7))
	_mi(chest, HeroParts.leather(bodyk), _cloth(belt, brass, 0.0, 0.6, 0.8, 0.3, 0.3))
	_mi(chest, HeroParts.scarf_ring(), _cloth(scarf_c, trim, 0.28, 0.4))
	for i in scarf.size():
		_mi(scarf[i], HeroParts.scarf_tail(i), _cloth(scarf_c, trim, 0.28, 0.4), Vector3(0, -0.09, 0))
	# -- arms and legs (left at +X, right at -X)
	for k in 2:
		var sx := 1.0 if k == 0 else -1.0
		var a: Array = _arms[k]
		_mi(a[0], HeroParts.arm_up(bodyk), _cloth(tunic, trim, 0.22, 0.7))
		_mi(a[1], HeroParts.arm_low_sleeve(), _cloth(tunic, trim, 0.22, 0.7))
		_mi(a[1], HeroParts.forearm(), _skin_mat(skin))
		_mi(a[2], HeroParts.fist() if k == 1 else HeroParts.hand(sx), _skin_mat(skin))
		var g: Array = _legs[k]
		_mi(g[0], HeroParts.thigh(bodyk), _cloth(trousers, trousers, 0.22, 0.5))
		_mi(g[1], HeroParts.shin_trousers(bodyk), _cloth(trousers, trousers, 0.22, 0.5))
		_mi(g[1], HeroParts.boot_shaft(), _cloth(boots, boots.lightened(0.12), 0.0, 0.7, 0.8, 0.25, 0.3))
		_mi(g[2], HeroParts.foot(), _cloth(boots, Color("2e2119"), 0.0, 0.6, 0.8, 0.25, 0.3))
	# -- sword: steel blade, wrapped grip and brass guard
	_mi(sword, HeroParts.blade(), _cloth(Color("c9ced1"), Color("c9ced1"), 0.0, 0.2, 0.3, 0.8, 0.5, 1.0))
	_mi(sword, HeroParts.hilt(), _cloth(Color("5b3a22"), brass, 0.0, 0.8, 0.7, 0.4, 0.3))

func _set_face(m: ShaderMaterial, skin: Color, brow: Color) -> void:
	var lk := look
	var es: Dictionary = HeroLook.entry("eye_shapes", lk.eye_shape)
	var bd: Dictionary = HeroLook.entry("bodies", lk.body)
	var mo: Dictionary = HeroLook.entry("mouths", lk.mouth)
	var br: Dictionary = HeroLook.entry("brows", lk.brow)
	m.set_shader_parameter("skin", skin)
	var lum := skin.get_luminance()
	m.set_shader_parameter("spec_amt", lerpf(0.55, 0.15, clampf(lum * 2.2, 0.0, 1.0)))
	m.set_shader_parameter("warm_shadow", Color(1.0, 0.8, 0.72) if lum > 0.25 else Color(1.0, 0.72, 0.6))
	m.set_shader_parameter("cheek", clampf(0.45 + 0.25 * (1.0 - skin.get_luminance()), 0.3, 0.9))
	m.set_shader_parameter("eye_size", Vector2(float(es.w), float(es.h)))
	m.set_shader_parameter("eye_slant", float(es.slant))
	m.set_shader_parameter("eye_lid", float(es.lid))
	m.set_shader_parameter("eye_lid_slope", float(es.lid_slope))
	m.set_shader_parameter("lash", float(es.lash) * (1.0 + float(bd.lash)))
	m.set_shader_parameter("wing", float(es.wing) + float(bd.lash) * 0.012)
	m.set_shader_parameter("iris_size", float(es.iris))
	m.set_shader_parameter("sparkle", float(es.sparkle))
	m.set_shader_parameter("iris_col", HeroLook.color("eye_colors", lk.eye_color))
	m.set_shader_parameter("brow_col", brow.darkened(0.25))
	m.set_shader_parameter("brow_a", Vector4(float(br.y) + float(bd.brow_h), float(br.x0), float(br.x1), float(br.thick)))
	m.set_shader_parameter("brow_b", Vector4(float(br.taper), float(br.in_dy), float(br.out_dy), float(br.arch)))
	m.set_shader_parameter("mouth_a", Vector4(float(mo.w), float(mo.curve), float(mo.skew), float(mo.open)))
	m.set_shader_parameter("mouth_b", Vector4(float(mo.thick), float(mo.teeth), float(mo.tongue), float(mo["round"])))
	m.set_shader_parameter("mark", int(HeroLook.entry("marks", lk.mark).n))

func _cloth(c: Color, c2: Color, weave := 0.22, wear := 0.5, rough := 0.92, spec := 0.12, rim := 0.4, blade := 0.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = CLOTH
	m.set_shader_parameter("albedo", c)
	m.set_shader_parameter("albedo2", c2)
	m.set_shader_parameter("weave", weave)
	m.set_shader_parameter("wear", wear)
	m.set_shader_parameter("rough", rough)
	m.set_shader_parameter("spec", spec)
	m.set_shader_parameter("rim", rim)
	m.set_shader_parameter("blade", blade)
	_all_mats.append(m)
	return m

func _skin_mat(skin: Color) -> ShaderMaterial:
	var m := _cloth(skin, skin * Color(1.08, 0.8, 0.76), 0.0, 0.0, 0.8, 0.2, 0.3)
	return m

func _hair_mat(root: Color, tip: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = HAIR
	m.set_shader_parameter("root_col", root)
	m.set_shader_parameter("tip_col", tip)
	_all_mats.append(m)
	return m

func _mi(to: Node3D, mesh: Mesh, mat: Material, at := Vector3.ZERO) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	to.add_child(m)
	m.position = at
	_dressed.append(m)
	return m

func flash() -> void:
	_flash_t = 0.12

## Blinking every 2 to 6 seconds, a hurt face and an effort face, and the white flash when hit.
func _process(dt: float) -> void:
	if _face_mat == null: return
	_blink_in -= dt
	if _blink_in <= 0.0:
		_blink_ph = 0.0
		_blink_in = randf_range(2.0, 6.0)
		if randf() < 0.15: _blink_in = 0.25      # now and then a double blink
	_glance_in -= dt
	if _glance_in <= 0.0:
		_glance_in = randf_range(1.2, 3.5)
		_look_to = Vector2.ZERO if randf() < 0.4 else Vector2(randf_range(-0.38, 0.38), randf_range(-0.1, 0.1))
	var lk2 := _look.lerp(_look_to, 1.0 - exp(-14.0 * dt))
	if lk2.distance_to(_look) > 0.002:
		_look = lk2
		_face_mat.set_shader_parameter("look", _look)
	var bl := 0.0
	if _blink_ph >= 0.0:
		_blink_ph += dt / 0.17
		if _blink_ph >= 1.0: _blink_ph = -1.0
		else: bl = sin(_blink_ph * PI)
	var h := get_parent() as Hero
	var hurt_w := 0.0
	var eff_w := 0.0
	if h != null:
		hurt_w = 1.0 if (h.state == Hero.S.HURT or h.state == Hero.S.DOWN) else 0.0
		eff_w = 1.0 if (h.state == Hero.S.SWING or h.state == Hero.S.DODGE) else 0.0
	_hurt = move_toward(_hurt, hurt_w, dt * 14.0)
	_effort = move_toward(_effort, eff_w, dt * 10.0)
	if absf(bl - _last_blink) > 0.01:
		_last_blink = bl
		_face_mat.set_shader_parameter("blink", bl)
	if absf(_hurt - _last_hurt) > 0.01:
		_last_hurt = _hurt
		_face_mat.set_shader_parameter("hurt", _hurt)
	if absf(_effort - _last_effort) > 0.01:
		_last_effort = _effort
		_face_mat.set_shader_parameter("effort", _effort)
	var fl := 1.0 if _flash_t > 0.0 else 0.0
	_flash_t = maxf(0.0, _flash_t - dt)
	if fl != _last_flash:
		_last_flash = fl
		for m in _all_mats: m.set_shader_parameter("flash", fl)

## Feet hit the ground. The faster he fell, the deeper he sinks in.
func land(speed: float) -> void:
	_squash_v += clampf(speed * 0.45, 1.2, 5.0)

## Picks the animation for what the hero is doing and blends every body part toward it.
func pose(h: Hero, dt: float) -> void:
	rotation = Vector3(0, h.facing, 0)
	position = Vector3.ZERO
	_squash_v += (-260.0 * _squash - 20.0 * _squash_v) * dt          # a spring: down on landing, then back up
	_squash += _squash_v * dt
	scale = Vector3(1.0 + _squash * 0.5, 1.0 - _squash, 1.0 + _squash * 0.5)
	var feel: Dictionary = h.data.files["first_fight"]
	var speed := Vector2(h.velocity.x, h.velocity.z).length()
	var k := clampf(speed / float(feel.hero.run), 0.0, 1.0)
	var clip := "idle"
	var at := h.now
	var rate := 16.0
	match h.state:
		Hero.S.MOVE:
			if not h.is_on_floor():
				clip = "jump" if h.velocity.y > 2.0 else "fall"
				_run = 0.0
			elif k > 0.08:
				var local := Vector3(h.velocity.x, 0, h.velocity.z).rotated(Vector3.UP, -h.facing)
				clip = "run"
				if absf(local.x) > absf(local.z) * 1.4: clip = "strafe_l" if local.x > 0 else "strafe_r"
				_run += dt * maxf(k, 0.35) * (-1.0 if local.z < -0.5 and clip == "run" else 1.0)
				at = _run
		Hero.S.SWING:
			clip = "swing%d" % (h.swing_i + 1)
			at = _swing_time(h, feel.sword[h.swing_i])
			rate = 45.0
		Hero.S.DODGE:
			clip = "roll"
			at = h.st / float(feel.dodge.time) * _length("roll")
			rate = 40.0
		Hero.S.HURT:
			clip = "hurt"
			at = h.st
			rate = 35.0
		Hero.S.DOWN:
			clip = "die"
			at = h.st * 1.4
	if h.digging and h.state == Hero.S.MOVE and k < 0.3 and h.is_on_floor():
		clip = "swing1"
		at = fmod(h.now, 0.42) / 0.42 * _length("swing1")
		rate = 40.0
	_show(h, clip, at, 1.0 - exp(-rate * dt))
	for i in scarf.size():
		var want := 0.25 + k * 0.5 + sin(h.now * 5.0 - i * 0.9) * (0.06 + 0.1 * k)
		scarf[i].rotation.x = lerpf(scarf[i].rotation.x, want if i == 0 else want * 0.35, 1.0 - exp(-(12.0 - i * 2.0) * dt))
	_trail(h)
	_flash = maxf(0.0, _flash - dt)
	for m: StandardMaterial3D in _mats: m.emission_energy_multiplier = 1.2 if _flash > 0 else 0.0

## The swing in the animation lines up with the moment the sword really hits.
func _swing_time(h: Hero, w: Dictionary) -> float:
	var c: Dictionary = h.data.files["hero_moves"].clips["swing%d" % (h.swing_i + 1)]
	var a: float = float(c.hit[0]) / c.fps
	var b: float = float(c.hit[1] + 1) / c.fps
	if h.st < w.hit_from: return lerpf(a * 0.35, a, h.st / float(w.hit_from))
	if h.st < w.hit_to: return lerpf(a, b, (h.st - float(w.hit_from)) / (float(w.hit_to) - float(w.hit_from)))
	return lerpf(b, _length("swing%d" % (h.swing_i + 1)), (h.st - float(w.hit_to)) / (float(w.time) - float(w.hit_to)) * 0.75)

func _length(clip: String) -> float:
	var c: Dictionary = _moves.clips[clip]
	return (c.frames.size() - 1) / float(c.fps)

func _show(h: Hero, clip: String, at: float, blend: float) -> void:
	var c: Dictionary = _moves.clips[clip]
	var n: int = c.frames.size() - 1
	var f: float = at * float(c.fps)
	f = fposmod(f, float(n)) if c.loop else clampf(f, 0.0, float(n))
	var lo := int(f)
	var a: Array = c.frames[lo]
	var b: Array = c.frames[mini(lo + 1, n)]
	var t := f - lo
	hips.position.y = lerpf(hips.position.y, HIP * lerpf(a[0], b[0], t) + 0.03, blend)
	for i in _order.size():
		var o := 1 + i * 4
		var q := Quaternion(a[o], a[o + 1], a[o + 2], a[o + 3]).normalized().slerp(Quaternion(b[o], b[o + 1], b[o + 2], b[o + 3]).normalized(), t)
		var part: Node3D = _order[i]
		part.quaternion = part.quaternion.slerp(q, blend).normalized()
	# The moves were made for a normal-sized head. Ours is big, so lift him when it would go into the ground.
	var brow := hips.transform * chest.transform * head.transform * Vector3(0, 0.34, 0)
	hips.position.y += maxf(0.0, 0.4 - brow.y)

func _trail(h: Hero) -> void:
	trail.mesh = null
	if h.state != Hero.S.SWING: return
	var w: Dictionary = h.data.files["first_fight"].sword[h.swing_i]
	var k := (h.st - float(w.hit_from)) / (float(w.hit_to) - float(w.hit_from))
	if k < 0.0 or k > 1.7: return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var half := deg_to_rad(float(w.arc_deg)) * 0.5
	for i in 13:
		var f := i / 12.0
		var at := lerpf(maxf(0.0, k - 0.8), minf(k, 1.0), f)
		st.set_color(Color(1, 0.96, 0.86, f * 0.5 * clampf(1.7 - k, 0, 1)))
		for r: float in [0.95, float(w.reach)]:
			if w.side == 0.0:
				var an := lerpf(2.0, -0.35, at)
				st.add_vertex(Vector3(0, 0.75 + sin(an) * r * 0.85, cos(an) * r))
			else:
				var an := lerpf(-half, half, at) * float(w.side)
				st.add_vertex(Vector3(sin(an) * r, 0.85 + an * 0.12, cos(an) * r))
	trail.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	trail.material_override = m

func _pivot(to: Node3D, at: Vector3) -> Node3D:
	var n := Node3D.new()
	to.add_child(n)
	n.position = at
	return n

## The three pivots of an arm: upper arm, lower arm, hand. Elbows and knees bend. The meshes come in _dress().
func _arm(at: Vector3) -> Array:
	var up := _pivot(chest, at)
	var low := _pivot(up, Vector3(0, -0.2, 0))
	var hand := _pivot(low, Vector3(0, -0.2, 0))
	return [up, low, hand]

func _leg(at: Vector3) -> Array:
	var up := _pivot(hips, at)
	var low := _pivot(up, Vector3(0, -0.25, 0))
	var foot := _pivot(low, Vector3(0, -0.24, 0))
	return [up, low, foot]

## Old simple part, still used by other jobs' stand-ins.
func _part(to: Node3D, mesh: Mesh, at: Vector3, c: Color, rot := Vector3.ZERO) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = c
	mat.roughness = 0.95
	m.material_override = mat
	to.add_child(m)
	m.position = at
	m.rotation = rot
	return m

static func _capsule(r: float, h: float) -> Mesh:
	var m := CapsuleMesh.new()
	m.radius = r
	m.height = maxf(h, r * 2)
	return m

static func _ball(r: float, h: float) -> Mesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = h
	return m

static func _box(s: Vector3) -> Mesh:
	var m := BoxMesh.new()
	m.size = s
	return m
